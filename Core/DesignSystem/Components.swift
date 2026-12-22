import SwiftUI

/// The app's button: square corners, 44pt minimum height. Primary is solid
/// accent with `onAccent` text; secondary is a 1pt ink outline
/// (owner, 2026-12-10: Squarespace-inspired). The name predates the square look.
struct PillButtonStyle: ButtonStyle {
    /// `selected` is solid ink: a chip or toggle that is on, and utility
    /// actions like Retry and Refresh (owner, 2026-12-12). No kind is blue.
    /// `plain` is bare text at the same size: every action that isn't the
    /// primary one in a sheet or pop-up (owner, 2026-12-22: no borders there).
    enum Kind { case primary, secondary, selected, plain }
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
            // Room above and below when large text outgrows the minimum height.
            .padding(.vertical, BindleSpacing.xs)
            .frame(minHeight: compact ? BindleMetrics.minTapTarget : BindleMetrics.fieldHeight)
            .foregroundStyle(foreground)
            .background(Rectangle().fill(fill))
            .overlay(
                Rectangle().strokeBorder(border,
                                         lineWidth: BindleMetrics.hairlineWidth)
            )
            .contentShape(Rectangle())
            // Disabled reads as disabled (e.g. "Email me a code" before the address is valid).
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .primary: BindleColor.onAccent
        case .secondary, .plain: BindleColor.ink
        case .selected: BindleColor.background
        }
    }

    private var border: Color {
        switch kind {
        case .primary: BindleColor.actionBorder
        case .secondary, .selected: BindleColor.ink
        case .plain: .clear
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: BindleColor.accentFill
        case .secondary: BindleColor.surface
        case .selected: BindleColor.ink
        case .plain: .clear
        }
    }
}

/// Empty state that always names the next action (PRD Q29). Left-aligned and
/// near the top, like the rest of the screen it sits in (owner, 2026-12-11:
/// centered blocks made screens look like "two different apps").
struct EmptyStateView: View {
    let title: String
    let message: String
    var actionTitle: String?
    /// Blue only for creating something (New binder, Add a card). Retry,
    /// Refresh and Clear filters are solid black (`.selected`).
    var actionKind: PillButtonStyle.Kind = .primary
    var action: (() -> Void)?
    /// A second, outlined choice under the first (e.g. Master set binder).
    var secondaryTitle: String?
    var secondaryAction: (() -> Void)?

    /// `action` stays last, so a trailing closure is the main action.
    init(
        title: String,
        message: String,
        actionTitle: String? = nil,
        actionKind: PillButtonStyle.Kind = .primary,
        secondaryTitle: String? = nil,
        secondaryAction: (() -> Void)? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.actionKind = actionKind
        self.secondaryTitle = secondaryTitle
        self.secondaryAction = secondaryAction
        self.action = action
    }

    var body: some View {
        // Centered in the space under the header, on every screen.
        GeometryReader { proxy in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(BindleColor.background)
    }

    private var content: some View {
        VStack(alignment: .center, spacing: BindleSpacing.xs) {
            Text(title)
                .font(BindleFont.title)
                .tracking(BindleTracking.title)
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PillButtonStyle(kind: actionKind))
                    .accessibilityIdentifier("emptyState.action")
                    .padding(.top, BindleSpacing.xs)
            }
            if let secondaryTitle, let secondaryAction {
                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("emptyState.secondaryAction")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 320)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.lg)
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
                            .fill(row == 1 && column == 1 ? BindleColor.ink : BindleColor.hairline)
                            .frame(width: cell, height: cell)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
