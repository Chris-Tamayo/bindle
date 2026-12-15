import SwiftUI

/// Discover tab: a vertical, full-screen, swipeable feed of public pages
/// (PRD: Shuffle feed, Per-screen design). Follows the phone's light or dark
/// mode like the rest of the app (owner, 2026-12-10).
struct DiscoverView: View {
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @Environment(\.modelContext) private var modelContext
    @Environment(\.topPages) private var topPages
    /// Top is left out while the backend doesn't have it yet.
    @State private var showsTop = false
    @State private var model: FeedModel?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                BindleColor.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    ScreenHeader("Discover")
                    // Page search sits with the community (moved from the Search tab).
                    HStack(spacing: BindleSpacing.xs) {
                        DiscoverSearchBar()
                        if showsTop { TopPagesButton() }
                    }
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                    if let model {
                        content(model)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: DiscoverSearchRoute.self) { _ in DiscoverSearchView() }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
            .navigationDestination(for: TopPagesRoute.self) { _ in TopPagesView() }
        }
        .onAppear {
            if model == nil {
                let context = modelContext
                model = FeedModel(discovery: discovery) { FeedInterests.current(context: context) }
            }
            analytics.track(.feedViewed)
        }
        .task(id: model == nil) { await model?.start() }
        .task { if !showsTop { showsTop = await topPages.isAvailable() } }
    }

    @ViewBuilder
    private func content(_ model: FeedModel) -> some View {
        switch model.phase {
        case .loading where model.pages.isEmpty:
            SkeletonFeedItem()
        case .failed(let offline):
            EmptyStateView(
                title: offline ? "You're offline" : "The feed didn't load",
                message: offline
                    ? "The feed needs a connection. Your binders still work offline."
                    : "Something went wrong on our side. Try again in a moment.",
                actionTitle: "Retry",
                actionKind: .selected
            ) {
                Task { await model.refresh() }
            }
        case .ready where model.pages.isEmpty:
            EmptyStateView(
                title: "No pages yet",
                message: "Published pages will show up here.",
                actionTitle: "Refresh",
                actionKind: .selected
            ) {
                Task { await model.refresh() }
            }
        default:
            feed(model)
        }
    }

    private func feed(_ model: FeedModel) -> some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.pages) { page in
                        FeedItemView(page: page)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .task {
                                analytics.track(.feedPageImpression, ["pageId": page.id.uuidString])
                                await model.loadMoreIfNeeded(current: page)
                                await ImagePrefetcher.prefetch(model.upcomingThumbnails(after: page))
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .refreshable { await model.refresh() }
        }
        .clipped() // the next page must not show through below the tab bar
        .accessibilityIdentifier("feed")
    }
}

/// One feed page, redesigned to the minimalist mock: creator row on top, the
/// page on a dark sheet, then like, save, share and "Copy to my binder".
/// Nothing covers the cards.
struct FeedItemView: View {
    let page: PublicPage

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            Spacer(minLength: 0)
            header
            NavigationLink(value: page) {
                PagePreview(grid: page.grid)
                    .padding(12)
                    .background(Rectangle().fill(BindleColor.surface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(page.title), \(page.progress.label). Opens the page.")
            PageSocialActions(page: page, style: .feed)
            PageMoneyLabel(grid: page.grid, showsProgress: false)
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, BindleSpacing.md)
        // Each item is one screen tall, so past this size the text crowds the page itself out.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(initial)
                .font(.inter(.subheadline, .semibold))
                .foregroundStyle(BindleColor.ink)
                .dynamicTypeSize(...DynamicTypeSize.xLarge) // must stay inside its 36pt circle
                .frame(width: 36, height: 36)
                .background(Circle().fill(BindleColor.hairline))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(page.title)
                    .font(.inter(.body, .semibold))
                    .foregroundStyle(BindleColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                // Side by side when it fits, stacked at large text sizes.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) { creator; ownedText }
                    VStack(alignment: .leading, spacing: 1) { creator; ownedText }
                }
                .font(BindleFont.meta)
                PageMetaLine(page: page)
                if page.isPersonalized {
                    Label {
                        Text("For you: cards you collect, want or looked at")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "sparkle").accessibilityHidden(true)
                    }
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("feed.forYou")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var creator: some View {
        if let username = page.creatorUsername, !page.isSeed {
            NavigationLink(value: CreatorRoute(username: username)) {
                Text("@\(username)").foregroundStyle(BindleColor.ink)
            }
        } else {
            Text(page.creatorLabel).foregroundStyle(BindleColor.secondaryInk)
        }
    }

    private var ownedText: some View {
        Text("· \(page.progress.owned) of \(page.capacity) owned")
            .foregroundStyle(BindleColor.secondaryInk)
    }

    private var initial: String {
        String((page.creatorUsername ?? page.creatorLabel).prefix(1)).uppercased()
    }
}
