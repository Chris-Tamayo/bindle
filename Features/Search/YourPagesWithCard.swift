import SwiftData
import SwiftUI

/// Card detail › "In your binders": whether you own the card, and every pocket
/// of yours with it, owned or wanted. Tap one to open its page.
struct YourPagesWithCardSection: View {
    let card: CardRef
    @Query(sort: \Page.updatedAt, order: .reverse) private var pages: [Page]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]
    @State private var editingCondition = false

    private struct Pocket: Identifiable {
        let page: Page
        let index: Int
        let state: SlotState
        var id: String { "\(page.id)-\(index)" }
    }

    private var pockets: [Pocket] {
        pages.flatMap { page in
            page.grid.slots.enumerated().compactMap { index, slot in
                slot.card?.id == card.id ? Pocket(page: page, index: index, state: slot.state) : nil
            }
        }
    }

    var body: some View {
        let pockets = pockets
        let entry = OwnedLibrary.entry(for: card, in: ownedCards)
        if entry != nil || !pockets.isEmpty {
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text("In your binders")
                    .font(.inter(.headline))
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                if let entry { ownedRow(entry) }
                ForEach(pockets) { pocket in
                    NavigationLink { PageBuilderView(page: pocket.page) } label: { row(pocket) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cardDetail.yourPage.\(pocket.page.title)")
                }
            }
            .sheet(isPresented: $editingCondition) { OwnedCardSheet(card: card) }
        }
    }

    /// "You own this · Near Mint", with a button to change it (PRD v1.4 K3).
    private func ownedRow(_ entry: OwnedCard) -> some View {
        Button { editingCondition = true } label: {
            HStack(spacing: BindleSpacing.sm) {
                Text((["You own this"] + [entry.condition?.title].compactMap { $0 }).joined(separator: " · "))
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("cardDetail.owned.summary")
                Spacer()
                Text("Condition")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .underline()
            }
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Change its condition, or stop owning it")
        .accessibilityIdentifier("cardDetail.owned")
    }

    private func row(_ pocket: Pocket) -> some View {
        HStack(spacing: BindleSpacing.sm) {
            PagePreview(grid: pocket.page.grid).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(pocket.page.binder?.title ?? "Drafts") · \(pocket.page.title)")
                    .font(BindleFont.body(.medium))
                    .foregroundStyle(BindleColor.ink)
                Text("Pocket \(pocket.index + 1) · \(pocket.state == .owned ? "Owned" : "Wanted")")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            Spacer()
            Image(systemName: "chevron.right").font(BindleIcon.chevron).accessibilityHidden(true)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .frame(minHeight: BindleMetrics.minTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
