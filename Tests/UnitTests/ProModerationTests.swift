import XCTest
@testable import Bindle

final class BinderLimitsTests: XCTestCase {
    func testFreeTierAllowsThreeBinders() {
        XCTAssertTrue(BinderLimits.canCreateBinder(existing: 2, isPro: false))
        XCTAssertFalse(BinderLimits.canCreateBinder(existing: 3, isPro: false))
        XCTAssertTrue(BinderLimits.canCreateBinder(existing: 40, isPro: true))
    }

    func testLapsedProKeepsOldestThreeEditable() {
        let start = Date(timeIntervalSince1970: 0)
        let binders = (0..<5).map { (id: UUID(), createdAt: start.addingTimeInterval(Double($0) * 60)) }
        let readOnly = BinderLimits.readOnlyBinderIDs(binders.reversed(), isPro: false)
        XCTAssertEqual(readOnly, Set(binders.suffix(2).map(\.id)))
        XCTAssertTrue(BinderLimits.readOnlyBinderIDs(binders, isPro: true).isEmpty)
    }

    func testUsageLabel() {
        XCTAssertEqual(BinderLimits.usageLabel(2), "2 of 3 free binders used")
        XCTAssertEqual(BinderLimits.usageLabel(7), "3 of 3 free binders used")
    }

    func testFreeBindersHoldFortyPages() {
        XCTAssertTrue(BinderLimits.canAddPages(existing: 39, isPro: false))
        XCTAssertFalse(BinderLimits.canAddPages(existing: 40, isPro: false))
        XCTAssertTrue(BinderLimits.canAddPages(existing: 400, isPro: true))
        XCTAssertTrue(BinderLimits.canAddPages(23, existing: 17, isPro: false), "a 23-page master set fits exactly")
        XCTAssertFalse(BinderLimits.canAddPages(24, existing: 17, isPro: false))
        XCTAssertFalse(BinderLimits.canAddPages(existing: 55, isPro: false), "a lapsed binder over the limit can't grow")
    }

    func testPageUsageLabel() {
        XCTAssertEqual(BinderLimits.pageUsageLabel(12), "12 of 40 pages")
        XCTAssertEqual(BinderLimits.pageUsageLabel(55), "40 of 40 pages")
    }

    func testPaywallHeadlineNamesTheWall() {
        XCTAssertEqual(PaywallView.headline(.binders), "You've used your 3 free binders")
        XCTAssertEqual(PaywallView.headline(.pages), "This binder is full")
        XCTAssertTrue(PaywallView.pitch.contains("40 pages"))
    }

    func testArchivedBindersDontCount() {
        let live = [Binder(title: "A"), Binder(title: "B"), Binder(title: "C")]
        let archived = Binder(title: "Old")
        archived.archivedAt = .now
        let access = BinderAccess(binders: live + [archived], isPro: false)
        XCTAssertEqual(access.liveCount, 3)
        XCTAssertFalse(access.canCreate)
        XCTAssertTrue(access.readOnlyIDs.isEmpty)
    }
}

@MainActor
final class ProStoreTests: XCTestCase {
    func testPurchaseUnlocksPro() async {
        let store = ProStore(backend: FakePurchaseBackend())
        await store.start()
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.product?.displayPrice, "$4.99")
        let active = await store.purchase()
        XCTAssertTrue(active)
        XCTAssertTrue(store.isPro)
    }

    func testLapseAndServerGrant() async {
        let backend = FakePurchaseBackend(subscribed: true)
        let store = ProStore(backend: backend)
        await store.start()
        XCTAssertTrue(store.isSubscribed)
        await backend.lapse()
        await store.refresh()
        XCTAssertFalse(store.isPro)
        store.grantedByServer = true
        XCTAssertTrue(store.isPro)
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

    func testLegalLinksHideEmptyValues() {
        let links = LegalLinks(infoDictionary: [
            "BindleTermsURL": "https://bindle.app/terms", "BindlePrivacyURL": " ", "BindleSupportEmail": "help@bindle.app"
        ])
        XCTAssertEqual(links.terms?.absoluteString, "https://bindle.app/terms")
        XCTAssertNil(links.privacy)
        XCTAssertEqual(links.supportURL?.absoluteString, "mailto:help@bindle.app")
    }
}
