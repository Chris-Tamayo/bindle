import XCTest
@testable import Bindle

private actor RecordingUploader: AnalyticsUploader {
    var batches: [[AnalyticsRecord]] = []
    var installs: [UUID] = []
    var crashes = 0
    var failing = false

    func setFailing(_ value: Bool) { failing = value }

    func upload(_ records: [AnalyticsRecord], install: UUID) async throws {
        if failing { throw SupabaseError.offline }
        batches.append(records)
        installs.append(install)
    }

    func uploadCrash(_ payload: Data, install: UUID) async throws { crashes += 1 }
}

final class AnalyticsTests: XCTestCase {
    private var suite: String!
    private var queueURL: URL!

    override func setUp() {
        suite = "analytics-tests-\(UUID().uuidString)"
        queueURL = FileManager.default.temporaryDirectory.appending(path: "\(suite!).json")
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: queueURL)
    }

    private func record(_ event: AnalyticsEvent) -> AnalyticsRecord {
        AnalyticsRecord(name: event.rawValue, properties: [:], occurredAt: .now)
    }

    func testEventNamesMatchServerList() {
        // Mirrors analytics_event_names(), last set in 20261227000000_saved_pages_and_binders.sql.
        XCTAssertEqual(AnalyticsEvent.allCases.count, 25)
        XCTAssertEqual([AnalyticsEvent.pageBookmarked, .binderBookmarked].map(\.rawValue),
                       ["page_bookmarked", "binder_bookmarked"])
        XCTAssertEqual([AnalyticsEvent.scanStarted, .scanMatched, .scanAdded].map(\.rawValue),
                       ["scan_started", "scan_matched", "scan_added"])
        XCTAssertEqual(AnalyticsEvent.pageSaved.rawValue, "page_saved")
        XCTAssertEqual(AnalyticsEvent.subscriptionStarted.rawValue, "subscription_started")
    }

    func testBatchesEveryTwentyEvents() async {
        let uploader = RecordingUploader()
        let analytics = Analytics(uploader: uploader, defaultsSuite: suite, queueURL: queueURL)
        for _ in 0..<19 { await analytics.enqueue(record(.feedViewed)) }
        let early = await uploader.batches.count
        XCTAssertEqual(early, 0)
        await analytics.enqueue(record(.pageSaved))
        let batches = await uploader.batches
        XCTAssertEqual(batches.map(\.count), [20])
        let queued = await analytics.queued
        XCTAssertTrue(queued.isEmpty)
    }

    func testFailedUploadKeepsEventsOnDisk() async {
        let uploader = RecordingUploader()
        await uploader.setFailing(true)
        let analytics = Analytics(uploader: uploader, defaultsSuite: suite, queueURL: queueURL)
        await analytics.enqueue(record(.binderCreated))
        await analytics.flush()

        let reloaded = Analytics(uploader: uploader, defaultsSuite: suite, queueURL: queueURL)
        let queued = await reloaded.queued
        XCTAssertEqual(queued.map(\.name), ["binder_created"])
        await uploader.setFailing(false)
        await reloaded.flush()
        let sent = await uploader.batches.flatMap { $0 }.map(\.name)
        XCTAssertEqual(sent, ["binder_created"])
    }

    func testOptOutDropsEverything() async {
        let uploader = RecordingUploader()
        let analytics = Analytics(uploader: uploader, defaultsSuite: suite, queueURL: queueURL)
        await analytics.enqueue(record(.feedViewed))
        await analytics.setEnabled(false)
        await analytics.enqueue(record(.feedViewed))
        await analytics.flush()
        await analytics.reportCrash(Data("{}".utf8))
        let queued = await analytics.queued
        let batches = await uploader.batches
        let crashes = await uploader.crashes
        XCTAssertTrue(queued.isEmpty)
        XCTAssertTrue(batches.isEmpty)
        XCTAssertEqual(crashes, 0)
    }

    func testResetInstallIDAfterAccountDeletion() async {
        let analytics = Analytics(uploader: RecordingUploader(), defaultsSuite: suite, queueURL: queueURL)
        let first = await analytics.installID
        let again = await analytics.installID
        XCTAssertEqual(first, again)
        await analytics.resetInstallID()
        let second = await analytics.installID
        XCTAssertNotEqual(first, second)
    }

    func testNoBackendRecordsNothing() async {
        let analytics = Analytics(uploader: nil, defaultsSuite: suite, queueURL: queueURL)
        await analytics.enqueue(record(.feedViewed))
        let queued = await analytics.queued
        let available = await analytics.isAvailable
        XCTAssertTrue(queued.isEmpty)
        XCTAssertFalse(available)
    }

    func testUploaderSendsServerShape() async throws {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("1".utf8))
        }
        defer { StubURLProtocol.handler = nil }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let http = SupabaseHTTP(baseURL: URL(string: "https://x.supabase.co")!, anonKey: "anon", session: URLSession(configuration: config))
        let install = UUID()
        try await SupabaseAnalyticsUploader(http: http) { nil }
            .upload([AnalyticsRecord(name: "page_saved", properties: ["pageId": "p1"], occurredAt: .now)], install: install)

        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/rest/v1/rpc/track_events")
        XCTAssertNil(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubURLProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(body["install"] as? String, install.uuidString)
        let events = try XCTUnwrap(body["events"] as? [[String: Any]])
        XCTAssertEqual(events.first?["name"] as? String, "page_saved")
        XCTAssertEqual((events.first?["properties"] as? [String: String])?["pageId"], "p1")
    }
}
