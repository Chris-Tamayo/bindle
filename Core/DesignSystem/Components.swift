import SwiftUI

/// The app's button: square corners, 44pt minimum height. Primary is solid
/// ink with background-colored text; secondary is a 1pt ink outline
/// (owner, 2026-12-10: Squarespace-inspired). The name predates the square look.
struct PillButtonStyle: ButtonStyle {
    /// `selected` is a chip or toggle that is on: baby blue fill, midnight text.
    enum Kind { case primary, secondary, selected }
    var kind: Kind = .primary
    /// Filter chips and small row buttons: 44pt instead of 48pt.
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, compact: compact)
    }
}

/// The pill itself: a view, so it can read whether the button is enabled.
private struct PillBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: PillButtonStyle.Kind
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(compact ? BindleFont.body(.medium) : BindleFont.body(.semibold))
            .padding(.horizontal, compact ? 14 : BindleSpacing.md)
            .frame(minHeight: compact ? BindleMetrics.minTapTarget : BindleMetrics.fieldHeight)
            .foregroundStyle(foreground)
            .background(Rectangle().fill(fill))
            .overlay(
                Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth)
            )
            // Disabled reads as disabled (e.g. "Email me a code" before the address is valid).
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .primary: BindleColor.background
        case .secondary: BindleColor.ink
        case .selected: BindleColor.onAccent
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: BindleColor.ink
        case .secondary: BindleColor.surface
        case .selected: BindleColor.accentFill
        }
    }
}

/// Empty state that always names the next action (PRD Q29).
struct EmptyStateView: View {
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        // Centered when it fits; scrolls at large Dynamic Type sizes so the
        // text never runs under the navigation title or the tab bar.
        ViewThatFits(in: .vertical) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView { content.frame(maxWidth: .infinity) }
        }
        .background(BindleColor.background)
    }

    private var content: some View {
        VStack(spacing: BindleSpacing.sm) {
            Text(title)
                .font(BindleFont.title)
                .tracking(BindleTracking.title)
                .foregroundStyle(BindleColor.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("emptyState.action")
                    .padding(.top, BindleSpacing.xs)
            }
        }
        .padding(BindleSpacing.pageMargin)
    }
}

/// A preview of the abstract 3x3 grid used for the app icon and placeholders.
struct GridMark: View {
    var size: CGFloat = 64

    var body: some View {
        let gap = size * 0.06
        let cell = (size - gap * 2) / 3
        VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { column in
                        RoundedRectangle(cornerRadius: cell * 0.2)
                            .fill(row == 1 && column == 1 ? BindleColor.accentFill : BindleColor.hairline)
                            .frame(width: cell, height: cell)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
