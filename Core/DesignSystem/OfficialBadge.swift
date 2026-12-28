import SwiftUI

/// The picture for MyBinder's own account: a star on a solid ink circle
/// (Chris, 2026-12-23). The username beside it says whose it is, so VoiceOver
/// skips it.
struct OfficialBadge: View {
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

/// "@ash", or "@mybinder" with its star.
struct CreatorLabel: View {
    let text: String
    let isOfficial: Bool
    var color = BindleColor.secondaryInk
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Above the words at accessibility sizes, so they get the full width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BindleSpacing.xxs))
            : AnyLayout(HStackLayout(spacing: BindleSpacing.xxs))
        layout {
            if isOfficial { OfficialBadge() }
            Text(text)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
