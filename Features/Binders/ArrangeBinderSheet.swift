import SwiftUI

/// "Arrange" for a binder (PRD v1.4 K2): pick an order, see every page as it
/// would look, then apply. Applying only moves cards between pockets; the
/// binder screen offers Undo afterwards.
struct ArrangeBinderSheet: View {
    let binder: Binder
    /// Called with the order and the pages' grids before the change, for Undo.
    let onArrange: (BinderArrangement.Order, [UUID: PageGrid]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @AppStorage("binder.arrangeOrder") private var lastOrder: String = ""
    @State private var order: BinderArrangement.Order = .set
    @State private var didSetDefault = false

    var body: some View {
        let pages = binder.orderedPages
        let before = pages.map(\.grid)
        let after = BinderArrangement.arrange(before, by: order) { prices.price(for: $0)?.marketPrice }
        let moved = after.map { BinderArrangement.movedCount(from: before, to: $0) } ?? 0
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    OptionBoxes(options: BinderArrangement.Order.allCases, selection: $order, title: \.title,
                                identifier: "arrange.order")
                    Text(order.explanation)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    summary(after: after, moved: moved, cards: BinderArrangement.filledSlots(of: before).count)
                    if let after {
                        preview(after)
                    }
                }
                .padding(BindleSpacing.md)
            }
            .background(BindleColor.background)
            .navigationTitle("Arrange binder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("arrange.cancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(moved == 0 ? "Already in this order" : "Arrange \(moved) \(moved == 1 ? "card" : "cards")") {
                    guard let after else { return }
                    apply(after, pages: pages)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(after == nil || moved == 0)
                .padding(BindleSpacing.md)
                .background(BindleColor.background)
                .accessibilityIdentifier("arrange.apply")
            }
        }
        .onAppear {
            guard !didSetDefault else { return }
            didSetDefault = true
            order = BinderArrangement.defaultOrder(
                isMasterSet: binder.completeSetID != nil, lastUsed: BinderArrangement.Order(rawValue: lastOrder)
            )
        }
    }

    @ViewBuilder
    private func summary(after: [PageGrid]?, moved: Int, cards: Int) -> some View {
        Group {
            if after == nil {
                // Can't happen while pages keep their pockets, but never squeeze or drop cards.
                Text("These \(cards) cards need more pages than this binder has. Add a page, then arrange again.")
            } else if moved == 0 {
                Text("The cards are already in this order.")
            } else {
                Text("Moves \(moved) of \(cards) cards. Nothing is added or removed, and owned and wanted stay as they are.")
            }
        }
        .font(BindleFont.body)
        .foregroundStyle(BindleColor.ink)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("arrange.summary")
    }

    private func preview(_ grids: [PageGrid]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())],
                  alignment: .leading, spacing: BindleSpacing.sm) {
            ForEach(Array(grids.enumerated()), id: \.offset) { index, grid in
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    PagePreview(grid: grid)
                    Text("Page \(index + 1)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Page \(index + 1): \(grid.cards.map(\.name).joined(separator: ", "))")
                .accessibilityIdentifier("arrange.preview.\(index + 1)")
            }
        }
    }

    private func apply(_ grids: [PageGrid], pages: [Page]) {
        let snapshot = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0.grid) })
        for (page, grid) in zip(pages, grids) where page.grid != grid {
            page.grid = grid
        }
        BinderStore(context: context).persist()
        lastOrder = order.rawValue
        onArrange(order, snapshot)
        dismiss()
    }
}
