import Foundation
import SwiftUI

/// Product events from PRD "Analytics and privacy". First-party only: sent
/// to our Supabase project, no third-party SDKs or ad trackers.
enum AnalyticsEvent: String, CaseIterable, Sendable {
    case appOpened = "app_opened"
    case onboardingCompleted = "onboarding_completed"
    case binderCreated = "binder_created"
    case pageCreated = "page_created"
    case pagePublished = "page_published"
    case cardSearched = "card_searched"
    case cardPagesViewed = "card_pages_viewed"
    case feedViewed = "feed_viewed"
    case feedPageImpression = "feed_page_impression"
    case pageLiked = "page_liked"
    case pageSaved = "page_saved"
    case slotMarkedOwned = "slot_marked_owned"
    case wishlistViewed = "wishlist_viewed"
    case completeSetCreated = "master_set_created"
    case costToCompleteViewed = "cost_to_complete_viewed"
    case paywallViewed = "paywall_viewed"
    case subscriptionStarted = "subscription_started"
    case subscriptionRestored = "subscription_restored"
    case reportSubmitted = "report_submitted"
    case userBlocked = "user_blocked"
    /// Card scan (PRD v1.4 K1): free and unlimited, recognised on the phone.
    case scanStarted = "scan_started"
    case scanMatched = "scan_matched"
    case scanAdded = "scan_added"
    /// Save as a bookmark (Collection › Saved); page_saved stays the copy.
    case pageBookmarked = "page_bookmarked"
    case binderBookmarked = "binder_bookmarked"
}

struct AnalyticsRecord: Codable, Equatable, Sendable {
    let name: String
    let properties: [String: String]
    let occurredAt: Date
}

protocol AnalyticsUploader: Sendable {
    func upload(_ records: [AnalyticsRecord], install: UUID) async throws
    func uploadCrash(_ payload: Data, install: UUID) async throws
}

/// Buffers events on disk and sends them in batches: every 20 events, and
/// when the app goes to the background. Off when the user turns it off in
/// Profile; the install ID is replaced when the account is deleted.
actor Analytics {
    static let batchSize = 20
    static let maxQueued = 1000
    private static let enabledKey = "analytics.enabled"
    private static let installKey = "analytics.installID"

    private let uploader: (any AnalyticsUploader)?
    private let defaultsSuite: String?
    private let queueURL: URL?
    private var pending: [AnalyticsRecord]
    private var isFlushing = false

    init(uploader: (any AnalyticsUploader)?, defaultsSuite: String? = nil, queueURL: URL? = Analytics.defaultQueueURL) {
        self.uploader = uploader
        self.defaultsSuite = defaultsSuite
        self.queueURL = queueURL
        pending = queueURL.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([AnalyticsRecord].self, from: $0) } ?? []
    }

    /// No backend (previews, UI tests, local builds): nothing is recorded.
    static let disabled = Analytics(uploader: nil, queueURL: nil)

    static var defaultQueueURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "analytics-queue.json")
    }

    private var defaults: UserDefaults { defaultsSuite.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    /// False when there is no backend to send to.
    var isAvailable: Bool { uploader != nil }

    var isEnabled: Bool {
        uploader != nil && (defaults.object(forKey: Self.enabledKey) as? Bool ?? true)
    }

    var queued: [AnalyticsRecord] { pending }

    var installID: UUID {
        if let text = defaults.string(forKey: Self.installKey), let id = UUID(uuidString: text) { return id }
        let id = UUID()
        defaults.set(id.uuidString, forKey: Self.installKey)
        return id
    }

    /// Fire and forget from views.
    nonisolated func track(_ event: AnalyticsEvent, _ properties: [String: String] = [:]) {
        let record = AnalyticsRecord(name: event.rawValue, properties: properties, occurredAt: .now)
        Task { await self.enqueue(record) }
    }

    func enqueue(_ record: AnalyticsRecord) async {
        guard isEnabled else { return }
        pending.append(record)
        if pending.count > Self.maxQueued { pending.removeFirst(pending.count - Self.maxQueued) }
        save()
        if pending.count >= Self.batchSize { await flush() }
    }

    /// Sends everything queued, 100 at a time. Keeps what fails for next time.
    func flush() async {
        guard isEnabled, let uploader, !isFlushing, !pending.isEmpty else { return }
        isFlushing = true
        defer { isFlushing = false }
        let install = installID
        while !pending.isEmpty {
            let batch = Array(pending.prefix(100))
            do {
                try await uploader.upload(batch, install: install)
            } catch {
                return
            }
            pending.removeFirst(batch.count)
            save()
        }
    }

    func reportCrash(_ payload: Data) async {
        guard isEnabled, let uploader else { return }
        try? await uploader.uploadCrash(payload, install: installID)
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
        if !enabled {
            pending.removeAll()
            save()
        }
    }

    /// After account deletion: forget queued events and start a new install ID.
    func resetInstallID() {
        defaults.removeObject(forKey: Self.installKey)
        pending.removeAll()
        save()
    }

    private func save() {
        guard let queueURL else { return }
        if let data = try? JSONEncoder().encode(pending) { try? data.write(to: queueURL, options: .atomic) }
    }
}

struct SupabaseAnalyticsUploader: AnalyticsUploader {
    let http: SupabaseHTTP
    /// The signed-in user's token, or nil when signed out.
    let accessToken: @Sendable () async -> String?

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var osVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    func upload(_ records: [AnalyticsRecord], install: UUID) async throws {
        let events: [[String: Any]] = records.map {
            ["name": $0.name, "properties": $0.properties, "occurredAt": $0.occurredAt.ISO8601Format()]
        }
        _ = try await http.rpc("track_events", [
            "install": install.uuidString, "events": events,
            "app_version": Self.appVersion, "os_version": Self.osVersion,
        ], bearer: await accessToken())
    }

    func uploadCrash(_ payload: Data, install: UUID) async throws {
        let object = try JSONSerialization.jsonObject(with: payload)
        _ = try await http.rpc("report_crash", [
            "install": install.uuidString, "payload": object,
            "app_version": Self.appVersion, "os_version": Self.osVersion,
        ], bearer: await accessToken())
    }
}

private struct AnalyticsKey: EnvironmentKey {
    static let defaultValue = Analytics.disabled
}

extension EnvironmentValues {
    var analytics: Analytics {
        get { self[AnalyticsKey.self] }
        set { self[AnalyticsKey.self] = newValue }
    }
}
