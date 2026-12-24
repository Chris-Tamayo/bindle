import SwiftData
import XCTest
@testable import Bindle

@MainActor
final class BinderLimitsTests: XCTestCase {
    private var container: ModelContainer!
    private var store: BinderStore!

    override func setUp() async throws {
        container = try ModelContainer(
            for: Binder.self, Page.self, OwnedCard.self, OwnedCopies.self, SyncTombstone.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        store = BinderStore(context: container.mainContext)
    }

    private func access(isPro: Bool = false) throws -> BinderAccess {
        BinderAccess(pages: try store.context.fetch(FetchDescriptor<Page>()), isPro: isPro)
    }

    @discardableResult
    private func makeMasterSet(cards count: Int = 270) -> Binder {
        let set = CardSetSummary(id: "neo3", name: "Neo Revelation", language: .en)
        let cards = (1...count).map {
            CardRef(id: "c\($0)", name: "Card \($0)", setName: "Neo Revelation", number: "\($0)", language: .en)
        }
        return store.createCompleteSet(set, cards: cards)
    }

    func testFreePlanHoldsTwentyPages() {
        XCTAssertTrue(BinderLimits.canAddPages(existing: 19, isPro: false))
        XCTAssertFalse(BinderLimits.canAddPages(existing: 20, isPro: false))
        XCTAssertTrue(BinderLimits.canAddPages(8, existing: 12, isPro: false), "an 8-page shared binder fits exactly")
        XCTAssertFalse(BinderLimits.canAddPages(9, existing: 12, isPro: false))
        XCTAssertFalse(BinderLimits.canAddPages(existing: 55, isPro: false), "over the limit after Pro lapses")
        XCTAssertTrue(BinderLimits.canAddPages(existing: 400, isPro: true))
    }

    func testPagesCountAcrossBindersAndDrafts() throws {
        for title in ["A", "B", "C", "D"] {
            let binder = store.createBinder(title: title)
            for _ in 0..<4 { store.addPage(to: binder) }
        }
        for _ in 0..<3 { store.createDraftPage() }
        XCTAssertEqual(try access().ownPageCount, 19)
        XCTAssertTrue(try access().canAddPages())
        store.createDraftPage()
        XCTAssertFalse(try access().canAddPages())
        XCTAssertTrue(try access(isPro: true).canAddPages())
    }

    func testMasterSetDoesNotUseFreePages() throws {
        XCTAssertTrue(try access().canStartMasterSet)
        let binder = makeMasterSet()
        XCTAssertEqual(binder.pages.count, 30)
        XCTAssertEqual(try access().ownPageCount, 0)
        XCTAssertFalse(try access().canStartMasterSet)
        XCTAssertTrue(try access(isPro: true).canStartMasterSet)

        store.addPage(to: binder)
        store.duplicate(binder.orderedPages[0])
        XCTAssertEqual(try access().ownPageCount, 2, "pages added beside the set are the user's own")

        store.delete(binder)
        XCTAssertTrue(try access().canStartMasterSet, "deleting it frees the master set")
    }

    func testMovingPages() throws {
        let set = makeMasterSet(cards: 18)
        let mine = store.createBinder(title: "Mine")
        for _ in 0..<20 { store.addPage(to: mine) }
        XCTAssertTrue(try access().canMove(mine.orderedPages[0]), "moving your own page adds none")
        let setPage = set.orderedPages[0]
        XCTAssertFalse(try access().canMove(setPage), "a set page becomes your own when it leaves")
        store.move(setPage, to: mine)
        XCTAssertFalse(setPage.isSetPage)
        XCTAssertEqual(try access().ownPageCount, 21)
    }

    func testArchivedBindersDontCount() throws {
        let old = store.createBinder(title: "Old")
        store.addPage(to: old)
        old.archivedAt = .now
        XCTAssertEqual(try access().ownPageCount, 0)
    }

    func testOlderMasterSetsAreMarkedOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "setPages.\(UUID())"))
        let binder = makeMasterSet(cards: 18)
        let blank = store.addPage(to: binder)
        for page in binder.pages {
            page.isSetPage = false
            page.needsSync = false
        }
        store.markSetPages(defaults: defaults)
        XCTAssertEqual(binder.pages.filter(\.isSetPage).count, 2)
        XCTAssertTrue(binder.orderedPages[0].needsSync)
        XCTAssertFalse(blank.isSetPage)

        for page in binder.pages { page.isSetPage = false }
        store.markSetPages(defaults: defaults)
        XCTAssertFalse(binder.pages.contains(where: \.isSetPage), "runs once")
    }

    func testAppMadeSetTitlesAreCapitalizedOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "setTitles.\(UUID())"))
        let named = makeMasterSet(cards: 9)
        XCTAssertEqual(named.title, "Neo Revelation Master Set")
        named.title = "Neo Revelation master set"
        named.needsSync = false
        let edited = named.updatedAt
        // From another device: no set name, only its pages' cards.
        let synced = makeMasterSet(cards: 9)
        synced.completeSetName = nil
        synced.title = "Neo Revelation grand master set"
        let typed = makeMasterSet(cards: 9)
        typed.title = "my neo master set"
        let plain = store.createBinder(title: "Neo Revelation master set")

        store.capitalizeSetTitles(defaults: defaults)
        XCTAssertEqual(named.title, "Neo Revelation Master Set")
        XCTAssertTrue(named.needsSync)
        XCTAssertEqual(named.updatedAt, edited)
        XCTAssertEqual(synced.title, "Neo Revelation Grand Master Set")
        XCTAssertEqual(typed.title, "my neo master set", "a typed name stays")
        XCTAssertEqual(plain.title, "Neo Revelation master set", "not a master set binder")

        store.rename(named, to: "Neo Revelation master set")
        store.capitalizeSetTitles(defaults: defaults)
        XCTAssertEqual(named.title, "Neo Revelation master set", "runs once")
    }

    func testUsageLabel() {
        XCTAssertEqual(BinderLimits.usageLabel(12), "12 of 20 free pages used")
        XCTAssertEqual(BinderLimits.usageLabel(55), "20 of 20 free pages used")
    }

    func testPaywallNamesTheWall() {
        XCTAssertEqual(PaywallView.headline(.pages), "You've used your 20 free pages")
        XCTAssertEqual(PaywallView.headline(.masterSets), "You've used your free master set")
        XCTAssertNotNil(PaywallView.lead(.masterSets))
        XCTAssertTrue(PaywallView.pitch.contains("20 pages"))
    }
}

@MainActor
final class ProStoreTests: XCTestCase {
    func testPurchaseUnlocksPro() async {
        let store = ProStore(backend: FakePurchaseBackend())
        await store.start()
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.products.map(\.priceLabel), ["$4.99/month", "$29.99/year"])
        let active = await store.purchase(.monthly)
        XCTAssertTrue(active)
        XCTAssertTrue(store.isPro)
    }

    func testPurchaseBuysTheChosenPlan() async {
        let backend = FakePurchaseBackend()
        let store = ProStore(backend: backend)
        await store.purchase(.yearly)
        let purchased = await backend.purchased
        XCTAssertEqual(purchased, .yearly)
        XCTAssertTrue(store.isPro)
    }

    /// These are typed into App Store Connect, so they can't drift.
    func testProductIDsMatchAppStoreConnect() {
        XCTAssertEqual(ProPlan.monthly.productID, "com.tamagostudio.bindle.pro.monthly")
        XCTAssertEqual(ProPlan.yearly.productID, "com.tamagostudio.bindle.pro.yearly")
    }

    func testRenewalTermsNameThePeriod() {
        XCTAssertTrue(PaywallView.renewalTerms(.monthly).contains("Billed monthly"))
        XCTAssertTrue(PaywallView.renewalTerms(.monthly).contains("each month"))
        XCTAssertTrue(PaywallView.renewalTerms(.yearly).contains("Billed yearly"))
        XCTAssertTrue(PaywallView.renewalTerms(.yearly).contains("each year"))
    }

    func testLapseAndServerGrant() async {
        let backend = FakePurchaseBackend(subscribed: true)
        let store = ProStore(backend: backend)
        await store.start()
        XCTAssertTrue(store.isSubscribed)
        await backend.lapse()
        await store.refresh()
        XCTAssertFalse(store.isPro)
        store.grant = ProGrant(userID: UUID(), until: nil)
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(store.grant?.label, "Free")
    }

    func testGrantEndsOnItsDate() async {
        let store = ProStore(backend: FakePurchaseBackend())
        let until = Date.now.addingTimeInterval(3600)
        store.grant = ProGrant(userID: UUID(), until: until)
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(store.grant?.label, "Free until \(until.formatted(date: .abbreviated, time: .omitted))")
        XCTAssertEqual(store.grant?.isActive(at: until), false)
        store.grant = ProGrant(userID: UUID(), until: .now.addingTimeInterval(-1))
        XCTAssertFalse(store.isPro)
        await store.purchase(.monthly)
        XCTAssertTrue(store.isPro, "a subscription counts after the grant ends")
    }

    func testRestoreWithoutSubscriptionExplains() async {
        let store = ProStore(backend: FakePurchaseBackend())
        await store.restore()
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.errorText, "No active MyBinder Pro subscription was found for this Apple ID.")
    }
}

final class ModerationTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
    }

    private func service(responding body: String) -> SupabaseModerationService {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        return SupabaseModerationService(http: http) { "user-jwt" }
    }

    func testReportSendsKindTargetReasonAndNote() async throws {
        let page = UUID()
        try await service(responding: "null").report(.page(page), reason: .spam, details: "same page 10 times")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/report_content")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["kind"] as? String, "page")
        XCTAssertEqual(body["target"] as? String, page.uuidString)
        XCTAssertEqual(body["why"] as? String, "spam")
        XCTAssertEqual(body["note"] as? String, "same page 10 times")
    }

    func testSuspendSendsDays() async throws {
        let user = UUID()
        try await service(responding: "null").suspend(user, days: 7, note: nil)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/suspend_user")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["days"] as? Int, 7)
        XCTAssertTrue(body["note"] is NSNull)
    }

    func testBlockedUsersDecode() async throws {
        let blocked = try await service(responding: """
        [{"id":"aaaaaaaa-0000-0000-0000-000000000001","username":"misty","blockedAt":"2026-12-09T10:00:00.123+00:00"}]
        """).blockedUsers()
        XCTAssertEqual(blocked.first?.username, "misty")
    }

    func testQueueDecodes() async throws {
        let items = try await service(responding: """
        [{"targetType":"page","targetId":"bbbbbbbb-0000-0000-0000-000000000001","reportCount":3,
          "reasons":["spam","harassment"],"details":["x"],"firstReportedAt":"2026-12-09T10:00:00+00:00",
          "title":"Eeveelutions","ownerUsername":"ash","ownerId":"aaaaaaaa-0000-0000-0000-000000000001",
          "isHeld":true,"moderationStatus":"held"}]
        """).queue()
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items[0].isPage)
        XCTAssertEqual(items[0].reasonLabels, "Spam or repeated pages · Harassment or hate")
    }

    func testProfileDecodesAdminAndSuspension() throws {
        let data = Data("""
        {"id":"aaaaaaaa-0000-0000-0000-000000000001","username":"ash","is_pro":false,"is_admin":true,
         "suspended_until":"2026-12-16T10:00:00+00:00"}
        """.utf8)
        let profile = try SupabaseDate.decoder.decode(UserProfile.self, from: data)
        XCTAssertTrue(profile.isAdmin)
        XCTAssertNotNil(profile.suspendedUntil)
        let minimal = try SupabaseDate.decoder.decode(UserProfile.self, from: Data(#"{"id":"aaaaaaaa-0000-0000-0000-000000000001"}"#.utf8))
        XCTAssertFalse(minimal.isAdmin)
        XCTAssertFalse(minimal.isPro)
    }

    /// Apple requires both links on the paywall, so a blank setting fails here.
    func testThisBuildHasLegalLinks() {
        XCTAssertEqual(LegalLinks.current.terms?.absoluteString, "https://mybinder.tamago.studio/terms/")
        XCTAssertEqual(LegalLinks.current.privacy?.absoluteString, "https://mybinder.tamago.studio/privacy/")
        XCTAssertEqual(LegalLinks.current.supportURL?.absoluteString, "mailto:support@tamago.studio")
    }

    func testLegalLinksHideEmptyValues() {
        let links = LegalLinks(infoDictionary: [
            "BindleTermsURL": "https://bindle.app/terms", "BindlePrivacyURL": " ", "BindleSupportEmail": "help@bindle.app"
        ])
        XCTAssertEqual(links.terms?.absoluteString, "https://bindle.app/terms")
        XCTAssertNil(links.privacy)
        XCTAssertEqual(links.supportURL?.absoluteString, "mailto:help@bindle.app")
    }
}
