import SwiftUI

/// Discover tab: a vertical, full-screen, swipeable feed of public pages
/// (PRD: Shuffle feed, Per-screen design). Dark-first so card art pops.
struct DiscoverView: View {
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @State private var model: FeedModel?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                BindleColor.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Page search sits with the community (moved from the Search tab).
                    DiscoverSearchBar()
                        .padding(.horizontal, BindleSpacing.md)
                        .padding(.top, BindleSpacing.xs)
                    if let model {
                        content(model)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // Dark-first feed so card art pops (redesign); pushed screens follow the system.
            .environment(\.colorScheme, .dark)
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: DiscoverSearchRoute.self) { _ in DiscoverSearchView() }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
        }
        // Dark tab bar only over the feed itself; pushed screens get the normal one back.
        .toolbarColorScheme(path.isEmpty ? .dark : nil, for: .tabBar)
        .toolbarBackground(path.isEmpty ? .visible : .automatic, for: .tabBar)
        .onAppear {
            if model == nil { model = FeedModel(discovery: discovery) }
            analytics.track(.feedViewed)
        }
        .task(id: model == nil) { await model?.start() }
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
                actionTitle: "Retry"
            ) {
                Task { await model.refresh() }
            }
        case .ready where model.pages.isEmpty:
            EmptyStateView(
                title: "No pages yet",
                message: "Published pages will show up here.",
                actionTitle: "Refresh"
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
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(BindleColor.surface))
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
