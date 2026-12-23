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
                    // A Label, like Sort: iOS 18 gives a Menu's bare Text label a one-line, tight-height box that can clip.
                    Label(model.sort.title, systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()

                toggle("EN", isOn: model.language == .en) { model.language = model.language == .en ? nil : .en }
                toggle("JP", isOn: model.language == .ja) { model.language = model.language == .ja ? nil : .ja }
                Menu {
                    Button("Any size") { model.layout = nil }
                    ForEach(PageLayout.allCases) { layout in
                        Button(layout.title) { model.layout = layout }
                    }
                } label: {
                    Label(model.layout?.title ?? "Size", systemImage: "square.grid.3x3")
                }
                .buttonStyle(PillButtonStyle(kind: model.layout == nil ? .secondary : .selected, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()
                toggle("Complete", isOn: model.completeOnly) { model.completeOnly.toggle() }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
        }
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: isOn ? .selected : .secondary, compact: true))
            // Full label in the scrolling row, never clipped.
            .fixedSize()
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Page results: full pages, not a card list (PRD: Per-screen design).
struct PageSearchResults: View {
    @Bindable var model: PageSearchModel
    var emptyHint = "Search a Pokémon to see pages that include it."

    var body: some View {
        // ZStack, not Group: a Group would copy .task onto every branch.
        ZStack {
            switch model.phase {
            case .idle:
                EmptyStateView(title: "Find pages by card", message: emptyHint)
            case .loading:
                ScrollView { SkeletonPageGrid().padding(BindleSpacing.sm) }
                    .scrollDisabled(true)
            case .failed(let offline):
                EmptyStateView(
                    title: offline ? "You're offline" : "Search isn't working right now",
                    message: offline ? "Page search needs a connection." : "Try again in a moment.",
                    actionTitle: "Retry",
                    actionKind: .selected
                ) {
                    Task { await model.run(debounce: .zero) }
                }
            case .loaded(let pages) where pages.isEmpty:
                EmptyStateView(
                    title: "No pages yet",
                    message: model.hasFilters
                        ? "No public pages match with \(model.filterDescription)."
                        : "Nobody has published a page with this card yet. Yours could be the first.",
                    actionTitle: model.hasFilters ? "Clear filters" : nil,
                    actionKind: .selected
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

/// "On public pages" on card detail: a row of small previews of pages with
/// this exact card, then a link to pages with any card of the same name.
struct PagesWithCardSection: View {
    let card: CardRef

    /// "Legendary beasts, 2 of 3 owned, with Entei, Entei V, Lugia": the
    /// preview is a picture, so the label names its cards.
    static func linkLabel(_ page: PublicPage) -> String {
        let names = page.grid.cards.map(\.name)
        return "\(page.title), \(page.countsLabel)" + (names.isEmpty ? "" : ", with " + names.joined(separator: ", "))
    }

    /// "See pages with any Charizard". The name alone, not "any Pokémon", so it
    /// also reads right for Trainer and Energy cards.
    static func anyLabel(_ card: CardRef) -> String {
        "See pages with any \(SpeciesName.from(cardName: card.name))"
    }

    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @State private var model: PageSearchModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("On public pages")
                    .font(.inter(.headline))
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            if let model {
                results(model)
            }
            NavigationLink { PagesWithCardList(card: card) } label: {
                HStack {
                    Text(Self.anyLabel(card))
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").font(BindleIcon.chevron).accessibilityHidden(true)
                }
                .font(BindleFont.body(.medium))
                .foregroundStyle(BindleColor.ink)
                .frame(minHeight: BindleMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("cardDetail.seeAllPages")
        }
        .onAppear {
            guard model == nil else { return }
            let model = PageSearchModel(discovery: discovery)
            model.exactCardID = card.id
            self.model = model
        }
        .task(id: model?.request) { await model?.run(debounce: .zero) }
        .onAppear { analytics.track(.cardPagesViewed, ["cardId": card.id]) }
    }

    @ViewBuilder
    private func results(_ model: PageSearchModel) -> some View {
        switch model.phase {
        case .loaded(let pages) where !pages.isEmpty:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(pages.prefix(12)) { page in
                        NavigationLink(value: page) {
                            VStack(alignment: .leading, spacing: 6) {
                                PublicPagePreview(grid: page.grid)
                                    .fitted(height: BindleMetrics.pagePreviewHeight)
                                Text(page.title)
                                    .font(.inter(.caption2))
                                    .foregroundStyle(BindleColor.secondaryInk)
                                    // Wraps rather than clipping at larger text sizes.
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(width: page.grid.layout.previewWidth(forHeight: BindleMetrics.pagePreviewHeight))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Self.linkLabel(page))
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
            HStack(alignment: .top, spacing: 10) {
                ForEach(0..<3, id: \.self) { _ in SkeletonPageTile().frame(width: 108) }
            }
            .skeleton(label: "Loading pages")
        }
    }
}

/// Every public page with this card's Pokémon, or this exact printing.
struct PagesWithCardList: View {
    let card: CardRef
    @Environment(\.discovery) private var discovery
    @State private var model: PageSearchModel?
    @State private var exact = false

    static func makeModel(for card: CardRef, discovery: any DiscoveryService) -> PageSearchModel {
        let model = PageSearchModel(discovery: discovery)
        model.species = SpeciesName.from(cardName: card.name)
        return model
    }

    var body: some View {
        VStack(spacing: 0) {
            UnderlineTabs(
                options: [false, true],
                selection: $exact,
                title: { $0 ? "This exact printing" : "Any \(SpeciesName.from(cardName: card.name))" },
                identifier: "pages.match"
            )
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
            if let model {
                PageSearchResults(model: model)
            }
        }
        .background(BindleColor.background)
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .onAppear {
            if model == nil { model = Self.makeModel(for: card, discovery: discovery) }
        }
        .onChange(of: exact) { _, exact in
            model?.exactCardID = exact ? card.id : nil
        }
    }
}
