import SwiftUI

/// A card's art at full resolution, over its thumbnail while it loads.
struct CardDetailImage: View {
    let card: CardRef

    var body: some View {
        ZStack {
            CardThumbnail(card: card)
            if let url = card.detailImageURL {
                CachedImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFit()
                            .clipShape(CardShape())
                    }
                }
            }
        }
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
    }
}

/// The card filling most of the screen, over the dimmed page. A tap anywhere
/// goes back (Chris, 2026-12-23).
private struct EnlargedCardView: View {
    let card: CardRef
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        ZStack {
            BindleColor.scrim.ignoresSafeArea()
            CardDetailImage(card: card)
                .padding(BindleSpacing.sm)
                .scaleEffect(isShown || reduceMotion ? 1 : 0.6)
        }
        .opacity(isShown ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: hide)
        .onAppear { withAnimation(.easeOut(duration: 0.2)) { isShown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.name) card, large")
        .accessibilityHint("Closes the large card")
        .accessibilityAddTraits([.isImage, .isButton, .isModal])
        .accessibilityAction(.default, hide)
        .accessibilityAction(.escape, hide)
        .accessibilityIdentifier("cardDetail.enlarged")
    }

    private func hide() {
        withAnimation(.easeIn(duration: 0.15)) { isShown = false } completion: { close() }
    }
}

/// Changes a presentation at once, without the system's slide.
@MainActor
func withoutPresentationSlide(_ change: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
}

extension View {
    /// Shows `card` large over the whole screen, bars included. Set
    /// `isPresented` in `withoutPresentationSlide`, so the card fades and
    /// grows instead of sliding up.
    func enlargedCard(_ card: CardRef, isPresented: Binding<Bool>) -> some View {
        fullScreenCover(isPresented: isPresented) {
            EnlargedCardView(card: card) {
                withoutPresentationSlide { isPresented.wrappedValue = false }
            }
            .presentationBackground(.clear)
        }
    }
}
