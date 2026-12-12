import SwiftUI

/// Skeleton placeholders shown while content loads: grey shapes in the
/// layout of the real content, with a soft shimmer. Reduce Motion turns the
/// shimmer into a still fill. VoiceOver hears one "Loading" element.
struct SkeletonShimmer: ViewModifier {
    /// UI tests get the still fill too: a never-ending animation keeps the app
    /// from going idle, and XCUITest then waits ~15 s before every tap.
    private static let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { systemReduceMotion || Self.isUITesting }
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.22), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * 0.6)
                        .offset(x: phase * proxy.size.width * 1.6)
                    }
                    .blendMode(.plusLighter)
                    .allowsHitTesting(false)
                }
            }
            .mask(content)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

extension View {
    /// Marks a skeleton: shimmer, and a single "Loading" element for VoiceOver.
    func skeleton(label: String = "Loading") -> some View {
        modifier(SkeletonShimmer())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier("skeleton")
    }
}

/// One grey block.
struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat = 12
    var cornerRadius: CGFloat = 4

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(BindleColor.hairline)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// A card-shaped block at the 245:337 card ratio.
struct SkeletonCard: View {
    var cornerRadius: CGFloat = BindleRadius.card

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(BindleColor.hairline)
            .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
    }
}

/// Card search results while loading: grid cells or list rows.
struct SkeletonCardResults: View {
    var columns: Int?
    var spacing: CGFloat = 10

    var body: some View {
        ScrollView {
            if let columns {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns),
                    spacing: BindleSpacing.md
                ) {
                    ForEach(0..<columns * 4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 6) {
                            SkeletonCard()
                            SkeletonBlock(height: 10)
                            SkeletonBlock(width: 48, height: 10)
                        }
                    }
                }
                .padding(.horizontal, BindleSpacing.md)
                .padding(.vertical, BindleSpacing.sm)
            } else {
                VStack(spacing: BindleSpacing.sm) {
                    ForEach(0..<10, id: \.self) { _ in SkeletonRow() }
                }
                .padding(BindleSpacing.sm)
            }
        }
        .scrollDisabled(true)
        .skeleton(label: "Loading cards")
    }
}

/// A list row: small card on the left, two text lines.
struct SkeletonRow: View {
    var showsThumbnail = true

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            if showsThumbnail { SkeletonCard(cornerRadius: 4).frame(width: 44) }
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: 160, height: 14)
                SkeletonBlock(width: 100, height: 10)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Text-only rows (notifications, prices).
struct SkeletonTextRows: View {
    var count = 3

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            ForEach(0..<count, id: \.self) { _ in SkeletonRow(showsThumbnail: false) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .skeleton()
    }
}

/// A page tile: a 3x3 grid of card blocks plus title lines.
struct SkeletonPageTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    GridRow { ForEach(0..<3, id: \.self) { _ in SkeletonCard(cornerRadius: 3) } }
                }
            }
            SkeletonBlock(height: 12)
            SkeletonBlock(width: 80, height: 10)
        }
    }
}

/// Public page results while loading: two-across page tiles.
struct SkeletonPageGrid: View {
    var count = 4

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())],
                  spacing: BindleSpacing.md) {
            ForEach(0..<count, id: \.self) { _ in SkeletonPageTile() }
        }
        .skeleton(label: "Loading pages")
    }
}

/// One feed item while the feed loads: creator row, page, action row.
struct SkeletonFeedItem: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            Spacer(minLength: 0)
            HStack(spacing: BindleSpacing.xs) {
                Circle().fill(BindleColor.hairline).frame(width: 32, height: 32)
                SkeletonBlock(width: 120, height: 12)
            }
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    GridRow { ForEach(0..<3, id: \.self) { _ in SkeletonCard(cornerRadius: BindleRadius.slot) } }
                }
            }
            .padding(12)
            .background(Rectangle().fill(BindleColor.surface))
            HStack(spacing: BindleSpacing.md) {
                ForEach(0..<3, id: \.self) { _ in SkeletonBlock(width: 44, height: 20) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, BindleSpacing.md)
        .skeleton(label: "Loading feed")
    }
}
