import SwiftData
import SwiftUI

/// The condition of a card you own (PRD v1.4 K3), and the way to stop owning
/// it. Opened from an owned pocket or card detail's "In your binders". Pages
/// never show the condition.
struct OwnedCardSheet: View {
    let card: CardRef

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var condition: CardCondition?
    @State private var loaded = false

    var body: some View {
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
                    EyebrowLabel("Condition")
                    conditionChoices
                    Text("The condition stays in your Owned library. Your pages don't show it.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("I don't own this card") {
                        _ = OwnedMoves(context: context).disown(card)
                        dismiss()
                    }
                    .buttonStyle(PillButtonStyle(kind: .plain, compact: true))
                    .accessibilityHint("Takes it out of Owned and marks it wanted on every page")
                    .accessibilityIdentifier("owned.remove")
                    Text("It leaves Owned, and every page with it shows it as wanted.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle("Condition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Save", weight: .semibold) {
                        OwnedLibrary(context: context).setCondition(condition, for: card)
                        BinderStore(context: context).persist()
                        dismiss()
                    }
                    .accessibilityIdentifier("owned.save")
                }
                .plainToolbarItem()
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                condition = OwnedLibrary(context: context).entry(for: card)?.condition
            }
        }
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
        .accessibilityIdentifier("owned.condition.\(value?.short ?? "none")")
    }
}
