import SwiftUI
import UIKit

/// The binder page's pockets, with direct drag and drop. Press and hold a card
/// to pick it up; as you drag, the card in the pocket under it slides over to
/// the pocket you lifted from and a dashed outline shows where yours will land.
/// Let go to drop (the two swap). A quick swipe still scrolls or turns the page;
/// a tap still opens the card's options. Modeled on Highlights' Arrange view.
struct PocketGrid<Actions: View>: View {
    let grid: PageGrid
    let canMove: Bool
    @Binding var isDragging: Bool
    /// The pocket whose options are showing.
    @Binding var actionSlot: Int?
    let onTap: (Int, Slot) -> Void
    let onMove: (_ from: Int, _ to: Int) -> Void
    /// The options for a tapped card, attached per pocket so the sheet points at it.
    @ViewBuilder let actions: (Int, Slot) -> Actions

    /// Pocket frames in the overlay's coordinate space, from the layout grid.
    @State private var frames: [Int: CGRect] = [:]
    @State private var gridGlobal: CGRect = .zero
    @State private var source: Int?
    @State private var target: Int?
    /// Finger position in global coordinates.
    @State private var finger: CGPoint = .zero
    /// Finger offset from the lifted card's center, so the card doesn't jump to the finger.
    @State private var grab: CGSize = .zero
    @State private var pickups = 0
    @State private var retargets = 0
    @State private var scroller = PocketScrollerRef()

    private let reflow = Animation.spring(response: 0.3, dampingFraction: 0.84)
    private let space = "pocketGrid"

    var body: some View {
        let keys = pocketKeys(for: grid.slots)
        Grid(horizontalSpacing: BindleSpacing.xs, verticalSpacing: BindleSpacing.xs) {
            ForEach(0..<grid.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<grid.layout.columns, id: \.self) { column in
                        let index = row * grid.layout.columns + column
                        // Layout only: the cards are drawn in the overlay so they can move.
                        Color.clear
                            .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: {
                                frames[index] = $0
                            }
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if let target, let frame = frames[target] {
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
        .background(PocketScrollerFinder(ref: scroller))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gridGlobal = $0 }
        .onAppear { configureScroller() }
        // The recognizer's closures hold a copy of this view: refresh them when its inputs change.
        .onChange(of: canMove) { configureScroller() }
        .onChange(of: grid) { configureScroller() }
        .onDisappear {
            if source != nil { cancel() }
            scroller.detach()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: pickups)
        .sensoryFeedback(.selection, trigger: retargets)
    }

    // MARK: Tile

    /// Where pocket `index` is drawn: while dragging, the card under the lifted
    /// one shows in the lifted card's pocket (the swap that will happen).
    private func shownPosition(of index: Int) -> Int {
        guard let source, let target, source != target else { return index }
        if index == target { return source }
        return index
    }

    private func tile(_ index: Int, slot: Slot) -> some View {
        let isLifted = index == source
        let frame = frames[shownPosition(of: index)] ?? .zero
        let center = isLifted
            ? CGPoint(x: finger.x - gridGlobal.minX - grab.width, y: finger.y - gridGlobal.minY - grab.height)
            : CGPoint(x: frame.midX, y: frame.midY)
        return SlotView(slot: slot, position: index)
            .frame(width: frame.width, height: frame.height)
            // Gestures before `.position` (after it, the last tile would catch every touch).
            .onTapGesture { onTap(index, slot) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap(index, slot) }
            .accessibilityActions {
                if canMove, !slot.isEmpty {
                    if index > 0 {
                        Button("Move earlier") { onMove(index, index - 1) }
                    }
                    if index < grid.slots.count - 1 {
                        Button("Move later") { onMove(index, index + 1) }
                    }
                }
            }
            .confirmationDialog(
                slot.card.map { "\($0.name) · \($0.subtitle)" } ?? "",
                isPresented: Binding(get: { actionSlot == index }, set: { if !$0 { actionSlot = nil } }),
                titleVisibility: .visible
            ) {
                actions(index, slot)
            }
            .scaleEffect(isLifted ? 1.06 : 1)
            .shadow(color: .black.opacity(isLifted ? 0.25 : 0), radius: isLifted ? 14 : 0, y: isLifted ? 8 : 0)
            .position(center)
            .animation(isLifted ? nil : reflow, value: frame)
            .zIndex(isLifted ? 2 : 1)
            .opacity(frames.isEmpty ? 0 : 1)
    }

    // MARK: Drag

    /// Frames of the pockets on this layout (switching to fewer pockets leaves stale ones behind).
    private var pocketFrames: [Int: CGRect] {
        frames.filter { grid.slots.indices.contains($0.key) }
    }

    private func configureScroller() {
        scroller.canBegin = { point in canMove && pocket(at: point).map { !grid.slots[$0].isEmpty } == true }
        scroller.onLongPress = { state, point in handleLongPress(state, at: point) }
    }

    /// The pocket under a point in global coordinates.
    private func pocket(at global: CGPoint) -> Int? {
        let local = CGPoint(x: global.x - gridGlobal.minX, y: global.y - gridGlobal.minY)
        return pocketFrames.first { $0.value.contains(local) }?.key
    }

    /// The pocket whose center is nearest the lifted card's center.
    private func nearestPocket() -> Int? {
        let point = CGPoint(x: finger.x - gridGlobal.minX - grab.width, y: finger.y - gridGlobal.minY - grab.height)
        func distance(_ frame: CGRect) -> CGFloat { hypot(frame.midX - point.x, frame.midY - point.y) }
        return pocketFrames.min { distance($0.value) < distance($1.value) }?.key
    }

    private func handleLongPress(_ state: UIGestureRecognizer.State, at global: CGPoint) {
        switch state {
        case .began:
            guard canMove, let index = pocket(at: global), !grid.slots[index].isEmpty, let frame = frames[index] else { return }
            let local = CGPoint(x: global.x - gridGlobal.minX, y: global.y - gridGlobal.minY)
            grab = CGSize(width: local.x - frame.midX, height: local.y - frame.midY)
            finger = global
            source = index
            target = index
            isDragging = true
            pickups += 1
        case .changed:
            guard source != nil else { return }
            finger = global
            if let next = nearestPocket(), next != target {
                withAnimation(reflow) { target = next }
                retargets += 1
            }
        case .ended:
            guard let source else { return }
            let destination = target ?? source
            // The preview already shows the swap, so committing it moves nothing
            // but the lifted card, which settles into its pocket.
            withAnimation(reflow) {
                if destination != source { onMove(source, destination) }
                self.source = nil
                self.target = nil
            }
            isDragging = false
        default:
            if source != nil { cancel() }
        }
    }

    private func cancel() {
        withAnimation(reflow) {
            source = nil
            target = nil
        }
        isDragging = false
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

/// Holds the enclosing UIScrollView and owns the long-press recognizer that
/// picks cards up. A UIKit recognizer keeps quick swipes as scrolls; only a
/// held press lifts a card, like the Home Screen.
final class PocketScrollerRef: NSObject, UIGestureRecognizerDelegate {
    weak var view: UIScrollView?
    var canBegin: ((CGPoint) -> Bool)?
    var onLongPress: ((UIGestureRecognizer.State, CGPoint) -> Void)?
    private var recognizer: UILongPressGestureRecognizer?

    func attach(to scrollView: UIScrollView) {
        view = scrollView
        guard recognizer == nil else { return }
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
        press.minimumPressDuration = 0.25
        press.delegate = self
        scrollView.addGestureRecognizer(press)
        recognizer = press
    }

    func detach() {
        if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
        recognizer = nil
        view = nil
    }

    @objc private func handle(_ press: UILongPressGestureRecognizer) {
        onLongPress?(press.state, press.location(in: nil))
    }

    /// Only a press that starts on a card; everywhere else behaves normally.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        canBegin?(gestureRecognizer.location(in: nil)) ?? false
    }
}

private struct PocketScrollerFinder: UIViewRepresentable {
    let ref: PocketScrollerRef

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard ref.view == nil else { return }
        DispatchQueue.main.async {
            var current = uiView.superview
            while let view = current, !(view is UIScrollView) { current = view.superview }
            if let scrollView = current as? UIScrollView { ref.attach(to: scrollView) }
        }
    }
}
