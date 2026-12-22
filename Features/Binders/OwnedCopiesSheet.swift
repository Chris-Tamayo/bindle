import SwiftData
import SwiftUI

/// Copies and condition for a card you own (PRD v1.4 K3), opened from an
/// owned pocket or card detail's "In your binders". It edits the Owned
/// library entry for the printing; pages never show it.
struct OwnedCopiesSheet: View {
    let card: CardRef

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var pages: [Page]

    @State private var quantity = 1
    @State private var condition: CardCondition?
    @State private var loaded = false

    /// Pockets where this printing is owned: the fewest copies you can have.
    private var pockets: Int {
        pages.reduce(0) { total, page in
            total + page.grid.slots.filter { $0.state == .owned && $0.card?.printingKey == card.printingKey }.count
        }
    }

    var body: some View {
        let pockets = pockets
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    HStack(spacing: BindleSpacing.sm) {
                        CardThumbnail(card: card).frame(width: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.name)
                                .font(BindleFont.body(.semibold))
                                .foregroundStyle(BindleColor.ink)
                            Text(card.subtitle)
                                .font(BindleFont.meta)
                                .foregroundStyle(BindleColor.secondaryInk)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    quantityRow(minimum: max(pockets, 1))
                    Text(pockets > 1 ? "In \(pockets) pockets, so at least \(pockets)." : "Count copies you keep outside a binder too.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    EyebrowLabel("Condition")
                    conditionChoices
                    Text("Copies and condition stay in your Owned library. Your pages don't show them.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle("Copies and condition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Save", weight: .semibold) {
                        OwnedCopiesStore(context: context).save(
                            CopiesRecord(quantity: quantity, condition: condition), for: card, pockets: pockets
                        )
                        dismiss()
                    }
                    .accessibilityIdentifier("copies.save")
                }
                .plainToolbarItem()
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                let record = OwnedCopiesStore(context: context).record(for: card)
                quantity = CopiesRecord.copies(recorded: record?.quantity, pockets: pockets)
                condition = record?.condition
            }
        }
    }

    /// Plain minus and plus; the system stepper sits in a grey capsule.
    private func quantityRow(minimum: Int) -> some View {
        HStack(spacing: BindleSpacing.xs) {
            Text(quantity == 1 ? "1 copy" : "\(quantity) copies")
                .font(BindleFont.body(.semibold).monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("copies.quantity")
            Spacer(minLength: 0)
            stepButton("One fewer copy", systemImage: "minus", to: quantity - 1, isOn: quantity > minimum)
                .accessibilityIdentifier("copies.fewer")
            stepButton("One more copy", systemImage: "plus", to: quantity + 1, isOn: quantity < 99)
                .accessibilityIdentifier("copies.more")
        }
    }

    private func stepButton(_ title: String, systemImage: String, to value: Int, isOn: Bool) -> some View {
        HeaderIconButton(title, systemImage: systemImage) { quantity = value }
            .disabled(!isOn)
            .opacity(isOn ? 1 : 0.4)
            .accessibilityValue(quantity == 1 ? "1 copy" : "\(quantity) copies")
    }

    /// "Not set" and the five grades, one per line so full names fit.
    private var conditionChoices: some View {
        VStack(spacing: BindleSpacing.xs) {
            choice(nil, title: "Not set")
            ForEach(CardCondition.allCases) { grade in
                choice(grade, title: "\(grade.title) (\(grade.short))")
            }
        }
    }

    private func choice(_ value: CardCondition?, title: String) -> some View {
        let isSelected = value == condition
        return Button { condition = value } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: isSelected ? .selected : .secondary, compact: true))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("copies.condition.\(value?.short ?? "none")")
    }
}
