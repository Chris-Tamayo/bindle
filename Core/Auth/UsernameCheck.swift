import Foundation

/// What the username screens say under the field as someone types
/// (Chris, 2026-12-28).
enum UsernameCheck: Equatable {
    /// Too early to say: blank, too short or ending in a period so far.
    case typing
    /// Asking the server.
    case checking
    case available
    /// Taken, blocked or not a valid username, in words to show.
    case problem(String)
    /// The server couldn't be asked. Saving is still allowed; it checks again.
    case unknown

    /// How long typing has to pause before the server is asked.
    static let pause = Duration.milliseconds(400)

    var allowsSaving: Bool { self == .available || self == .unknown }

    /// What can be said without the server. `.checking` means it's worth asking.
    init(typed text: String) {
        let name = UsernameRules.normalized(text)
        // "as" and "ash." are on the way to a fine name, so they aren't errors yet.
        if name.isEmpty || UsernameRules.isUnfinished(name) {
            self = .typing
        } else if let problem = UsernameRules.problem(with: name) {
            self = .problem(problem)
        } else {
            self = .checking
        }
    }
}

extension AuthService {
    /// Asks the server about a name the app's own rules allow. The person's
    /// current username counts as available.
    func checkUsername(_ text: String) async -> UsernameCheck {
        do {
            if let problem = try await usernameProblem(text) { return .problem(problem) }
            return .available
        } catch {
            return .unknown
        }
    }
}
