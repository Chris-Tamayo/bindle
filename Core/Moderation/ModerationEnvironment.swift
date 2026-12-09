import SwiftUI

private struct ModerationKey: EnvironmentKey {
    static let defaultValue: any ModerationService = UnavailableModerationService()
}

extension EnvironmentValues {
    var moderation: any ModerationService {
        get { self[ModerationKey.self] }
        set { self[ModerationKey.self] = newValue }
    }
}
