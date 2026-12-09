import SwiftUI

/// Discover tab: a vertical, full-screen, swipeable feed of public pages
/// (PRD: Shuffle feed, Per-screen design). Dark-first so card art pops.
struct DiscoverView: View {
    @Environment(\.discovery) private var discovery
    @Environment(\.analytics) private var analytics
    @State private var model: FeedModel?

    var body: some View {
        NavigationStack {
            ZStack {
                BindleColor.background.ignoresSafeArea()
                if let model { content(model) }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
        }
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
            ProgressView()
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
        .accessibilityIdentifier("feed")
    }
}

/// One feed page: the page fills the screen, title and creator small at the
/// top, actions on the right edge, one pill at the bottom. Nothing covers cards.
struct FeedItemView: View {
    let page: PublicPage

    var body: some View {
        VStack(spacing: BindleSpacing.sm) {
            header
            HStack(alignment: .bottom, spacing: BindleSpacing.sm) {
                NavigationLink(value: page) {
                    PagePreview(grid: page.grid)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(page.title), \(page.progress.label). Opens the page.")
                actions
            }
            .frame(maxHeight: .infinity)
            PageMoneyLabel(grid: page.grid)
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .padding(.horizontal, BindleSpacing.sm)
                .padding(.vertical, BindleSpacing.xs)
                .background(Capsule().fill(BindleColor.surface))
                .overlay(Capsule().strokeBorder(BindleColor.hairline))
        }
        .padding(.horizontal, BindleSpacing.sm)
        .padding(.vertical, BindleSpacing.md)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(page.title)
                .font(BindleFont.body.weight(.semibold))
                .foregroundStyle(BindleColor.ink)
            // Stacked, not side by side, so nothing truncates at larger text sizes.
            VStack(alignment: .leading, spacing: 2) {
                if let username = page.creatorUsername, !page.isSeed {
                    NavigationLink(value: CreatorRoute(username: username)) {
                        Text("@\(username)").font(BindleFont.meta)
                    }
                } else {
                    Text(page.creatorLabel).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                }
                PageMetaLine(page: page)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        VStack(spacing: BindleSpacing.md) {
            PageSocialActions(page: page, style: .feed)
            ShareLink(item: "\(page.title) by \(page.creatorLabel) on \(AppBrand.name)") {
                Image(systemName: "square.and.arrow.up")
                    .font(.title3)
                    .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
            }
            .accessibilityLabel("Share page")
        }
        .foregroundStyle(BindleColor.ink)
    }
}
