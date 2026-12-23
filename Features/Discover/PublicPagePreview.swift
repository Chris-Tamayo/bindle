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

/// The header button for the highlight: a sheet from the bottom edge, like
/// every other pop-up, turns it on or off for every public page.
struct HighlightOwnedButton: View {
    @AppStorage(PublicPageLook.storageKey) private var highlightsOwned = false
    @State private var isAsking = false

    var body: some View {
        HeaderIconButton(
            "Highlight cards I own", systemImage: highlightsOwned ? "checkmark.circle.fill" : "checkmark.circle"
        ) { isAsking = true }
            .accessibilityValue(highlightsOwned ? "On" : "Off")
            .accessibilityIdentifier("discover.highlightOwned")
            .highlightOwnedSheet(isPresented: $isAsking)
    }
}

private struct HighlightOwnedSheet: ViewModifier {
    @Binding var isPresented: Bool
    @AppStorage(PublicPageLook.storageKey) private var highlightsOwned = false

    func body(content: Content) -> some View {
        content.confirmSheet(isPresented: $isPresented) {
            ConfirmPrompt(
                title: "Highlight cards I own",
                message: highlightsOwned
                    ? "On. Cards you don't own are greyed out on every public page."
                    : "Greys out the cards you don't own on every public page, so yours stand out.",
                actions: [ConfirmAction(highlightsOwned ? "Show all in full color" : "Highlight my cards") {
                    highlightsOwned.toggle()
                }]
            )
        }
    }
}

extension View {
    /// Asks to turn the highlight on or off, for the header button and Discover's "My cards".
    func highlightOwnedSheet(isPresented: Binding<Bool>) -> some View {
        modifier(HighlightOwnedSheet(isPresented: isPresented))
    }
}
