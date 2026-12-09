import Foundation

/// Why something is reported (PRD: report with reason categories).
enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case spam, inappropriate, harassment, impersonation, copyright, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam: "Spam or repeated pages"
        case .inappropriate: "Inappropriate title, tags or cards"
        case .harassment: "Harassment or hate"
        case .impersonation: "Pretending to be someone else"
        case .copyright: "Copyright or proxies"
        case .other: "Something else"
        }
    }
}

enum ReportTarget: Hashable, Sendable {
    case page(UUID)
    case user(UUID)

    var kind: String {
        switch self {
        case .page: "page"
        case .user: "user"
        }
    }

    var id: UUID {
        switch self {
        case .page(let id), .user(let id): id
        }
    }
}

struct BlockedUser: Decodable, Identifiable, Equatable, Sendable {
    let id: UUID
    let username: String?
    let blockedAt: Date
}

/// One reported page or user in the moderation queue.
struct ModerationItem: Decodable, Identifiable, Equatable, Sendable {
    let targetType: String
    let targetId: UUID
    let reportCount: Int
    let reasons: [String]
    let details: [String]?
    let firstReportedAt: Date
    let title: String?
    let ownerUsername: String?
    let ownerId: UUID?
    let isHeld: Bool
    let moderationStatus: String?

    var id: String { "\(targetType)-\(targetId)" }
    var isPage: Bool { targetType == "page" }

    var reasonLabels: String {
        reasons.compactMap { ReportReason(rawValue: $0)?.title }.joined(separator: " · ")
    }
}

enum ModerationAction: String, Sendable {
    case restore, hold, remove
}

protocol ModerationService: Sendable {
    func report(_ target: ReportTarget, reason: ReportReason, details: String) async throws
    func block(_ user: UUID) async throws
    func unblock(_ user: UUID) async throws
    func blockedUsers() async throws -> [BlockedUser]
    func queue() async throws -> [ModerationItem]
    func moderatePage(_ page: UUID, action: ModerationAction, note: String?) async throws
    func suspend(_ user: UUID, days: Int, note: String?) async throws
    func dismissReports(on target: ReportTarget, note: String?) async throws
}

struct SupabaseModerationService: ModerationService {
    let http: SupabaseHTTP
    let accessToken: @Sendable () async throws -> String

    func report(_ target: ReportTarget, reason: ReportReason, details: String) async throws {
        try await call("report_content", ["kind": target.kind, "target": target.id.uuidString, "why": reason.rawValue, "note": details])
    }

    func block(_ user: UUID) async throws {
        try await call("block_user", ["target": user.uuidString])
    }

    func unblock(_ user: UUID) async throws {
        try await call("unblock_user", ["target": user.uuidString])
    }

    func blockedUsers() async throws -> [BlockedUser] {
        try decode(try await http.rpc("my_blocks", [:], bearer: try await accessToken()))
    }

    func queue() async throws -> [ModerationItem] {
        try decode(try await http.rpc("moderation_queue", [:], bearer: try await accessToken()))
    }

    func moderatePage(_ page: UUID, action: ModerationAction, note: String?) async throws {
        try await call("moderate_page", ["target": page.uuidString, "action": action.rawValue, "note": note ?? NSNull()])
    }

    func suspend(_ user: UUID, days: Int, note: String?) async throws {
        try await call("suspend_user", ["target": user.uuidString, "days": days, "note": note ?? NSNull()])
    }

    func dismissReports(on target: ReportTarget, note: String?) async throws {
        try await call("dismiss_reports", ["kind": target.kind, "target": target.id.uuidString, "note": note ?? NSNull()])
    }

    private func call(_ function: String, _ params: [String: Any]) async throws {
        _ = try await http.rpc(function, params, bearer: try await accessToken())
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try SupabaseDate.decoder.decode(T.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// No backend: reporting and blocking need an account, so every call explains that.
struct UnavailableModerationService: ModerationService {
    private var unavailable: SupabaseError { .message("Sign in to report or block. Accounts aren't set up in this build.") }

    func report(_ target: ReportTarget, reason: ReportReason, details: String) async throws { throw unavailable }
    func block(_ user: UUID) async throws { throw unavailable }
    func unblock(_ user: UUID) async throws { throw unavailable }
    func blockedUsers() async throws -> [BlockedUser] { [] }
    func queue() async throws -> [ModerationItem] { [] }
    func moderatePage(_ page: UUID, action: ModerationAction, note: String?) async throws { throw unavailable }
    func suspend(_ user: UUID, days: Int, note: String?) async throws { throw unavailable }
    func dismissReports(on target: ReportTarget, note: String?) async throws { throw unavailable }
}

/// Support and legal links, from Info.plist (filled from Config/*.xcconfig).
/// Empty until the owner provides them; the app hides a missing link.
struct LegalLinks: Equatable, Sendable {
    let terms: URL?
    let privacy: URL?
    let supportEmail: String?

    init(terms: URL?, privacy: URL?, supportEmail: String?) {
        self.terms = terms
        self.privacy = privacy
        self.supportEmail = supportEmail
    }

    init(infoDictionary: [String: Any]) {
        func value(_ key: String) -> String? {
            let text = (infoDictionary[key] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
            return text.isEmpty ? nil : text
        }
        terms = value("BindleTermsURL").flatMap(URL.init(string:))
        privacy = value("BindlePrivacyURL").flatMap(URL.init(string:))
        supportEmail = value("BindleSupportEmail")
    }

    static let current = LegalLinks(infoDictionary: Bundle.main.infoDictionary ?? [:])

    var supportURL: URL? { supportEmail.flatMap { URL(string: "mailto:\($0)") } }
}
