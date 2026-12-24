import SwiftData
import SwiftUI

/// Discover tab: search by Pokémon or creator, a sort and filters, then the
/// pages in two columns (owner, 2026-12-23; replaces the Popular, This week
/// and New tabs). Tapping a page opens the large view, which swipes through
/// the same results. Only full pages show (server rule).
struct DiscoverView: View {
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @Environment(\.modelContext) private var modelContext
    @State private var model: BrowseModel?
    @State private var creator: CreatorProfile?
    /// The username last looked up, so "not found" never shows while looking.
    @State private var lookedUp: String?
    @State private var lookupFailed = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader("Discover")
                if let model {
                    BindleSearchField(text: Bindable(model).text, prompt: "Pokémon or @creator")
                        .padding(.horizontal, BindleSpacing.pageMargin)
                        .padding(.top, BindleSpacing.xs)
                    BrowseBar(model: model)
                    if let creator { CreatorMatchRow(creator: creator) }
                    results(model)
                        .providesPublicPageLook(highlightsOwned: model.ownedOnly)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .task(id: model.request) { await model.run() }
                        .task(id: model.query.creatorUsername) { await lookUpCreator(model.query.creatorUsername) }
                } else {
                    Spacer(minLength: 0)
                }
            }
            .background(BindleColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: BrowsePageRoute.self) { route in
                if let model {
                    BrowsePager(model: model, start: route.id)
                        .providesPublicPageLook(highlightsOwned: model.ownedOnly ? true : nil)
                }
            }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
        }
        .onAppear {
            if model == nil {
                let context = modelContext
                model = BrowseModel(
                    discovery: discovery,
                    owned: { OwnedSet((try? context.fetch(FetchDescriptor<OwnedCard>())) ?? []).ids },
                    interests: { FeedInterests.current(context: context) }
                )
            }
            analytics.track(.feedViewed)
        }
    }

    @ViewBuilder
    private func results(_ model: BrowseModel) -> some View {
        if model.query.isCreatorOnly {
            creatorOnly(model.query)
        } else {
            switch model.phase {
            case .loading:
                ScrollView { SkeletonPageGrid(count: 6).padding(BindleSpacing.pageMargin) }
                    .scrollDisabled(true)
            case .failed(let offline):
                EmptyStateView(
                    title: offline ? "You're offline" : "Pages didn't load",
                    message: offline
                        ? "Discover needs a connection. Your binders still work offline."
                        : "Something went wrong on our side. Try again in a moment.",
                    actionTitle: "Retry",
                    actionKind: .selected
                ) {
                    Task { await model.refresh() }
                }
            case .ready where model.pages.isEmpty && model.ownedOnly:
                noOwnedPages(model)
            case .ready where model.pages.isEmpty:
                empty(model)
            case .ready:
                grid(model)
            }
        }
    }

    /// "@name" lists no pages: the creator's row above leads to theirs.
    @ViewBuilder
    private func creatorOnly(_ query: DiscoverQuery) -> some View {
        if query.creatorUsername == nil {
            EmptyStateView(title: "Find a creator", message: "Type their full username after the @.")
        } else if lookupFailed {
            EmptyStateView(title: "Search isn't working right now", message: "Check your connection and try again in a moment.")
        } else if creator == nil, lookedUp == query.creatorUsername {
            EmptyStateView(title: "No creator found", message: "Check the spelling. It has to be their full username.")
        } else {
            Color.clear
        }
    }

    private func noOwnedPages(_ model: BrowseModel) -> some View {
        let isNarrowed = model.hasFilters || !model.request.species.isEmpty
        return EmptyStateView(
            title: model.ownsNothing ? "No owned cards yet" : "No pages with your cards",
            message: model.ownsNothing
                ? "Mark cards you own in Search or on your pages, and pages that use them show up here."
                : isNarrowed
                    ? "No pages with a card you own match this search and these filters."
                    : "No public pages use a card you own yet.",
            actionTitle: "Turn off My cards",
            actionKind: .selected
        ) {
            model.setOwnedOnly(false)
        }
    }

    private func empty(_ model: BrowseModel) -> some View {
        let isSearching = !model.request.species.isEmpty
        return EmptyStateView(
            title: isSearching || model.hasFilters ? "No pages found" : "No pages yet",
            message: model.hasFilters
                ? "No public pages match these filters."
                : isSearching
                    ? "Nobody has published a page with this Pokémon yet. Yours could be the first."
                    : "Published pages show up here once every pocket is filled.",
            actionTitle: model.hasFilters ? "Clear filters" : isSearching ? nil : "Refresh",
            actionKind: .selected
        ) {
            if model.hasFilters { model.clearFilters() } else { Task { await model.refresh() } }
        }
    }

    private func grid(_ model: BrowseModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                if let note = model.sort.quietNote(for: model.pages) {
                    Text(note)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("discover.quietNote")
                }
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top),
                        GridItem(.flexible(), alignment: .top),
                    ],
                    spacing: BindleSpacing.md
                ) {
                    ForEach(model.pages) { page in
                        NavigationLink(value: BrowsePageRoute(id: page.id)) {
                            PublicPageCell(page: page, savesLabel: model.sort.savesLabel(for: page))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pageResult.\(page.title)")
                        .task { await model.loadMoreIfNeeded(current: page) }
                    }
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.refresh() }
        .accessibilityIdentifier("discover.pages")
    }

    private func lookUpCreator(_ username: String?) async {
        lookupFailed = false
        guard let username else {
            creator = nil
            lookedUp = nil
            return
        }
        guard lookedUp != username else { return } // back from another screen
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let found = try await discovery.creator(username: username)
            guard !Task.isCancelled else { return }
            creator = found
            lookedUp = username
        } catch {
            guard !Task.isCancelled else { return }
            creator = nil
            lookedUp = nil
            lookupFailed = true
        }
    }
}
