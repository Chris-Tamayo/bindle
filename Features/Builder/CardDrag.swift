import Observation
import SwiftUI
import UIKit

/// Drag and drop on the binder page: between pockets, from the card bank or
/// "Complete this page" into a pocket, and from a pocket back into the bank. Press and hold a card to
/// pick it up (a UIKit long press on the page's scroll view, so a quick swipe
/// still scrolls or turns the page); let go to drop. Modeled on Highlights'
/// Arrange view. All frames are in global coordinates.
@Observable
@MainActor
final class CardDrag {
    enum Origin: Equatable {
        case pocket(Int)
        case bank(String)
        case suggestion(String)
    }

    enum Target: Equatable {
        case pocket(Int)
        case bank
    }

    private(set) var origin: Origin?
    private(set) var target: Target?
    /// Finger position.
    private(set) var finger: CGPoint = .zero
    /// Finger offset from the lifted card's center, so the card doesn't jump to the finger.
    private(set) var grab: CGSize = .zero
    /// The bank card or suggestion being dragged, drawn floating over the page
    /// with its name, so holding a bank card also says which card it is.
    private(set) var liftedBankCard: CardRef?
    private(set) var liftedSize: CGSize = .zero
    private(set) var pickups = 0
    private(set) var retargets = 0

    var isDragging: Bool { origin != nil }

    /// Where the lifted card's center is now.
    var liftedCenter: CGPoint { CGPoint(x: finger.x - grab.width, y: finger.y - grab.height) }

    // Reported by the views; read only by the gesture, so updating them redraws nothing.
    @ObservationIgnored var pocketFrames: [Int: CGRect] = [:]
    @ObservationIgnored var filledPockets: Set<Int> = []
    @ObservationIgnored var pocketCount = 0
    @ObservationIgnored var bankFrame: CGRect?
    @ObservationIgnored var bankItemFrames: [String: CGRect] = [:]
    @ObservationIgnored var bankCards: [String: CardRef] = [:]
    /// "Complete this page": its visible area (the row scrolls sideways) and each card.
    @ObservationIgnored var suggestionArea: CGRect?
    @ObservationIgnored var suggestionFrames: [String: CGRect] = [:]
    @ObservationIgnored var suggestionCards: [String: CardRef] = [:]
    @ObservationIgnored var canMove = true

    @ObservationIgnored var onMove: (_ from: Int, _ to: Int) -> Void = { _, _ in }
    @ObservationIgnored var onPlace: (_ bankCard: String, _ pocket: Int) -> Void = { _, _ in }
    @ObservationIgnored var onStash: (_ pocket: Int) -> Void = { _ in }
    @ObservationIgnored var onPlaceSuggestion: (_ card: CardRef, _ pocket: Int) -> Void = { _, _ in }

    @ObservationIgnored let scroller = PocketScrollerRef()
    @ObservationIgnored private var autoScroll: Task<Void, Never>?

    private let reflow = Animation.spring(response: 0.3, dampingFraction: 0.84)

    init() {
        scroller.canBegin = { [weak self] point in
            MainActor.assumeIsolated { self?.liftable(at: point) != nil }
        }
        scroller.onLongPress = { [weak self] state, point in
            MainActor.assumeIsolated { self?.handle(state, at: point) }
        }
    }

    // MARK: Hit testing

    private var livePockets: [Int: CGRect] {
        pocketFrames.filter { $0.key < pocketCount }
    }

    private func liftable(at point: CGPoint) -> Origin? {
        guard canMove else { return nil }
        if let pocket = livePockets.first(where: { $0.value.contains(point) })?.key, filledPockets.contains(pocket) {
            return .pocket(pocket)
        }
        if let id = bankItemFrames.first(where: { $0.value.contains(point) && bankCards[$0.key] != nil })?.key {
            return .bank(id)
        }
        if let area = suggestionArea, area.contains(point),
           let id = suggestionFrames.first(where: { $0.value.contains(point) && suggestionCards[$0.key] != nil })?.key {
            return .suggestion(id)
        }
        return nil
    }

    private func frame(of origin: Origin) -> CGRect? {
        switch origin {
        case .pocket(let index): livePockets[index]
        case .bank(let id): bankItemFrames[id]
        case .suggestion(let id): suggestionFrames[id]
        }
    }

    /// Over the bank: the bank. Over the pockets: the pocket nearest the lifted
    /// card. Elsewhere, a pocket card goes back where it was.
    private func currentTarget() -> Target? {
        guard let origin else { return nil }
        if case .pocket = origin, let bankFrame, bankFrame.insetBy(dx: -8, dy: -8).contains(finger) {
            return .bank
        }
        let pockets = livePockets
        let union = pockets.values.reduce(CGRect.null) { $0.union($1) }
        let center = liftedCenter
        if !union.isNull, union.insetBy(dx: -24, dy: -24).contains(center),
           let nearest = pockets.min(by: { distance($0.value, center) < distance($1.value, center) })?.key {
            return .pocket(nearest)
        }
        if case .pocket(let index) = origin { return .pocket(index) }
        return nil
    }

    private func distance(_ frame: CGRect, _ point: CGPoint) -> CGFloat {
        hypot(frame.midX - point.x, frame.midY - point.y)
    }

    // MARK: Gesture

    private func handle(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began: pickUp(at: point)
        case .changed: follow(to: point)
        case .ended: drop()
        default:
            if origin != nil { withAnimation(reflow) { reset() } }
        }
    }

    private func pickUp(at point: CGPoint) {
        guard let lifted = liftable(at: point), let frame = frame(of: lifted) else { return }
        grab = CGSize(width: point.x - frame.midX, height: point.y - frame.midY)
        finger = point
        liftedSize = frame.size
        switch lifted {
        case .bank(let id): liftedBankCard = bankCards[id]
        case .suggestion(let id): liftedBankCard = suggestionCards[id]
        case .pocket: break
        }
        origin = lifted
        target = currentTarget()
        pickups += 1
    }

    private func follow(to point: CGPoint) {
        guard origin != nil else { return }
        finger = point
        let next = currentTarget()
        if next != target {
            withAnimation(reflow) { target = next }
            if next != nil { retargets += 1 }
        }
        updateAutoScroll()
    }

    private func drop() {
        guard let origin else { return }
        let target = self.target
        withAnimation(reflow) {
            switch (origin, target) {
            case (.pocket(let source), .pocket(let destination)) where source != destination:
                onMove(source, destination)
            case (.pocket(let source), .bank):
                onStash(source)
            case (.bank(let id), .pocket(let destination)):
                onPlace(id, destination)
            case (.suggestion(let id), .pocket(let destination)):
                if let card = suggestionCards[id] { onPlaceSuggestion(card, destination) }
            default:
                break
            }
            reset()
        }
    }

    /// Drops whatever is held without moving it (the page went away mid-drag).
    func cancel() {
        guard origin != nil else { return }
        reset()
    }

    private func reset() {
        autoScroll?.cancel()
        autoScroll = nil
        origin = nil
        target = nil
        liftedBankCard = nil
    }

    // MARK: Auto-scroll near the edges

    private func updateAutoScroll() {
        guard autoScroll == nil else { return }
        autoScroll = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.origin != nil, let view = self.scroller.view {
                let visible = view.convert(view.bounds, to: nil)
                let edge: CGFloat = 80
                var speed: CGFloat = 0
                if finger.y < visible.minY + edge {
                    speed = -(visible.minY + edge - finger.y) / 6
                } else if finger.y > visible.maxY - edge - view.adjustedContentInset.bottom {
                    speed = (finger.y - (visible.maxY - edge - view.adjustedContentInset.bottom)) / 6
                }
                if speed != 0 {
                    let maxY = max(-view.adjustedContentInset.top,
                                   view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom)
                    let y = min(max(view.contentOffset.y + speed, -view.adjustedContentInset.top), maxY)
                    view.setContentOffset(CGPoint(x: view.contentOffset.x, y: y), animated: false)
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
            self?.autoScroll = nil
        }
    }
}

/// The bank card being dragged, floating over the page. Place it as an overlay
/// on the page's scroll view.
struct LiftedBankCard: View {
    let drag: CardDrag
    @State private var origin: CGPoint = .zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let card = drag.liftedBankCard {
                CardThumbnail(card: card, cornerRadius: 6)
                    .frame(width: drag.liftedSize.width, height: drag.liftedSize.height)
                    .scaleEffect(1.12)
                    .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
                    .position(x: drag.liftedCenter.x - origin.x, y: drag.liftedCenter.y - origin.y)
                // The name above the finger: bank cards are too small to read.
                Text(card.name)
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.background)
                    .lineLimit(1)
                    .padding(.horizontal, BindleSpacing.xs)
                    .padding(.vertical, 4)
                    .background(Rectangle().fill(BindleColor.ink))
                    .fixedSize()
                    .position(x: drag.liftedCenter.x - origin.x,
                              y: drag.liftedCenter.y - origin.y - drag.liftedSize.height * 0.56 - 18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
    }
}

/// Holds the enclosing UIScrollView and owns the long-press recognizer that
/// picks cards up.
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

/// Finds the scroll view around it and attaches the drag's long press there.
struct PocketScrollerFinder: UIViewRepresentable {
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
