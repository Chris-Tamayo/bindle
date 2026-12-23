import SwiftUI

/// Discover tab: a vertical, full-screen, swipeable feed of public pages
/// (PRD: Shuffle feed, Per-screen design), under tabs Popular, This week and
/// New (owner, 2026-12-15, option A). Only full pages show (server rule).
/// Follows the phone's light or dark mode like the rest of the app (owner, 2026-12-10).
struct DiscoverView: View {
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @Environment(\.modelContext) private var modelContext
    @Environment(\.topPages) private var topPages
    /// This week and New are left out while the backend doesn't have them yet.
    @State private var tabs: [DiscoverTab] = [.popular]
    @State private var tab: DiscoverTab = .popular
    @State private var model: FeedModel?
    @State private var week: RankedFeedModel?
    @State private var newest: RankedFeedModel?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                BindleColor.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    ScreenHeader("Discover") { HighlightOwnedButton() }
                    // Page search sits with the community (moved from the Search tab).
                    DiscoverSearchBar()
                        .padding(.horizontal, BindleSpacing.pageMargin)
                        .padding(.top, BindleSpacing.xs)
                    if tabs.count > 1 {
                        UnderlineTabs(options: tabs, selection: $tab, title: \.title, identifier: "discover.tab")
                            .padding(.horizontal, BindleSpacing.pageMargin)
                            .padding(.top, BindleSpacing.xs)
                    }
                    if let source = currentSource {
                        content(source)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: DiscoverSearchRoute.self) { _ in DiscoverSearchView() }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
            .navigationDestination(for: TopPagesRoute.self) { _ in TopPagesView() }
        }
        .onAppear {
            if model == nil {
                let context = modelContext
                model = FeedModel(discovery: discovery) { FeedInterests.current(context: context) }
                week = .week(topPages)
                newest = .new(topPages)
            }
            analytics.track(.feedViewed)
        }
        .task(id: TabLoad(tab: tab, ready: model != nil)) { await currentSource?.start() }
        .task {
            guard tabs == [.popular] else { return }
            async let hasWeek = topPages.isAvailable()
            async let hasNew = topPages.isNewAvailable()
            tabs = [.popular] + (await hasWeek ? [.week] : []) + (await hasNew ? [.new] : [])
        }
    }

    private struct TabLoad: Equatable {
        let tab: DiscoverTab
        let ready: Bool
    }

    private var currentSource: (any DiscoverFeedSource)? {
        switch tab {
        case .popular: return model
        case .week: return week
        case .new: return newest
        }
    }

    @ViewBuilder
    private func content(_ model: any DiscoverFeedSource) -> some View {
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
                title: emptyTitle,
                message: emptyMessage,
                actionTitle: "Refresh",
                actionKind: .selected
            ) {
                Task { await model.refresh() }
            }
        default:
            feed(model)
        }
    }

    private var emptyTitle: String {
        switch tab {
        case .popular: "No pages yet"
        case .week: "No saves this week"
        case .new: "No new pages yet"
        }
    }

    private var emptyMessage: String {
        switch tab {
        case .popular: "Published pages show up here once every pocket is filled."
        case .week: "Pages people save this week show up here."
        case .new: "Full pages show up here as people publish them."
        }
    }

    /// This week's line above each page: its rank, or that it's a pick.
    private func caption(for page: PublicPage, in model: any DiscoverFeedSource) -> String? {
        guard tab == .week, let ranked = model as? RankedFeedModel else { return nil }
        return ranked.weekCaption(for: page)
    }

    private func feed(_ model: any DiscoverFeedSource) -> some View {
        VStack(spacing: 0) {
            if tab == .week { TopPagesLink() }
            pager(model)
        }
    }

    private func pager(_ model: any DiscoverFeedSource) -> some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.pages) { page in
                        FeedItemView(page: page, caption: caption(for: page, in: model))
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
            // Stops on a page itself, not on multiples of the scroll view's height,
            // which could step over one.
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollIndicators(.hidden)
            .refreshable { await model.refresh() }
        }
        // The keyboard on the search screen must not resize the pages here,
        // or the feed comes back between two of them.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .clipped() // the next page must not show through below the tab bar
        .id(tab) // each tab starts at its own first page
        .accessibilityIdentifier("feed")
    }
}

/// One feed page, redesigned to the minimalist mock: creator row on top, the
/// page on a dark sheet, then like, save, share and "Copy to my binder".
/// Nothing covers the cards.
struct FeedItemView: View {
    let page: PublicPage
    /// This week's rank line, above the page's meta.
    var caption: String?
    @Environment(\.publicPageLook) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            Spacer(minLength: 0)
            header
            NavigationLink(value: page) {
                PublicPagePreview(grid: page.grid)
                    .padding(12)
                    .background(Rectangle().fill(BindleColor.surface))
            }
            .buttonStyle(.plain)
            // 2x2 and 3x3 pages are narrower than the screen when height is short.
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(page.title). Opens the page.")
            PageSocialActions(page: page, style: .feed)
            PublicPageMoneyLabel(grid: page.grid, showsOwned: false)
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
                if let caption {
                    Text(caption)
                        .font(BindleFont.meta.monospacedDigit())
                        .foregroundStyle(BindleColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("feed.rank")
                }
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

    /// Only while the viewer's cards are highlighted.
    @ViewBuilder
    private var ownedText: some View {
        if let owned = look.ownedLabel(page.grid) {
            Text("· \(owned)").foregroundStyle(BindleColor.secondaryInk)
        }
    }

    private var initial: String {
        String((page.creatorUsername ?? page.creatorLabel).prefix(1)).uppercased()
    }
}
