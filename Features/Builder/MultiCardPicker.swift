import SwiftData
import SwiftUI

/// Instagram-style card picker (PRD v1.4 A, I): tabs for Search, Owned,
/// Wishlist and All cards; tap cards to select them in order, then add the
/// whole batch at once. The selection survives tab switches, and the picker
/// stays open after adding so a second batch needs no re-opening.
struct MultiCardPicker: View {
    var title = "Add cards"
    /// Empty pockets left on the page; nil when there is no limit (wishlist).
    var openPockets: Int?
    var cardsOnPage: Set<String> = []
    /// The page's cards, so recommendations can fit the page.
    var pageCards: [CardRef] = []
    var initialSource: PickerSource = .search
    /// Shows "put the rest on a new page" when the selection doesn't fit.
    var canAddPageForRest = false
    /// The picks in selection order, and whether overflow goes to a new page.
    let onAdd: ([CardSelection.Pick], Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @Environment(PriceStore.self) private var prices
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var pages: [Page]
    @Query(sort: \WishlistItem.createdAt, order: .reverse) private var items: [WishlistItem]

    @State private var source: PickerSource?
    @State private var selection = CardSelection()
    @State private var text = ""
    @State private var searchModel: CardSearchModel?
    @State private var allModel: CardSearchModel?
    @State private var isConfirmingOverflow = false
    @State private var addedNote: String?
    @State private var detailCard: CardRef?
    @State private var scanning = false
    /// Suggestions step aside while typing (see `tracksKeyboard`).
    @State private var isKeyboardUp = false

    private var current: PickerSource { source ?? initialSource }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BindleSearchField(text: $text, prompt: current.searchPrompt)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                UnderlineTabs(
                    options: PickerSource.allCases,
                    selection: Binding(get: { current }, set: { source = $0 }),
                    title: \.title,
                    identifier: "picker.source"
                )
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xxs)
                // Same cap as the bottom bar: at accessibility sizes on a small
                // phone the field, tabs and filters took the whole sheet above the
                // keyboard, leaving no row of results to tap.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                content
                    .frame(maxHeight: .infinity)
            }
            .background(BindleColor.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { bottomArea }
            .navigationDestination(item: $detailCard) { CardDetailView(card: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    HeaderIconButton("Scan a card", systemImage: "camera.viewfinder") { scanning = true }
                        .accessibilityIdentifier("picker.scan")
                }
                .plainToolbarItem()
            }
            .fullScreenCover(isPresented: $scanning) {
                // A card in hand is owned: it joins the selection as owned.
                ScanView(mode: .pick { card in
                    if !selection.contains(card) { selection.toggle(card, state: .owned) }
                    addedNote = nil
                })
            }
            .confirmationDialog(
                CardSelection.overflowMessage(selected: selection.count, openPockets: openPockets ?? 0) ?? "",
                isPresented: $isConfirmingOverflow,
                titleVisibility: .visible
            ) {
                overflowActions
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if searchModel == nil { searchModel = CardSearchModel(catalog: catalog) }
            if allModel == nil { allModel = CardSearchModel(catalog: catalog) }
        }
        .tracksKeyboard($isKeyboardUp)
        .onChange(of: text) { _, newValue in
            if current == .search { searchModel?.query = newValue }
        }
        .onChange(of: current) { _, newValue in
            if newValue == .search { searchModel?.query = text }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch current {
        case .search:
            if let searchModel { catalogResults(searchModel) }
        case .all:
            if let allModel { catalogResults(allModel) }
        case .owned:
            localGrid(
                PickerLibrary.filter(PickerLibrary.owned(pages: pages.compactMap(\.wishlistPage)), text: text),
                empty: ("No owned cards yet", "Cards you mark owned on any page show up here.")
            )
        case .wishlist:
            localGrid(
                PickerLibrary.filter(PickerLibrary.wishlist(pages: pages.compactMap(\.wishlistPage), items: items), text: text),
                empty: ("Your wishlist is empty", "Wanted cards from your pages and cards you save show up here.")
            )
        }
    }

    private func catalogResults(_ model: CardSearchModel) -> some View {
        VStack(spacing: 0) {
            CardFilterBar(model: model)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            CardSearchResults(
                model: model,
                layout: CardSearchLayout.three.effective(accessibilitySize: typeSize.isAccessibilitySize)
            ) { card in
                Button { toggle(card) } label: {
                    CardResultRow(card: card, badge: badge(for: card))
                }
                .buttonStyle(.plain)
                .modifier(PickAccessibility(card: card, number: selection.number(of: card)))
            } cell: { card in
                cell(card)
            }
        }
        .task(id: model.loadedCards.map(\.id)) { await prices.load(model.loadedCards) }
    }

    private func localGrid(_ cards: [CardRef], empty: (String, String)) -> some View {
        Group {
            if cards.isEmpty {
                EmptyStateView(
                    title: text.isEmpty ? empty.0 : "No matches",
                    message: text.isEmpty ? empty.1 : "Nothing matches \u{201C}\(text)\u{201D}."
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                        ForEach(cards) { cell($0) }
                    }
                    .padding(.horizontal, BindleSpacing.md)
                    .padding(.vertical, BindleSpacing.sm)
                }
                .task(id: cards.map(\.id)) { await prices.load(cards) }
            }
        }
    }

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)

    private func cell(_ card: CardRef) -> some View {
        let number = selection.number(of: card)
        return Button { toggle(card) } label: {
            CardGridCell(card: card, isOwned: ownedIDs.contains(card.id), price: prices.price(for: card))
                .overlay(alignment: .topTrailing) { PickBadge(number: number) }
                .overlay {
                    CardShape()
                        .strokeBorder(BindleColor.accent, lineWidth: number == nil ? 0 : 3)
                        .padding(-3)
                        .accessibilityHidden(true)
                }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("View details", systemImage: "info.circle") { detailCard = card }
        }
        .modifier(PickAccessibility(card: card, number: number))
    }

    private var bottomArea: some View {
        VStack(spacing: 0) {
            if !isKeyboardUp {
                RecommendedStrip(
                    selected: selection.picks.map(\.card), onPage: pageCards,
                    number: { selection.number(of: $0) }, toggle: { toggle($0, from: .search) }
                )
            }
            bottomBar
        }
    }

    private var bottomBar: some View {
        // Done lives here, not in the navigation bar, which hides its buttons
        // while the search field is active.
        HStack(spacing: BindleSpacing.sm) {
            Button("Done") { dismiss() }
                .font(.inter(.subheadline, .semibold))
                .lineLimit(1)
                .fixedSize()
                .frame(minHeight: BindleMetrics.minTapTarget)
                .accessibilityIdentifier("picker.done")
            VStack(alignment: .leading, spacing: 2) {
                Text(selection.isEmpty ? "Tap cards to select" : "\(selection.count) selected")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .lineLimit(2)
                    .accessibilityIdentifier("picker.count")
                if let addedNote {
                    Text(addedNote)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .accessibilityIdentifier("picker.added")
                }
            }
            Spacer(minLength: 0)
            Button(selection.isEmpty ? "Add" : selection.addLabel) { add() }
                .font(.inter(.subheadline, .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(BindleColor.onAccent)
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .background(Rectangle().fill(BindleColor.accentFill))
                .overlay(Rectangle().strokeBorder(BindleColor.actionBorder, lineWidth: BindleMetrics.hairlineWidth))
                .opacity(selection.isEmpty ? 0.5 : 1)
                .disabled(selection.isEmpty)
                .accessibilityIdentifier("picker.add")
        }
        .padding(.horizontal, BindleSpacing.md)
        .padding(.vertical, BindleSpacing.xs)
        // Same cap as the builder's bar: at accessibility sizes the bar would
        // otherwise break "Done" and "Add" mid-word and cover half the list.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(.regularMaterial)
    }

    @ViewBuilder
    private var overflowActions: some View {
        let open = openPockets ?? 0
        if open > 0 {
            Button(open == 1 ? "Add the first card" : "Add the first \(open)") { commit(newPageForRest: false) }
        }
        if canAddPageForRest {
            Button(open > 0 ? "Add \(open), put the rest on a new page" : "Put them on a new page") { commit(newPageForRest: true) }
        }
        Button("Keep choosing", role: .cancel) {}
    }

    private func badge(for card: CardRef) -> String? {
        if let number = selection.number(of: card) { return "Selected \(number)" }
        return cardsOnPage.contains(card.id) ? "On this page" : nil
    }

    private var ownedIDs: Set<String> {
        Set(PickerLibrary.owned(pages: pages.compactMap(\.wishlistPage)).map(\.id))
    }

    private func toggle(_ card: CardRef, from source: PickerSource? = nil) {
        selection.toggle(card, state: (source ?? current).defaultState(for: card, ownedIDs: ownedIDs))
        addedNote = nil
        // A pick ends the typing: the keyboard goes, and suggestions for the pick show.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func add() {
        if let openPockets, selection.count > openPockets {
            isConfirmingOverflow = true
        } else {
            commit(newPageForRest: false)
        }
    }

    private func commit(newPageForRest: Bool) {
        let count = newPageForRest ? selection.count : min(selection.count, openPockets ?? selection.count)
        onAdd(selection.picks, newPageForRest)
        addedNote = count == 1 ? "Added 1 card" : "Added \(count) cards"
        selection.removeAll()
    }
}

/// Number badge on a selected card, like the photo picker.
private struct PickBadge: View {
    let number: Int?

    var body: some View {
        ZStack {
            if let number {
                Text("\(number)")
                    .font(.inter(.caption2, .bold).monospacedDigit())
                    .foregroundStyle(BindleColor.background)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(BindleColor.ink))
                    .overlay(Circle().strokeBorder(BindleColor.background, lineWidth: 2))
            } else {
                Circle()
                    .strokeBorder(BindleColor.surface, lineWidth: 2)
                    .background(Circle().fill(BindleColor.ink.opacity(0.25)))
                    .frame(width: 24, height: 24)
                    // It sits on card art, not on the page: keep the light ring and
                    // dark wash in dark mode too, or it inverts and disappears.
                    .environment(\.colorScheme, .light)
            }
        }
        .padding(6)
        .accessibilityHidden(true)
    }
}

private struct PickAccessibility: ViewModifier {
    let card: CardRef
    let number: Int?

    func body(content: Content) -> some View {
        content
            .accessibilityValue(number.map { "Selected, \($0)" } ?? "")
            .accessibilityAddTraits(number == nil ? [] : .isSelected)
            .accessibilityIdentifier("pick.\(card.providerId)")
    }
}

/// The picker's local sources, as pure functions for tests.
enum PickerLibrary {
    /// Every card owned on any page, most recently changed page first, once each.
    static func owned(pages: [WishlistPage]) -> [CardRef] {
        unique(pages.sorted { $0.updatedAt > $1.updatedAt }.flatMap { page in
            page.grid.slots.compactMap { $0.state == .owned ? $0.card : nil }
        })
    }

    /// Every wanted card, from pages and standalone items, once each.
    static func wishlist(pages: [WishlistPage], items: [WishlistItem]) -> [CardRef] {
        let entries = Wishlist.entries(pages: pages, items: items.compactMap(\.standalone))
        return unique(entries.sorted { $0.addedAt > $1.addedAt }.map(\.card))
    }

    static func filter(_ cards: [CardRef], text: String) -> [CardRef] {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return cards }
        return cards.filter { SearchNormalizer.matches(text, in: "\($0.name) \($0.setName) \($0.number)") }
    }

    static func unique(_ cards: [CardRef]) -> [CardRef] {
        var seen = Set<String>()
        return cards.filter { seen.insert($0.id).inserted }
    }
}

/// Whether the keyboard is on screen. The picker hides its suggestion strip
/// then: on a small phone, with the keyboard up, the strip and the bottom bar
/// left no room for search results, and a tap meant for a result hit what
/// covered it (Done, on iOS 17). Seen on CI's smaller, older iPhone.
private struct KeyboardTracking: ViewModifier {
    @Binding var isUp: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isUp = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isUp = false }
    }
}

extension View {
    fileprivate func tracksKeyboard(_ isUp: Binding<Bool>) -> some View {
        modifier(KeyboardTracking(isUp: isUp))
    }
}

extension PickerSource {
    fileprivate var searchPrompt: String {
        switch self {
        case .search, .all: "Card name, set or number"
        case .owned: "Search your owned cards"
        case .wishlist: "Search your wishlist"
        }
    }
}
