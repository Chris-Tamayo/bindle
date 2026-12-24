import SwiftUI

/// Search result / profile cell: grid preview, then "@ash · 214 saves" and its price.
struct PublicPageCell: View {
    let page: PublicPage
    /// "12 saves this week", where the list ranks by it; else the page's total.
    var savesLabel: String?
    @Environment(\.publicPageLook) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            PublicPageTilePreview(grid: page.grid)
            // Title and creator wrap in a narrow cell, never clipped.
            Text(page.title)
                .font(BindleFont.body(.semibold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if page.isSeed {
                // With its star the label fills a narrow column, so saves go below.
                PicksLabel(text: page.creatorLabel, showsBadge: true)
                    .font(BindleFont.meta)
                metaLine(savesLabel ?? totalSaves)
            } else {
                metaLine("\(page.creatorLabel) · \(savesLabel ?? totalSaves)")
            }
            if page.isMixedLanguage {
                Text(page.languageLabel)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            // Two lines with the highlight on: "You own 3 of 9", "$19.18 to complete".
            if let owned = look.ownedLabel(page.grid) {
                Text(owned)
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PublicPageMoneyLabel(grid: page.grid, showsOwned: false)
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func metaLine(_ text: String) -> some View {
        Text(text)
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var totalSaves: String { "\(page.saveCount) save\(page.saveCount == 1 ? "" : "s")" }
}

/// Small metadata line: language mix and size. Tags stay saved but aren't shown (Chris, 2026-12-23).
struct PageMetaLine: View {
    let page: PublicPage

    var body: some View {
        let parts = [page.languageLabel, page.sizeLabel]
        Text(parts.filter { !$0.isEmpty }.joined(separator: " · "))
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A public page on its own screen.
struct PublicPageView: View {
    let page: PublicPage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                PublicPageCards(grid: page.grid)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    Text(page.title)
                        .font(BindleFont.largeTitle)
                        .tracking(BindleTracking.largeTitle)
                        .foregroundStyle(BindleColor.ink)
                    creatorLink
                    binderLink
                    if let source = page.sourceCreatorUsername {
                        Text("Inspired by @\(source)")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    PageMetaLine(page: page)
                    Text(page.countsLabel)
                        .font(BindleFont.meta.monospacedDigit())
                        .foregroundStyle(BindleColor.secondaryInk)
                    PublicPageMoneyLabel(grid: page.grid)
                        .font(BindleFont.meta.monospacedDigit())
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                PageSocialActions(page: page)
                ShareLink(item: shareText) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HighlightOwnedButton() }
                .plainToolbarItem()
            if !page.isSeed {
                ToolbarItem(placement: .primaryAction) {
                    SafetyMenu(creatorID: page.creatorId, creatorUsername: page.creatorUsername, pageID: page.id)
                }
                .plainToolbarItem()
            }
        }
    }

    @ViewBuilder
    private var creatorLink: some View {
        if let username = page.creatorUsername, !page.isSeed {
            NavigationLink(value: CreatorRoute(username: username)) {
                Text("@\(username)").font(BindleFont.body)
            }
        } else {
            PicksLabel(text: page.creatorLabel, showsBadge: page.isSeed)
                .font(BindleFont.body)
        }
    }

    /// The creator's binder this page sits in, showing its public pages.
    @ViewBuilder
    private var binderLink: some View {
        if let binderID = page.binderId {
            NavigationLink(value: PublicBinderRoute(id: binderID)) {
                Label("See the binder", systemImage: "books.vertical")
                    .font(BindleFont.body)
            }
            .accessibilityIdentifier("publicPage.binder")
        }
    }

    private var shareText: String {
        let cards = page.grid.cards.map(\.name).joined(separator: ", ")
        return "\(page.title) by \(page.creatorLabel) on \(AppBrand.name): \(cards)"
    }
}

struct CreatorRoute: Hashable {
    let username: String
}

/// Public profile tabs: the creator's public binders and public pages.
enum CreatorSegment: String, CaseIterable, Identifiable {
    case binders, pages

    var id: String { rawValue }
    var title: String {
        switch self {
        case .binders: "Binders"
        case .pages: "Pages"
        }
    }
}

/// Creator profile: totals, then their public binders and public pages; no
/// followers (PRD). Matches what your own Profile shows of you.
struct CreatorProfileView: View {
    let username: String
    @Environment(\.discovery) private var discovery
    @State private var profile: CreatorProfile?
    @State private var pages: CreatorPagesModel?
    @State private var binders: [PublicBinder] = []
    @State private var segment: CreatorSegment = .pages
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                if let profile {
                    HStack(spacing: BindleSpacing.lg) {
                        stat(profile.savesReceived, "saves")
                        stat(profile.likesReceived, "likes")
                        stat(profile.pageCount, "pages")
                    }
                    if let best = profile.bestPageTitle {
                        Text("Most saved: \(best)")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    Text("Joined \(profile.joinedAt.formatted(.dateTime.month(.wide).year()))")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    UnderlineTabs(options: CreatorSegment.allCases, selection: $segment, title: \.title,
                                  identifier: "creator.segment")
                    switch segment {
                    case .pages:
                        LazyVGrid(columns: PublicPageTilePreview.columns,
                                  spacing: BindleSpacing.md) {
                            ForEach(pages?.list.pages ?? []) { page in
                                NavigationLink(value: page) { PublicPageCell(page: page) }
                                    .buttonStyle(.plain)
                                    .task { await pages?.loadMoreIfNeeded(current: page) }
                            }
                        }
                    case .binders:
                        if binders.isEmpty {
                            Text("No public binders yet.")
                                .font(BindleFont.body)
                                .foregroundStyle(BindleColor.secondaryInk)
                        }
                        LazyVStack(alignment: .leading, spacing: BindleSpacing.sm) {
                            ForEach(binders) { binder in
                                NavigationLink(value: PublicBinderRoute(id: binder.id)) { PublicBinderRow(binder: binder) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("creator.binder.\(binder.title)")
                            }
                        }
                    }
                } else if failed {
                    EmptyStateView(title: "Profile unavailable", message: "This collector's profile can't be shown.")
                } else {
                    VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                        SkeletonBlock(width: 140, height: 14)
                        SkeletonPageGrid()
                    }
                }
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationTitle("@\(username)")
        .plainBackButton()
        .toolbar {
            if let profile {
                ToolbarItem(placement: .primaryAction) {
                    SafetyMenu(creatorID: profile.id, creatorUsername: profile.username)
                }
                .plainToolbarItem()
            }
        }
        .task {
            do {
                profile = try await discovery.creator(username: username)
                if let profile {
                    let model = pages ?? CreatorPagesModel(discovery: discovery, creator: profile.id)
                    pages = model
                    try await model.start()
                    binders = (try? await discovery.binders(byCreator: profile.id)) ?? []
                } else {
                    failed = true
                }
            } catch {
                failed = true
            }
        }
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading) {
            Text("\(value)").font(BindleFont.title.monospacedDigit()).foregroundStyle(BindleColor.ink)
            Text(label).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
        }
    }
}
