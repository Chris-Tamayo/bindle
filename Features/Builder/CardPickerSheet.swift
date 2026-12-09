import SwiftUI

/// Bottom-sheet card picker (PRD: Builder, Card picker). Fixture search in
/// Phase 1; real catalog in Phase 2.
struct CardPickerSheet: View {
    let catalog: any CardCatalog
    let onPick: (CardRef) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var language: CardLanguage? = .en

    private var results: [CardRef] { catalog.search(query, language: language) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                languageFilter
                if results.isEmpty {
                    noResults
                } else {
                    List(results) { card in
                        Button {
                            onPick(card)
                            dismiss()
                        } label: {
                            row(for: card)
                        }
                        .accessibilityIdentifier("card.\(card.id)")
                    }
                    .listStyle(.plain)
                }
            }
            .background(BindleColor.background)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Card name, set or number")
            .navigationTitle("Add card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var languageFilter: some View {
        HStack(spacing: BindleSpacing.xs) {
            chip("EN", selected: language == .en) { language = .en }
            chip("JP", selected: language == .ja) { language = .ja }
            chip("All", selected: language == nil) { language = nil }
            Spacer()
        }
        .padding(.horizontal, BindleSpacing.sm)
        .padding(.vertical, BindleSpacing.xs)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: selected ? .primary : .secondary))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(for card: CardRef) -> some View {
        HStack(spacing: BindleSpacing.sm) {
            CardThumbnail(card: card, cornerRadius: 4)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                Text("\(card.subtitle) · \(card.language.shortLabel)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }

    /// Never a blank result: explain the filters and offer to clear them (PRD Q29).
    private var noResults: some View {
        let filterText = language.map { " in \($0.shortLabel) cards" } ?? ""
        let message = query.isEmpty ? "No cards\(filterText) yet." : "Nothing matches \u{201C}\(query)\u{201D}\(filterText)."
        return EmptyStateView(
            title: "No cards found",
            message: message,
            actionTitle: "Clear filters"
        ) {
            query = ""
            language = nil
        }
    }
}
