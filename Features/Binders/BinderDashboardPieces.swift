import SwiftUI

/// Side by side normally; stacked at accessibility text sizes, where a row
/// of three or four parts splits words mid-letter.
private struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing: CGFloat = BindleSpacing.sm
    @ViewBuilder var content: Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
        layout { content }
    }
}

/// "Pages 12" section heading.
struct SectionTitle: View {
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.inter(.headline))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            Spacer()
        }
    }
}

/// A page in the binder grid: preview, title, "7/9" and a check when done.
struct BinderPageTile: View {
    @Environment(\.isDesignView) private var isDesignView
    let page: Page

    var body: some View {
        let grid = page.grid
        let progress = grid.progress
        let finished = progress.owned == progress.capacity
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            PagePreview(grid: grid, background: page.binder?.pageBackground ?? .standard)
                .overlay(alignment: .topTrailing) {
                    if finished && !isDesignView {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(BindleColor.background, BindleColor.ink)
                            .background(Circle().fill(BindleColor.background))
                            .padding(4)
                    }
                }
            Text(page.title)
                .font(.inter(.caption, .semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(1)
            // Design view keeps the tile to the page and its name.
            Text("\(progress.owned)/\(progress.capacity)")
                .font(.inter(.caption2).monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .opacity(isDesignView ? 0 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(page.title), \(progress.owned) of \(progress.capacity) owned\(finished ? ", finished" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// A box the size of a page preview in `layout`, so tiles beside a page
/// line up with it whatever its pocket count.
private struct PageSizedBox<Content: View>: View {
    let layout: PageLayout
    @ViewBuilder var content: Content

    var body: some View {
        PagePreview(grid: PageGrid(layout: layout))
            .hidden()
            .overlay { content }
    }
}

/// One page centered in its row, as wide as a page in a two-page spread.
/// `gutter` is the space a spread leaves between its pages.
struct SinglePageRow: Layout {
    let gutter: CGFloat

    private func page(in width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width.map { max(0, ($0 - gutter) / 2) }, height: nil)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(page(in: proposal.width)) ?? .zero
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: page(in: bounds.width))
    }
}

/// The dashed "Add page" tile after the last page.
struct AddPageTile: View {
    var layout: PageLayout = .default

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            PageSizedBox(layout: layout) {
                RoundedRectangle(cornerRadius: BindleRadius.slot, style: .continuous)
                    .strokeBorder(
                        BindleColor.fieldBorder,
                        style: StrokeStyle(lineWidth: BindleMetrics.hairlineWidth, dash: [4, 3])
                    )
                    .overlay {
                        Image(systemName: "plus")
                            .font(BindleIcon.large)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
            }
            Text("Add page")
                .font(.inter(.caption, .semibold))
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Add page")
        .accessibilityAddTraits(.isButton)
    }
}

/// The master set in this binder: name, language, tier, progress, cost.
struct CompleteSetRow: View {
    let set: BinderDashboard.CompleteSet

    var body: some View {
        let tally = set.tally
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            AdaptiveStack(spacing: BindleSpacing.xxs) {
                Text("\(set.name) · \(set.language.shortLabel)")
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(set.isCustom ? "Custom" : set.tier.title)
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Rectangle().strokeBorder(BindleColor.hairline))
            }
            Text(tally.label)
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("masterSet.progress")
            ProgressView(value: tally.fraction).tint(BindleColor.accent)
            Text("\(tally.missing) missing · \(tally.costLabel)")
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            if let note = tally.value.coverageNote {
                Text(note).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
            // Lower tiers' progress, shown separately (PRD v1.4 B).
            ForEach(set.tierTallies.dropLast(), id: \.tier) { lower in
                Text("\(lower.tier.title): \(lower.tally.label)")
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("masterSet.progress.\(lower.tier.rawValue)")
            }
            Text(set.isCustom ? CustomMasterSet.summary : "\(set.tier.title): \(set.tier.summary)")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(BindleSpacing.sm)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
    }
}

/// A missing card: tap opens its page; Buy opens the buy sheet.
struct MissingCardRow: View {
    let entry: WishlistEntry
    let price: CardPrice?
    let page: Page
    /// The page name only helps when the binder has more than one page.
    var showsPage = true
    var isLoadingPrice = false
    let buy: () -> Void

    private var subtitle: String {
        guard showsPage, let title = entry.pageTitle, !title.isEmpty else { return entry.card.subtitle }
        return "\(entry.card.subtitle) · \(title)"
    }

    var body: some View {
        AdaptiveStack {
            NavigationLink(value: page) {
                AdaptiveStack {
                    CardThumbnail(card: entry.card).frame(width: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.card.name)
                            .font(BindleFont.body(.semibold))
                            .foregroundStyle(BindleColor.ink)
                        Text(subtitle)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // No price: say nothing rather than repeat "No price data" on every row.
                    if isLoadingPrice {
                        SkeletonBlock(width: 52, height: 14).skeleton(label: "Loading price")
                    } else if let price {
                        Text(Money.format(price.marketPrice, currency: price.currency))
                            .font(BindleFont.body.monospacedDigit())
                            .foregroundStyle(BindleColor.ink)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("binder.missing.\(entry.card.name)")
            Button("Buy", action: buy)
                .font(BindleFont.meta(.semibold))
                .padding(.horizontal, 12)
                .frame(minHeight: BindleMetrics.minTapTarget)
                .foregroundStyle(BindleColor.background)
                // Solid black, like Wishlist's Buy (owner, 2026-12-12).
                .background(Rectangle().fill(BindleColor.ink).frame(height: 32))
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .accessibilityLabel("Buy \(entry.card.name)")
        }
    }
}
