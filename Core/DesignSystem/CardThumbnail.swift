import SwiftUI

/// Low-res card thumbnail with placeholder and failure states (PRD Q30).
/// Never distorted: fixed 245:337 aspect ratio, consistent crop.
struct CardThumbnail: View {
    let card: CardRef?
    var cornerRadius: CGFloat = BindleRadius.card

    static let aspectRatio: CGFloat = 245.0 / 337.0

    var body: some View {
        ZStack {
            BindleColor.surface
            if let url = card?.thumbnailURL {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.15))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    case .failure:
                        fallback
                    default:
                        ProgressView().controlSize(.small)
                    }
                }
            } else if card != nil {
                fallback
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Shown when an image is missing or fails to load: the card name, never a broken icon.
    private var fallback: some View {
        VStack(spacing: BindleSpacing.xxs) {
            Text(card?.name ?? "")
                .font(BindleFont.meta.weight(.semibold))
                .foregroundStyle(BindleColor.ink)
            Text(card?.subtitle ?? "")
                .font(.caption2)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .padding(BindleSpacing.xxs)
    }
}
