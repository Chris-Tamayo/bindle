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
            RoundedRectangle(cornerRadius: BindleRadius.slot, style: .continuous)
                .fill(BindleColor.surface)

            switch slot.state {
            case .empty:
                if !isCompact {
                    Image(systemName: "plus")
                        .font(.title3.weight(.light))
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            case .wanted:
                CardThumbnail(card: slot.card, cornerRadius: BindleRadius.slot - 2)
                    .saturation(0)
                    .opacity(0.4)
                    .padding(isCompact ? 1 : 3)
                if !isCompact {
                    Text("Wanted")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(BindleColor.surface))
                        .foregroundStyle(BindleColor.ink)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, BindleSpacing.xs)
                }
            case .owned:
                CardThumbnail(card: slot.card, cornerRadius: BindleRadius.slot - 2)
                    .padding(isCompact ? 1 : 3)
                if !isCompact {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(BindleColor.accent, BindleColor.surface)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(BindleSpacing.xxs + 2)
                }
            }
        }
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
        .overlay(border)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("slot.\(position)")
    }

    @ViewBuilder
    private var border: some View {
        let shape = RoundedRectangle(cornerRadius: BindleRadius.slot, style: .continuous)
        if isMoveSource {
            shape.strokeBorder(BindleColor.accent, lineWidth: 2)
        } else if slot.state == .wanted {
            shape.strokeBorder(BindleColor.secondaryInk, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        } else {
            shape.strokeBorder(BindleColor.hairline, lineWidth: BindleMetrics.hairlineWidth)
        }
    }

    private var accessibilityText: String {
        let place = "Pocket \(position + 1)"
        guard let card = slot.card else { return "\(place), empty" }
        let state = slot.state == .owned ? "owned" : "wanted"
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
