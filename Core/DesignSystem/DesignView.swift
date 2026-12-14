import SwiftUI

/// Design view: every card in full color with no owned or missing marks,
/// so a page (or a whole binder of pages) can be looked at just for its
/// design. Off by default, where missing cards sit a little greyed out.
private struct DesignViewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isDesignView: Bool {
        get { self[DesignViewKey.self] }
        set { self[DesignViewKey.self] = newValue }
    }
}

/// The binder-level choice, remembered per binder so a page opened from a
/// binder in design view opens in design view too.
enum DesignViewSetting {
    static func key(for binderID: UUID) -> String { "binder.designView.\(binderID.uuidString)" }

    static func isOn(for binderID: UUID?, defaults: UserDefaults = .standard) -> Bool {
        guard let binderID else { return false }
        return defaults.bool(forKey: key(for: binderID))
    }

    static func set(_ isOn: Bool, for binderID: UUID, defaults: UserDefaults = .standard) {
        defaults.set(isOn, forKey: key(for: binderID))
    }
}

/// The eye in the header: open eye shows the design alone, slashed eye
/// goes back to showing what's missing.
struct DesignViewButton: View {
    @Binding var isOn: Bool
    var identifier: String

    var body: some View {
        HeaderIconButton(isOn ? "Show missing cards" : "Design view", systemImage: isOn ? "eye.slash" : "eye") {
            withAnimation(.easeInOut(duration: 0.2)) { isOn.toggle() }
        }
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityIdentifier(identifier)
    }
}
