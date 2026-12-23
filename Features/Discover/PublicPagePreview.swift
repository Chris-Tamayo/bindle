import SwiftUI

/// A public page as one picture, for feeds and lists: full color, or with the
/// viewer's own cards highlighted (`PublicPageLook`).
struct PublicPagePreview: View {
    let grid: PageGrid
    @Environment(\.publicPageLook) private var look

    var body: some View {
        PagePreview(grid: look.grid(grid))
            .environment(\.isDesignView, !look.highlightsOwned)
            .accessibilityLabel(label)
    }

    private var label: String {
        (["Page preview"] + [look.ownedLabel(grid)].compactMap { $0 }).joined(separator: ", ")
            + ": " + grid.cards.map(\.name).joined(separator: ", ")
    }
}

extension PublicPagePreview {
    /// The preview at an exact height, as wide as its page size needs.
    func fitted(height: CGFloat) -> some View {
        frame(width: grid.layout.previewWidth(forHeight: height), height: height)
    }
}

/// A preview in a column of page tiles. Every page size takes the space of a
/// 9-pocket page, so tiles side by side are the same height.
struct PublicPageTilePreview: View {
    let grid: PageGrid

    /// Two tiles a row, lined up at the top when one has a longer caption.
    static let columns = [
        GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top),
    ]

    var body: some View {
        Color.clear
            .aspectRatio(PageLayout.pocket9.previewWidth(forHeight: 1000) / 1000, contentMode: .fit)
            .overlay {
                GeometryReader { space in
                    let height = min(
                        space.size.height,
                        space.size.width * 1000 / grid.layout.previewWidth(forHeight: 1000)
                    )
                    PublicPagePreview(grid: grid)
                        .fitted(height: height)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
    }
}

/// An opened public page: the same grid, where each card opens its details.
struct PublicPageCards: View {
    let grid: PageGrid
    @Environment(\.publicPageLook) private var look

    var body: some View {
        let shown = look.grid(grid)
        Grid(horizontalSpacing: BindleSpacing.xxs, verticalSpacing: BindleSpacing.xxs) {
            ForEach(0..<shown.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<shown.layout.columns, id: \.self) { column in
                        let index = row * shown.layout.columns + column
                        pocket(shown.slots[index], at: index)
                    }
                }
            }
        }
        .environment(\.isDesignView, !look.highlightsOwned)
    }

    @ViewBuilder
    private func pocket(_ slot: Slot, at index: Int) -> some View {
        let picture = SlotView(slot: slot, position: index, isCompact: true)
        if let card = slot.card {
            NavigationLink(value: card) { picture }
                .buttonStyle(.plain)
                .accessibilityLabel(label(card, isOwned: slot.state == .owned))
                .accessibilityHint("Opens the card")
                .accessibilityIdentifier("publicPage.card.\(index)")
        } else {
            picture
        }
    }

    private func label(_ card: CardRef, isOwned: Bool) -> String {
        let name = "\(card.name), \(card.subtitle)"
        guard look.highlightsOwned else { return name }
        return name + (isOwned ? ", you own it" : ", you don't own it")
    }
}

/// What the page's cards cost: the whole page, or what the viewer still needs
/// while their cards are highlighted.
struct PublicPageMoneyLabel: View {
    let grid: PageGrid
    /// Off where the ownership count is already shown (the feed's creator row).
    var showsOwned = true
    @Environment(PriceStore.self) private var store
    @Environment(\.publicPageLook) private var look

    var body: some View {
        let value = store.value(of: look.grid(grid))
        let cost = look.highlightsOwned ? value.costLabel : value.totalLabel
        Text([cost, showsOwned ? look.ownedLabel(grid) : nil].compactMap { $0 }.joined(separator: " · "))
            .task(id: grid.cards.map(\.id)) { await store.load(grid.cards) }
    }
}

/// The header menu that switches the highlight on and off, for every public page.
struct HighlightOwnedMenu: View {
    @AppStorage(PublicPageLook.storageKey) private var highlightsOwned = false

    var body: some View {
        Menu {
            Toggle("Highlight cards I own", isOn: $highlightsOwned)
                .accessibilityIdentifier("discover.highlightOwned.toggle")
        } label: {
            HeaderIcon(systemImage: highlightsOwned ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .accessibilityLabel("Highlight cards I own")
        .accessibilityValue(highlightsOwned ? "On" : "Off")
        .accessibilityIdentifier("discover.highlightOwned")
    }
}
