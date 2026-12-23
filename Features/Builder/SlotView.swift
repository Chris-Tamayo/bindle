import SwiftUI

/// One pocket. Empty: quiet plus. Wanted: greyed out a little. Owned: full
/// color. In design view every card is full color with no marks.
struct SlotView: View {
    @Environment(\.isDesignView) private var isDesignView
    let slot: Slot
    let position: Int
    var isCompact = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isCompact ? BindleColor.hairline : BindleColor.background)

            switch slot.state {
            case .empty:
                if !isCompact {
                    Image(systemName: "plus")
                        .font(BindleIcon.large)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            case .wanted:
                // Planned but not owned: the art a little greyed out, no tag,
                // so the page still reads as a design. Design view shows it
                // in full color like an owned card.
                CardThumbnail(card: slot.card, cornerRadius: radius)
                    .grayscale(isDesignView ? 0 : 0.6)
                    .opacity(isDesignView ? 1 : 0.6)
            case .owned:
                CardThumbnail(card: slot.card, cornerRadius: radius)
            }
        }
        // The tag and "+" sit inside a card-sized pocket, and VoiceOver reads the
        // pocket's label, so they stop growing before they burst the grid.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
        .overlay(border)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("slot.\(position)")
    }

    private var radius: CGFloat { isCompact ? 2 : 7 }

    @ViewBuilder
    private var border: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if slot.state == .empty {
            shape.strokeBorder(BindleColor.secondaryInk.opacity(0.35), style: StrokeStyle(lineWidth: isCompact ? 0.5 : 1.5, dash: [4, 3]))
        } else {
            EmptyView()
        }
    }

    private var accessibilityText: String {
        let place = "Pocket \(position + 1)"
        guard let card = slot.card else { return "\(place), empty" }
        let state = slot.state == .owned ? "owned" : "needed, not owned yet"
        return "\(place), \(card.name), \(card.subtitle), \(state)"
    }
}

/// Read-only page preview for lists. Preserves the binder grid.
struct PagePreview: View {
    let grid: PageGrid
    /// The binder's page background, drawn just past the pockets so the
    /// preview keeps its size. The default draws none, as before.
    var background: PageBackground = .standard

    var body: some View {
        Grid(horizontalSpacing: PageLayout.previewGap, verticalSpacing: PageLayout.previewGap) {
            ForEach(0..<grid.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<grid.layout.columns, id: \.self) { column in
                        let index = row * grid.layout.columns + column
                        SlotView(slot: grid.slots[index], position: index, isCompact: true)
                    }
                }
            }
        }
        .pageSurface(background)
        .background {
            if background != .standard { background.fill.padding(-3) }
        }
        // One picture: the card art's printed text isn't read on its own, so
        // the label names the cards instead.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(Self.label(grid))
    }

    /// "Page preview, 5 of 9 owned: Entei, Entei V, Lugia"
    static func label(_ grid: PageGrid) -> String {
        let names = grid.cards.map(\.name)
        return "Page preview, \(grid.progress.label)" + (names.isEmpty ? "" : ": " + names.joined(separator: ", "))
    }
}
