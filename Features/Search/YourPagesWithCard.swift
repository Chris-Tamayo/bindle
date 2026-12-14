import SwiftData
import SwiftUI

/// Card detail › "In your binders": every pocket of yours with this card,
/// owned or wanted. Tap one to open its page.
struct YourPagesWithCardSection: View {
    let card: CardRef
    @Query(sort: \Page.updatedAt, order: .reverse) private var pages: [Page]
    @Query private var copies: [OwnedCopies]
    @State private var editingCopies = false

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
        if !pockets.isEmpty {
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text("In your binders")
                    .font(.inter(.headline))
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                let owned = pockets.filter { $0.state == .owned && $0.page.grid.slots[$0.index].card?.printingKey == card.printingKey }
                if !owned.isEmpty { copiesRow(ownedPockets: owned.count) }
                ForEach(pockets) { pocket in
                    NavigationLink { PageBuilderView(page: pocket.page) } label: { row(pocket) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cardDetail.yourPage.\(pocket.page.title)")
                }
            }
            .sheet(isPresented: $editingCopies) { OwnedCopiesSheet(card: card) }
        }
    }

    /// "You own 2 · Near Mint", with a button to change it (PRD v1.4 K3).
    private func copiesRow(ownedPockets: Int) -> some View {
        let record = CopiesRecord.byPrinting(copies)[card.printingKey]
        let count = CopiesRecord.copies(recorded: record?.quantity, pockets: ownedPockets)
        let summary = (["You own \(count)"] + [record?.condition?.title].compactMap { $0 }).joined(separator: " · ")
        return Button { editingCopies = true } label: {
            HStack(spacing: BindleSpacing.sm) {
                Text(summary)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("cardDetail.copies.summary")
                Spacer()
                Text("Copies and condition")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .underline()
            }
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Change how many copies you have and their condition")
        .accessibilityIdentifier("cardDetail.copies")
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
