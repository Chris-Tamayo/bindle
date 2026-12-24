import SwiftUI

/// Low-res card thumbnail with placeholder and failure states (PRD Q30).
/// Never distorted: fixed 245:337 aspect ratio, consistent crop.
struct CardThumbnail: View {
    let card: CardRef?
    /// Leave nil: corners scale with the card's width, as a real card's do.
    var cornerRadius: CGFloat?

    static let aspectRatio: CGFloat = 245.0 / 337.0

    var body: some View {
        // The art is an overlay, so a photo that isn't exactly card-shaped is
        // cropped instead of making its pocket, and the page, taller.
        BindleColor.surface
            .overlay { art }
            .aspectRatio(Self.aspectRatio, contentMode: .fit)
            .clipShape(CardShape(cornerRadius: cornerRadius))
    }

    @ViewBuilder private var art: some View {
        if let url = card?.thumbnailURL {
            CachedImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.15))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    NoPhotoCardFace(card: card, reason: .failedToLoad)
                default:
                    BindleColor.hairline.modifier(SkeletonShimmer())
                }
            }
        } else if let card {
            NoPhotoCardFace(card: card, reason: .noPhoto)
        }
    }
}

/// Card face for a card without a photo: its name, set and number on a plain
/// card, never a broken icon. Japanese cards TCGplayer has no photo for show
/// this until the nightly refresh finds one. Scales from a 40pt wishlist
/// thumbnail to the card detail hero by dropping lines that don't fit.
struct NoPhotoCardFace: View {
    enum Reason {
        /// The catalog has no photo for this card.
        case noPhoto
        /// The photo exists but didn't load (offline, server error).
        case failedToLoad

        var label: String {
            switch self {
            case .noPhoto: "No photo yet"
            case .failedToLoad: "Photo didn't load"
            }
        }
    }

    let card: CardRef?
    var reason: Reason = .noPhoto

    var body: some View {
        ZStack {
            BindleColor.well
            RoundedRectangle(cornerRadius: BindleRadius.slot, style: .continuous)
                .strokeBorder(BindleColor.hairline, lineWidth: BindleMetrics.hairlineWidth)
                .padding(3)
            ViewThatFits(in: .vertical) {
                face(showsSet: true, showsIcon: true)
                face(showsSet: true, showsIcon: false)
                face(showsSet: false, showsIcon: false)
                Image(systemName: "photo")
                    .font(.inter(.caption2))
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .padding(BindleSpacing.xxs + 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(card: card, reason: reason))
        .accessibilityIdentifier("card.noPhoto")
    }

    private func face(showsSet: Bool, showsIcon: Bool) -> some View {
        VStack(spacing: BindleSpacing.xxs) {
            if showsIcon {
                Image(systemName: "photo")
                    .font(.inter(.title3))
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            Text(card?.name ?? "")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(3)
            if showsSet, let card {
                Text(card.setAndNumber)
                    .font(.inter(.caption2))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .lineLimit(2)
            }
            Text(reason.label)
                .font(.inter(.caption2, .medium))
                .foregroundStyle(BindleColor.secondaryInk)
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.7)
    }

    /// "Bellsprout, Pokemon Jungle, no photo yet"
    static func accessibilityText(card: CardRef?, reason: Reason) -> String {
        guard let card else { return reason.label }
        return "\(card.name), \(card.setAndNumber), \(reason.label.lowercased())"
    }
}

extension View {
    /// The art of a card you don't own (DESIGN.md, "Missing card on a page"):
    /// greyed and faded over a fixed gray. Without the gray the fade took on
    /// the page behind it, pale in Discover and dark on a black binder page.
    func missingCardFade(_ isMissing: Bool, cornerRadius: CGFloat? = nil) -> some View {
        grayscale(isMissing ? 0.6 : 0)
            .opacity(isMissing ? 0.6 : 1)
            .background { if isMissing { CardShape(cornerRadius: cornerRadius).fill(BindleColor.missingCard) } }
    }
}

/// A card's outline: corners about 4.5% of its width (a printed card's 3mm on
/// 63mm), so a 44pt row thumbnail and a 190pt hero look like the same object.
/// Use this for anything card-shaped instead of a fixed corner radius.
struct CardShape: InsettableShape {
    var cornerRadius: CGFloat?
    var insetAmount: CGFloat = 0

    init(cornerRadius: CGFloat? = nil) {
        self.cornerRadius = cornerRadius
    }

    func path(in rect: CGRect) -> Path {
        // Corner radius follows the full card width, so an inset stroke keeps
        // the same curve as the card it outlines.
        let radius = max(0, (cornerRadius ?? rect.width * 0.045) - insetAmount)
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
            .path(in: rect.insetBy(dx: insetAmount, dy: insetAmount))
    }

    func inset(by amount: CGFloat) -> CardShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}
