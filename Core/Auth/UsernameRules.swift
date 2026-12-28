import Foundation

/// What a username may look like: Instagram's rules plus a 3 character minimum
/// (Chris, 2026-12-23). The server has the final say, with the same rules and
/// wording in `username_problem` (migration 20261231000800).
enum UsernameRules {
    static let hint = "3-30 letters, numbers, periods or underscores."

    private static let length = 3...30
    private static let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_.")

    /// The form a username is stored and looked up in.
    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Fine so far, but too short or ending in a period: more typing can fix it.
    static func isUnfinished(_ name: String) -> Bool {
        guard name.allSatisfy(allowed.contains), !name.hasPrefix("."), !name.contains("..") else { return false }
        return name.count < length.lowerBound || (name.hasSuffix(".") && name.count < length.upperBound)
    }

    /// Why the text can't be a username, or nil when its format is fine.
    static func problem(with text: String) -> String? {
        let name = normalized(text)
        guard length.contains(name.count), name.allSatisfy(allowed.contains) else {
            return "Use 3-30 letters, numbers, periods or underscores."
        }
        guard !name.hasPrefix("."), !name.hasSuffix("."), !name.contains("..") else {
            return "A username can't start or end with a period, or have two in a row."
        }
        return nil
    }
}
