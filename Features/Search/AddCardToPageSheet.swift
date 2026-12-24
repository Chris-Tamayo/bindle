import SwiftData
import SwiftUI

/// "Add to page" from search: pick an editable binder's page; the card goes
/// into its first empty pocket as wanted (or owned, from a scan). Master set
/// pages aren't listed, because each pocket there belongs to one card; a
/// master set still waiting for this card offers "Mark as collected" instead.
struct AddCardToPageSheet: View {
    let card: CardRef
    /// Wanted from search; owned from a scan of a card in hand.
    var state: SlotState = .wanted
    /// Marks this card's pocket in a master set as owned. Nil hides those rows.
    var onCollect: ((WantedSlot) -> Void)?
    var onAdded: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder) private var binders: [Binder]
    @Query private var pages: [Page]
    @State private var fullPage: String?
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            List {
                if onCollect != nil, !masterSetSlots.isEmpty { masterSetSection }
                if choices.isEmpty {
                    Text(binders.isEmpty
                         ? "Make a binder first, in the Collection tab."
                         : "Your binders are all master sets, where each pocket is for one card. "
                           + "Make another binder in the Collection tab to add this card.")
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                ForEach(choices) { binder in
                    Section(binder.title) {
                        ForEach(AddToPageRules.pages(in: binder)) { page in
                            Button { add(to: page) } label: {
                                HStack(spacing: BindleSpacing.sm) {
                                    PagePreview(grid: page.grid).frame(width: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(page.title).foregroundStyle(BindleColor.ink)
                                        Text(freeLabel(page.grid))
                                            .font(BindleFont.meta)
                                            .foregroundStyle(BindleColor.secondaryInk)
                                    }
                                }
                            }
                            .disabled(page.grid.slots.allSatisfy { !$0.isEmpty })
                            .accessibilityIdentifier("addToPage.\(page.title)")
                        }
                        Button("New page in \(binder.title)", systemImage: "plus") {
                            guard BinderAccess(pages: pages, isPro: pro.isPro).canAddPages() else {
                                showPaywall = true
                                return
                            }
                            let page = BinderStore(context: context).addPage(to: binder)
                            analytics.track(.pageCreated)
                            add(to: page)
                        }
                    }
                }
            }
            .navigationTitle("Add to page")
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.medium, .large])
        // A half-height sheet is see-through glass on iOS 26, so the blue
        // Add to page button behind it bled into the rows. Keep it solid.
        .presentationBackground(BindleColor.background)
    }

    private var choices: [Binder] { AddToPageRules.binders(binders) }
    private var masterSetSlots: [WantedSlot] { AddToPageRules.masterSetSlots(for: card, in: pages) }

    /// The master sets still missing this card, one row per pocket.
    private var masterSetSection: some View {
        Section("Your master sets") {
            ForEach(masterSetSlots) { slot in
                Button {
                    onCollect?(slot)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                        Label("Mark as collected", systemImage: "checkmark.circle")
                            .font(BindleFont.body(.medium))
                            .foregroundStyle(BindleColor.ink)
                        Text([slot.binderTitle, slot.card.variantLabel].compactMap { $0 }.joined(separator: " · "))
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .accessibilityIdentifier("addToPage.collect.\(slot.binderTitle)")
            }
        }
    }

    private func freeLabel(_ grid: PageGrid) -> String {
        let free = grid.slots.filter(\.isEmpty).count
        return free == 0 ? "Full" : "\(free) empty pocket\(free == 1 ? "" : "s")"
    }

    private func add(to page: Page) {
        var grid = page.grid
        guard let index = grid.slots.firstIndex(where: \.isEmpty) else { return }
        grid.setCard(card, at: index, state: state)
        page.grid = grid
        BinderStore(context: context).persist()
        onAdded(page.title)
        dismiss()
    }
}
