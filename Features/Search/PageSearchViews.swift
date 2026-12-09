import SwiftUI

/// Sort and filter pills for page results: Most saved / liked / newest,
/// EN / JP, pocket size, complete.
struct PageFilterBar: View {
    @Bindable var model: PageSearchModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BindleSpacing.xs) {
                Menu {
                    Picker("Sort", selection: $model.sort) {
                        ForEach(PageSort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Text(model.sort.title)
                }
                .buttonStyle(PillButtonStyle(kind: .primary))

                toggle("EN", isOn: model.language == .en) { model.language = model.language == .en ? nil : .en }
                toggle("JP", isOn: model.language == .ja) { model.language = model.language == .ja ? nil : .ja }
                Menu {
                    Button("Any size") { model.layout = nil }
                    ForEach(PageLayout.allCases) { layout in
                        Button(layout.title) { model.layout = layout }
                    }
                } label: {
                    Text(model.layout?.title ?? "Size")
                }
                .buttonStyle(PillButtonStyle(kind: model.layout == nil ? .secondary : .primary))
                toggle("Complete", isOn: model.completeOnly) { model.completeOnly.toggle() }
            }
            .padding(.horizontal, BindleSpacing.sm)
            .padding(.vertical, BindleSpacing.xs)
        }
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: isOn ? .primary : .secondary))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Page results: full pages, not a card list (PRD: Per-screen design).
struct PageSearchResults: View {
    @Bindable var model: PageSearchModel
    var emptyHint = "Search a Pokémon, like Entei, to see pages that include it."

    var body: some View {
        // ZStack, not Group: a Group would copy .task onto every branch.
        ZStack {
            switch model.phase {
            case .idle:
                EmptyStateView(title: "Find pages by card", message: emptyHint)
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let offline):
                EmptyStateView(
                    title: offline ? "You're offline" : "Search isn't working right now",
                    message: offline ? "Page search needs a connection." : "Try again in a moment.",
                    actionTitle: "Retry"
                ) {
                    Task { await model.run(debounce: .zero) }
                }
            case .loaded(let pages) where pages.isEmpty:
                EmptyStateView(
                    title: "No pages yet",
                    message: model.hasFilters
                        ? "No public pages match with \(model.filterDescription)."
                        : "Nobody has published a page with this card yet. Yours could be the first.",
                    actionTitle: model.hasFilters ? "Clear filters" : nil
                ) {
                    model.clearFilters()
                }
            case .loaded(let pages):
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())],
                        spacing: BindleSpacing.md
                    ) {
                        ForEach(pages) { page in
                            NavigationLink(value: page) { PublicPageCell(page: page) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("pageResult.\(page.title)")
                        }
                    }
                    .padding(BindleSpacing.sm)
                }
            }
        }
        .task(id: model.request) { await model.run() }
    }
}

/// "Pages with this card" on card detail: exact printing or any of the species.
struct PagesWithCardSection: View {
    let card: CardRef
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @State private var model: PageSearchModel?
    @State private var exact = false

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Pages with this card")
                .font(BindleFont.title)
                .foregroundStyle(BindleColor.ink)
            Picker("Match", selection: $exact) {
                Text("Any \(SpeciesName.from(cardName: card.name))").tag(false)
                Text("This exact printing").tag(true)
            }
            .pickerStyle(.segmented)
            if let model {
                results(model)
            }
        }
        .onAppear {
            guard model == nil else { return }
            let model = PageSearchModel(discovery: discovery)
            model.species = SpeciesName.from(cardName: card.name)
            model.language = card.language
            self.model = model
        }
        .onChange(of: exact) { _, exact in
            model?.exactCardID = exact ? card.id : nil
        }
        .task(id: model?.request) { await model?.run(debounce: .zero) }
        .onAppear { analytics.track(.cardPagesViewed, ["cardId": card.id]) }
    }

    @ViewBuilder
    private func results(_ model: PageSearchModel) -> some View {
        switch model.phase {
        case .loaded(let pages) where !pages.isEmpty:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: BindleSpacing.sm) {
                    ForEach(pages) { page in
                        NavigationLink(value: page) { PublicPageCell(page: page).frame(width: 160) }
                            .buttonStyle(.plain)
                    }
                }
            }
        case .loaded:
            Text("No public pages with this card yet.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        case .failed(let offline):
            Text(offline ? "Connect to see pages with this card." : "Pages couldn't load.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        case .idle, .loading:
            ProgressView()
        }
    }
}
