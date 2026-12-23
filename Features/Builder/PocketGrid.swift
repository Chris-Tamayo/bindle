import SwiftUI

/// The binder page's pockets. Press and hold a card to pick it up; as you drag,
/// the card in the pocket under it slides over to the pocket you lifted from
/// and a dashed outline shows where yours will land. Let go to drop (the two
/// swap). Cards dragged in from the card bank land the same way. The gesture
/// itself lives in `CardDrag`.
struct PocketGrid: View {
    let grid: PageGrid
    let drag: CardDrag
    /// The pocket whose options are showing.
    @Binding var actionSlot: Int?
    let onTap: (Int, Slot) -> Void
    let onMove: (_ from: Int, _ to: Int) -> Void
    /// The options for a tapped card.
    let actions: (Int, Slot) -> [ConfirmAction]

    /// Pocket frames in this view's own coordinate space, for drawing.
    @State private var frames: [Int: CGRect] = [:]
    @State private var gridGlobal: CGRect = .zero
    @State private var shown = ShownColumns()

    private let reflow = Animation.spring(response: 0.3, dampingFraction: 0.84)
    private let space = "pocketGrid"

    private var liftedPocket: Int? {
        if case .pocket(let index) = drag.origin { return index }
        return nil
    }

    private var targetPocket: Int? {
        if case .pocket(let index) = drag.target { return index }
        return nil
    }

    var body: some View {
        let keys = pocketKeys(for: grid.slots)
        let columns = shown.update(to: grid.layout.columns)
        Grid(horizontalSpacing: BindleSpacing.xs, verticalSpacing: BindleSpacing.xs) {
            ForEach(0..<grid.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        // Layout only: the cards are drawn in the overlay so they can move.
                        Color.clear
                            .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: {
                                if shown.count == columns { frames[index] = $0 }
                            }
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                if shown.count == columns { drag.pocketFrames[index] = $0 }
                            }
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if let targetPocket, let frame = frames[targetPocket] {
                    // Where the lifted card will land.
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(BindleColor.ink.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(BindleColor.ink, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        )
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .animation(reflow, value: frame)
                        .allowsHitTesting(false)
                }
                ForEach(grid.slots.indices.map { PocketItem(index: $0, key: keys[$0]) }) { item in
                    tile(item.index, slot: grid.slots[item.index])
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .coordinateSpace(.named(space))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gridGlobal = $0 }
        .onAppear { report() }
        .onChange(of: grid) { report() }
    }

    private func report() {
        drag.pocketCount = grid.slots.count
        drag.filledPockets = Set(grid.slots.indices.filter { !grid.slots[$0].isEmpty })
    }

    // MARK: Tile

    /// Where pocket `index` is drawn: while dragging between pockets, the card
    /// under the lifted one shows in the lifted card's pocket (the swap to come).
    private func shownPosition(of index: Int) -> Int {
        guard let liftedPocket, let targetPocket, liftedPocket != targetPocket else { return index }
        return index == targetPocket ? liftedPocket : index
    }

    private func tile(_ index: Int, slot: Slot) -> some View {
        let isLifted = index == liftedPocket
        let frame = frames[shownPosition(of: index)] ?? .zero
        // A card about to be pushed out to the bank by a bank card fades back.
        let isDisplaced = !slot.isEmpty && index == targetPocket && drag.liftedBankCard != nil
        let center = isLifted
            ? CGPoint(x: drag.liftedCenter.x - gridGlobal.minX, y: drag.liftedCenter.y - gridGlobal.minY)
            : CGPoint(x: frame.midX, y: frame.midY)
        return SlotView(slot: slot, position: index)
            .frame(width: frame.width, height: frame.height)
            .opacity(isDisplaced ? 0.35 : 1)
            // Gestures before `.position` (after it, the last tile would catch every touch).
            .onTapGesture { onTap(index, slot) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap(index, slot) }
            .accessibilityActions {
                if !slot.isEmpty {
                    if index > 0 {
                        Button("Move earlier") { onMove(index, index - 1) }
                    }
                    if index < grid.slots.count - 1 {
                        Button("Move later") { onMove(index, index + 1) }
                    }
                }
            }
            .confirmSheet(isPresented: Binding(get: { actionSlot == index }, set: { if !$0 { actionSlot = nil } })) {
                ConfirmPrompt(
                    title: slot.card?.name ?? "Pocket \(index + 1)",
                    message: slot.card?.subtitle,
                    actions: actions(index, slot),
                    style: .list
                )
            }
            .scaleEffect(isLifted ? 1.06 : 1)
            .shadow(color: .black.opacity(isLifted ? 0.25 : 0), radius: isLifted ? 14 : 0, y: isLifted ? 8 : 0)
            .position(center)
            .animation(isLifted ? nil : reflow, value: frame)
            .zIndex(isLifted ? 2 : 1)
            .opacity(frames.isEmpty ? 0 : 1)
    }
}

/// How many columns the grid shows now. When a page gets a smaller size, a pocket
/// that's going away can report its old place after the new pocket with its
/// number has; comparing with this drops that late report.
@MainActor
private final class ShownColumns {
    private(set) var count = 0

    /// Called while drawing, so the count is right before any pocket reports.
    func update(to columns: Int) -> Int {
        count = columns
        return columns
    }
}

/// Stable identities that follow the cards, so a committed swap doesn't
/// re-animate pockets that the preview already put in place.
func pocketKeys(for slots: [Slot]) -> [String] {
    var seen: [String: Int] = [:]
    return slots.enumerated().map { index, slot in
        guard let card = slot.card else { return "empty-\(index)" }
        let count = seen[card.id, default: 0]
        seen[card.id] = count + 1
        return "\(card.id)#\(count)"
    }
}

private struct PocketItem: Identifiable {
    let index: Int
    let key: String
    var id: String { key }
}
