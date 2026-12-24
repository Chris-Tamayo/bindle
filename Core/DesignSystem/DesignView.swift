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

/// "Highlight owned" on a page and on a binder. On: cards you don't own are greyed
/// out. Off: design view, every card in full color.
struct HighlightOwnedSwitch: View {
    /// The switch reads the other way round from design view, which is no fading.
    @Binding var isDesignView: Bool
    let identifier: String

    var body: some View {
        let isOn = Binding { !isDesignView } set: { isDesignView = !$0 }
        HStack(spacing: BindleSpacing.xs) {
            Text("Highlight owned")
                .font(BindleFont.body(.medium))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Toggle("Highlight owned", isOn: isOn.animation(.easeInOut(duration: 0.2)))
                .labelsHidden()
                .tint(BindleColor.switchOn)
                .accessibilityHint("Greys out the cards you don't own yet")
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: BindleMetrics.minTapTarget)
    }
}
