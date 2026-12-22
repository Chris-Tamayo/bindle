import SwiftUI

/// A text button for headers and toolbars, such as Edit, Cancel and Done.
/// Semibold for the action that confirms a sheet (Save, Create).
struct HeaderTextButton: View {
    let title: String
    var weight: Font.Weight = .medium
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PlainTextButtonStyle(weight: weight))
            .lineLimit(1)
            // A toolbar offers only the 44pt minimum, which would break "Cancel"
            // in two. Sizing the whole button to its text keeps it all tappable.
            .fixedSize()
    }
}

/// Bare ink text on a 44pt target: no outline, fill or glass. For buttons that
/// leave or finish a screen (Later, Cancel, Done), in a toolbar or under a
/// primary button (owner, 2026-12-22).
struct PlainTextButtonStyle: ButtonStyle {
    var weight: Font.Weight = .medium

    func makeBody(configuration: Configuration) -> some View {
        PlainTextBody(configuration: configuration, weight: weight)
    }
}

/// A view, so it can read whether the button is enabled.
private struct PlainTextBody: View {
    let configuration: ButtonStyleConfiguration
    let weight: Font.Weight
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(BindleFont.body(weight))
            .foregroundStyle(BindleColor.ink)
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Bottom bars

extension View {
    /// A sheet's one primary button, docked under its content: surface with a
    /// hairline on top (DESIGN.md, Sheets).
    func sheetActionBar(@ViewBuilder content: () -> some View) -> some View {
        let bar = VStack(alignment: .leading, spacing: BindleSpacing.xs, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.row)
            .background(BindleColor.surface)
            .overlay(alignment: .top) {
                Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
            }
        return safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }
}
