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

/// The check circle in the header, the same symbol and words as "Highlight
/// cards I own" on Discover. Filled: cards you don't own are greyed out.
/// Outline: the design alone, every card in full color.
struct DesignViewButton: View {
    /// Whether design view is on, which is the highlight being off.
    @Binding var isOn: Bool
    var identifier: String

    var body: some View {
        HeaderIconButton("Highlight cards I own", systemImage: isOn ? "checkmark.circle" : "checkmark.circle.fill") {
            withAnimation(.easeInOut(duration: 0.2)) { isOn.toggle() }
        }
        // The check symbol reads as selected by itself; On or Off says it instead.
        .accessibilityRemoveTraits(.isSelected)
        .accessibilityValue(isOn ? "Off" : "On")
        .accessibilityIdentifier(identifier)
    }
}
