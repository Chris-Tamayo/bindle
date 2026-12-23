import SwiftUI

/// The MyBinder picks picture: a star on a solid ink circle, like an
/// "Editor's pick" seal (Chris, 2026-12-23). The words beside it say what it
/// means, so VoiceOver skips it.
struct PicksBadge: View {
    enum Size {
        /// Beside a line of text.
        case small
        /// In a creator's row, where a person's icon would be.
        case row
    }

    var size: Size = .small
    @ScaledMetric(relativeTo: .footnote) private var smallDiameter: CGFloat = 18
    @ScaledMetric(relativeTo: .title3) private var rowDiameter: CGFloat = 32

    var body: some View {
        let diameter = size == .small ? smallDiameter : rowDiameter
        Image(systemName: "star.fill")
            .font(size == .small ? BindleIcon.badge : BindleIcon.row)
            .foregroundStyle(BindleColor.background)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(BindleColor.ink))
            .accessibilityHidden(true)
    }
}

/// "MyBinder picks" with its star, wherever a page has no creator to open.
struct PicksLabel: View {
    let text: String
    let showsBadge: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Above the words at accessibility sizes, so they get the full width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BindleSpacing.xxs))
            : AnyLayout(HStackLayout(spacing: BindleSpacing.xxs))
        layout {
            if showsBadge { PicksBadge() }
            Text(text)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
