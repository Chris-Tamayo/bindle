import Foundation

/// Free Pro given to an account on the server (Backend/scripts/pro-access.py).
struct ProGrant: Codable, Equatable, Sendable {
    let userID: UUID
    /// Nil: no end date.
    let until: Date?

    func isActive(at now: Date = .now) -> Bool {
        until.map { $0 > now } ?? true
    }

    /// "Free until Dec 23, 2027"
    var label: String {
        until.map { "Free until \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Free"
    }
}

/// Remembers the signed-in account's grant on this device.
struct ProGrantStore: @unchecked Sendable {
    static let key = "pro.grant"
    var defaults = UserDefaults.standard

    func load(for userID: UUID) -> ProGrant? {
        guard let data = defaults.data(forKey: Self.key),
              let grant = try? JSONDecoder().decode(ProGrant.self, from: data),
              grant.userID == userID else { return nil }
        return grant
    }

    func save(_ grant: ProGrant?) {
        defaults.set(grant.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key)
    }
}
