import SwiftUI

/// EN / JP / All chips plus a set menu.
struct CardFilterBar: View {
    @Bindable var model: CardSearchModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BindleSpacing.xs) {
                chip("EN", selected: model.language == .en) { model.setLanguage(.en) }
                chip("JP", selected: model.language == .ja) { model.setLanguage(.ja) }
                chip("All", selected: model.language == nil) { model.setLanguage(nil) }
                setMenu
            }
            .padding(.horizontal, BindleSpacing.sm)
            .padding(.vertical, BindleSpacing.xs)
        }
        .task(id: model.language) { await model.loadSets() }
    }

    private var setMenu: some View {
        Menu {
            Button("All sets") { model.selectedSet = nil }
            ForEach(model.sets) { set in
                Button(set.name) { model.selectedSet = set }
            }
        } label: {
            HStack(spacing: BindleSpacing.xxs) {
                Text(model.selectedSet?.name ?? "Set")
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2)
            }
        }
        .buttonStyle(PillButtonStyle(kind: model.selectedSet == nil ? .secondary : .primary))
        .accessibilityLabel(model.selectedSet.map { "Set filter, \($0.name)" } ?? "Set filter, all sets")
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: selected ? .primary : .secondary))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One search result: thumbnail left, name and set middle.
struct CardResultRow: View {
    let card: CardRef
    var badge: String?

    var body: some View {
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
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(BindleColor.hairline))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Loading, empty, offline and results states for a card search (PRD Q28, Q29).
struct CardSearchResults<Row: View>: View {
    @Bindable var model: CardSearchModel
    @ViewBuilder let row: (CardRef) -> Row
    @Environment(\.analytics) private var analytics

    var body: some View {
        // ZStack, not Group: a Group would copy .task onto every branch.
        ZStack {
            switch model.phase {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let error):
                EmptyStateView(
                    title: error == .offline ? "You're offline" : "Search isn't working right now",
                    message: error == .offline
                        ? "Card search needs a connection. Your binders still work offline."
                        : "Something went wrong on our side. Try again in a moment.",
                    actionTitle: "Retry"
                ) {
                    Task { await model.run(debounced: false) }
                }
            case .loaded(let cards) where cards.isEmpty:
                EmptyStateView(
                    title: "No cards found",
                    message: emptyMessage,
                    actionTitle: model.hasActiveFilters ? "Clear filters" : nil
                ) {
                    model.clearFilters()
                }
            case .loaded(let cards):
                List(cards) { card in
                    row(card)
                }
                .listStyle(.plain)
            }
        }
        .task(id: model.request) {
            await model.run()
            // Counted once the debounce settles on a typed query.
            guard !Task.isCancelled, !model.query.isEmpty else { return }
            analytics.track(.cardSearched, ["query": String(model.query.prefix(60)), "language": model.language?.rawValue ?? "any"])
        }
    }

    private var emptyMessage: String {
        let filters = model.filterDescription
        let scope = filters.isEmpty ? "" : " in \(filters)"
        return model.query.isEmpty
            ? "No cards\(scope) yet."
            : "Nothing matches \u{201C}\(model.query)\u{201D}\(scope)."
    }
}
