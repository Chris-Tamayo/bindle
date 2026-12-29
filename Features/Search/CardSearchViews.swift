import SwiftUI

/// EN / JP / All chips plus a set filter that opens the set list with pictures.
struct CardFilterBar: View {
    @Bindable var model: CardSearchModel
    @State private var isPickingSet = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if scrolls {
                ScrollView(.horizontal, showsIndicators: false) { chips }
            } else {
                chips.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: model.language) { await model.loadSets() }
    }

    private var chips: some View {
        HStack(spacing: BindleSpacing.xs) {
            chip("EN", selected: model.language == .en) { model.setLanguage(.en) }
            chip("JP", selected: model.language == .ja) { model.setLanguage(.ja) }
            chip("All", selected: model.language == nil) { model.setLanguage(nil) }
            setMenu
        }
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.xs)
    }

    /// The chips outgrow the row only at larger text sizes. At the usual sizes
    /// they stay put, so a long set name shortens to the space that is left.
    private var scrolls: Bool { typeSize > .large }

    private var setMenu: some View {
        Button {
            isPickingSet = true
        } label: {
            HStack(spacing: BindleSpacing.xxs) {
                Text(model.selectedSet.map { CardRef.shortSetName($0.name) } ?? "Set")
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // In the scrolling row nothing else limits a long set name.
                    .frame(maxWidth: scrolls ? 140 : nil, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down").font(BindleIcon.disclosure)
            }
        }
        .buttonStyle(PillButtonStyle(kind: model.selectedSet == nil ? .secondary : .selected, compact: true))
        .fixedSize(horizontal: scrolls, vertical: true)
        .accessibilityLabel(model.selectedSet.map { "Set filter, \($0.name)" } ?? "Set filter, all sets")
        .accessibilityIdentifier("search.setFilter")
        .sheet(isPresented: $isPickingSet) {
            SetPickerSheet(sets: model.sets, selected: model.selectedSet) { model.selectedSet = $0 }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: selected ? .selected : .secondary, compact: true))
            // Full label in the scrolling row, never clipped.
            .fixedSize()
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One search result: thumbnail left, name and set middle.
struct CardResultRow: View {
    let card: CardRef
    var badge: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            CardThumbnail(card: card)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                Text("\(card.subtitle) · \(card.language.shortLabel)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                // At accessibility sizes a trailing badge leaves the name a
                // sliver of width and breaks it letter by letter.
                if typeSize.isAccessibilitySize { badgeView }
            }
            Spacer()
            if !typeSize.isAccessibilitySize { badgeView }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var badgeView: some View {
        if let badge {
            Text(badge)
                .font(.inter(.caption2, .semibold))
                .foregroundStyle(BindleColor.secondaryInk)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .overlay(Rectangle().strokeBorder(BindleColor.hairline))
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Loading, empty, offline and results states for a card search (PRD Q28, Q29).
struct CardSearchResults<Row: View, Cell: View>: View {
    @Bindable var model: CardSearchModel
    var layout: CardSearchLayout = .list
    /// When set, nothing shows until you type or pick a set; this hint shows
    /// instead (owner, 2026-12-11: the Search tab starts empty).
    var idleHint: String?
    @ViewBuilder let row: (CardRef) -> Row
    /// Grid cell for the 2- and 3-across layouts.
    @ViewBuilder var cell: (CardRef) -> Cell
    @Environment(\.analytics) private var analytics

    var body: some View {
        // ZStack, not Group: a Group would copy .task onto every branch.
        ZStack {
            if let idleHint, model.isBlank {
                EmptyStateView(title: "Find a card", message: idleHint)
            } else {
                phaseView
            }
        }
        .task(id: model.request) {
            if idleHint != nil, model.isBlank { return }
            await model.run()
            // Counted once the debounce settles on a typed query.
            guard !Task.isCancelled, !model.query.isEmpty else { return }
            analytics.track(.cardSearched, ["query": String(model.query.prefix(60)), "language": model.language?.rawValue ?? "any"])
        }
    }

    @ViewBuilder
    private var phaseView: some View {
            switch model.phase {
            case .idle, .loading:
                SkeletonCardResults(columns: layout.columns, spacing: layout.spacing)
            case .failed(let error):
                EmptyStateView(
                    title: error == .offline ? "You're offline" : "Search isn't working right now",
                    message: error == .offline
                        ? "Card search needs a connection. Your binders still work offline."
                        : "Can't reach \(AppBrand.name) right now. Your binders still work. Try again in a moment.",
                    actionTitle: "Retry",
                    actionKind: .selected
                ) {
                    Task { await model.run(debounced: false) }
                }
            case .loaded(let cards) where cards.isEmpty:
                EmptyStateView(
                    title: "No cards found",
                    message: emptyMessage,
                    actionTitle: model.hasActiveFilters ? model.clearTitle : nil,
                    actionKind: .selected
                ) {
                    model.clearFilters()
                }
            case .loaded(let cards):
                if let columns = layout.columns {
                    ScrollView {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: layout.spacing, alignment: .top), count: columns),
                            spacing: BindleSpacing.md
                        ) {
                            ForEach(cards) { cell($0) }
                        }
                        .padding(.horizontal, BindleSpacing.md)
                        .padding(.vertical, BindleSpacing.sm)
                    }
                    // Another set starts at its first card, not where the last one was scrolled to.
                    .id(model.selectedSet?.id)
                    .accessibilityIdentifier("search.grid")
                } else {
                    List(cards) { card in
                        row(card)
                    }
                    .listStyle(.plain)
                    .id(model.selectedSet?.id)
                }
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

extension CardSearchResults where Cell == EmptyView {
    /// List only (the builder's card picker).
    init(model: CardSearchModel, @ViewBuilder row: @escaping (CardRef) -> Row) {
        self.init(model: model, layout: .list, idleHint: nil, row: row) { _ in EmptyView() }
    }
}

/// Search results as 2 across, 3 across (default) or a list (redesign, 2026-12).
enum CardSearchLayout: String, CaseIterable, Identifiable {
    case two, three, list

    static let storageKey = "search.cardLayout.v2"

    var id: String { rawValue }

    var columns: Int? {
        switch self {
        case .two: 2
        case .three: 3
        case .list: nil
        }
    }

    var spacing: CGFloat { self == .two ? 12 : 10 }

    /// The layout actually shown. At accessibility text sizes a grid cell is too
    /// narrow for its name, set and price, so results fall back to the list;
    /// the saved choice comes back when the text size does.
    func effective(accessibilitySize: Bool) -> CardSearchLayout {
        accessibilitySize ? .list : self
    }

    var label: String {
        switch self {
        case .two: "Two columns"
        case .three: "Three columns"
        case .list: "List"
        }
    }

    var systemImage: String {
        switch self {
        case .two: "square.grid.2x2"
        case .three: "square.grid.3x3"
        case .list: "list.bullet"
        }
    }
}

/// Compact 2 / 3 / list switch at the end of the filter row.
struct CardLayoutToggle: View {
    @Binding var layout: CardSearchLayout

    var body: some View {
        HStack(spacing: 2) {
            ForEach(CardSearchLayout.allCases) { option in
                Button {
                    layout = option
                } label: {
                    Image(systemName: option.systemImage)
                        .font(BindleIcon.small)
                        .foregroundStyle(layout == option ? BindleColor.ink : BindleColor.secondaryInk)
                        .frame(width: 36, height: BindleMetrics.minTapTarget)
                        .background(
                            Rectangle()
                                .fill(layout == option ? BindleColor.hairline : .clear)
                                .frame(height: 28)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(layout == option ? .isSelected : [])
                .accessibilityIdentifier("search.layout.\(option.rawValue)")
            }
        }
    }
}

/// One card in the search grid: art, a check when it's owned in a binder,
/// then name, set, and number with the market price.
struct CardGridCell: View {
    let card: CardRef
    let isOwned: Bool
    let price: CardPrice?
    /// Picked in a card picker: an outline around the art, clear of the text under it.
    var isSelected = false

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            CardThumbnail(card: card)
                .overlay {
                    if isSelected {
                        CardShape()
                            .strokeBorder(BindleColor.accent, lineWidth: 2)
                            .padding(-2)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isOwned {
                        Image(systemName: "checkmark")
                            .font(BindleIcon.badge)
                            .foregroundStyle(BindleColor.background)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(BindleColor.ink))
                            .overlay(Circle().strokeBorder(BindleColor.background, lineWidth: 2))
                            .padding(6)
                    }
                }
            Text(card.name)
                .font(.inter(.caption, .semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(1)
                // Inter runs a little wider than SF Pro; shrink slightly before truncating.
                .minimumScaleFactor(0.85)
            // The number has its own line with the price, so a long set name can't push it out.
            Group {
                Text(card.shortSetName)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if !card.number.isEmpty || price != nil {
                    HStack(spacing: BindleSpacing.xxs) {
                        Text(card.number)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        if let price {
                            Text(Money.format(price.marketPrice, currency: price.currency))
                                .foregroundStyle(BindleColor.ink)
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }
            }
            .font(.inter(.caption2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityText: String {
        var parts = [card.name, card.subtitle, card.language.shortLabel]
        if let price { parts.append(Money.format(price.marketPrice, currency: price.currency)) }
        if isOwned { parts.append("owned") }
        return parts.joined(separator: ", ")
    }
}
