import SwiftUI

/// Card detail (PRD: Search entry points). The only screen that loads the
/// high-res image (PRD Q30). Prices arrive in Phase 6, pages in Phase 4.
struct CardDetailView: View {
    let card: CardRef
    /// Set when opened from the card picker.
    var onAdd: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: BindleSpacing.md) {
                image
                    .frame(maxWidth: 320)
                    .padding(.top, BindleSpacing.sm)

                VStack(spacing: BindleSpacing.xxs) {
                    Text(card.name)
                        .font(BindleFont.largeTitle)
                        .foregroundStyle(BindleColor.ink)
                        .multilineTextAlignment(.center)
                    Text(card.subtitle)
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.secondaryInk)
                }

                details

                if let onAdd {
                    Button("Add to page", action: onAdd)
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("cardDetail.add")
                }

                section(title: "Pages with this card", message: "Public binder pages with this card will show here.")
                section(title: "Price", message: "No price data yet.")
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var image: some View {
        ZStack {
            CardThumbnail(card: card)
            if let url = card.detailImageURL {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: BindleRadius.card, style: .continuous))
                    }
                }
            }
        }
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
        .accessibilityLabel("\(card.name) card image")
    }

    private var details: some View {
        VStack(spacing: 0) {
            row("Set", card.setName)
            row("Number", card.number)
            row("Language", card.language == .en ? "English" : "Japanese")
            if let rarity = card.rarity { row("Rarity", rarity) }
        }
        .background(RoundedRectangle(cornerRadius: BindleRadius.slot).fill(BindleColor.surface))
        .overlay(RoundedRectangle(cornerRadius: BindleRadius.slot).strokeBorder(BindleColor.hairline))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(BindleColor.secondaryInk)
            Spacer()
            Text(value)
                .foregroundStyle(BindleColor.ink)
                .multilineTextAlignment(.trailing)
        }
        .font(BindleFont.body)
        .padding(.horizontal, BindleSpacing.sm)
        .frame(minHeight: BindleMetrics.minTapTarget)
    }

    private func section(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(title)
                .font(BindleFont.title)
                .foregroundStyle(BindleColor.ink)
            Text(message)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
