import SwiftUI

/// One pocket. Empty: quiet plus. Wanted: desaturated ~40% opacity, dashed
/// outline, "Wanted" label. Owned: full color with a small check (PRD: Design).
struct SlotView: View {
    let slot: Slot
    let position: Int
    var isMoveSource = false
    var isCompact = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isCompact ? BindleColor.hairline : BindleColor.background)

            switch slot.state {
            case .empty:
                if !isCompact {
                    Image(systemName: "plus")
                        .font(.title3.weight(.light))
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            case .wanted:
                // Planned but not owned: faded art and a "Need" tag (redesign).
                CardThumbnail(card: slot.card, cornerRadius: radius)
                    .opacity(0.4)
                if !isCompact {
                    Text("Need")
                        .font(.inter(.caption2, .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Rectangle().fill(BindleColor.surface))
                        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
                        .foregroundStyle(BindleColor.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(6)
                }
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
        if isMoveSource {
            shape.strokeBorder(BindleColor.accent, lineWidth: 2)
        } else if slot.state == .empty {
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

    var body: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<grid.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<grid.layout.columns, id: \.self) { column in
                        let index = row * grid.layout.columns + column
                        SlotView(slot: grid.slots[index], position: index, isCompact: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page preview, \(grid.progress.label)")
    }
}
