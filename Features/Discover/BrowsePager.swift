import SwiftUI

/// Opens the large view at a page in Discover's results.
struct BrowsePageRoute: Hashable {
    let id: UUID
}

/// The large view: one page a screen, swiping up to the next in the same
/// results as the grid it was opened from.
struct BrowsePager: View {
    let model: BrowseModel
    @State private var current: UUID?
    @Environment(\.analytics) private var analytics

    init(model: BrowseModel, start: UUID) {
        self.model = model
        _current = State(initialValue: start)
    }

    private var page: PublicPage? { model.pages.first { $0.id == current } }

    var body: some View {
        GeometryReader { proxy in
            // During the push the view is first laid out without the bars, then
            // shrinks. A scroll view made at the first height keeps its offset
            // and shows an earlier page than the one tapped.
            if proxy.safeAreaInsets.top > 0 {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(model.pages) { page in
                            BrowsePageItem(page: page, savesLabel: model.sort.savesLabel(for: page))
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
                .scrollPosition(id: $current, anchor: .top)
                .scrollIndicators(.hidden)
                // Another height starts over at the same page.
                .id(proxy.size.height)
            }
        }
        // The keyboard from Discover's search must not resize the pages here,
        // or they stop between two of them.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .clipped() // the next page must not show through below the tab bar
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .toolbar {
            // The Owned filter already highlights them.
            if !model.ownedOnly {
                ToolbarItem(placement: .primaryAction) { HighlightOwnedButton() }
                    .plainToolbarItem()
            }
            if let page, !page.isSeed {
                ToolbarItem(placement: .primaryAction) {
                    SafetyMenu(creatorID: page.creatorId, creatorUsername: page.creatorUsername, pageID: page.id)
                        .id(page.id)
                }
                .plainToolbarItem()
            }
        }
        .accessibilityIdentifier("feed")
    }
}

/// One large page: its title and creator, the page with tappable cards, then
/// like, save, share and "Add to my binder". Nothing covers the cards.
struct BrowsePageItem: View {
    let page: PublicPage
    /// "12 saves this week", where the results are ranked by it.
    var savesLabel: String?
    @Environment(\.publicPageLook) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            Spacer(minLength: 0)
            header
            PublicPageCards(grid: page.grid)
                .padding(12)
                .background(Rectangle().fill(BindleColor.surface))
                // 2x2 and 3x3 pages are narrower than the screen when height is short.
                .frame(maxWidth: .infinity)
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
        VStack(alignment: .leading, spacing: 2) {
            Text(page.title)
                .font(BindleFont.title)
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // Side by side when it fits, stacked at large text sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { creator; details(separator: "· ") }
                VStack(alignment: .leading, spacing: 1) { creator; details(separator: "") }
            }
            .font(BindleFont.meta)
            if let binderID = page.binderId {
                NavigationLink(value: PublicBinderRoute(id: binderID)) {
                    Label("See the binder", systemImage: "books.vertical").font(BindleFont.meta)
                }
                .accessibilityIdentifier("publicPage.binder")
            }
            if let source = page.sourceCreatorUsername { line("Inspired by @\(source)") }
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var creator: some View {
        if let username = page.creatorUsername, !page.isSeed {
            NavigationLink(value: CreatorRoute(username: username)) {
                Text("@\(username)").foregroundStyle(BindleColor.ink)
            }
        } else {
            PicksLabel(text: page.creatorLabel, showsBadge: page.isSeed)
        }
    }

    /// "EN · 9-pocket · 12 saves this week · You own 3 of 9"
    private func details(separator: String) -> some View {
        let parts = [page.languageLabel, page.sizeLabel, savesLabel, look.ownedLabel(page.grid)]
        return Text(separator + parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            .foregroundStyle(BindleColor.secondaryInk)
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
}
