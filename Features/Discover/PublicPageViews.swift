import SwiftUI

/// Search result / profile cell: grid preview, then "214 saves · 6/9 owned".
struct PublicPageCell: View {
    let page: PublicPage

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            PagePreview(grid: page.grid)
            // Title and creator wrap in a narrow cell, never clipped.
            Text(page.title)
                .font(BindleFont.body(.semibold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(page.creatorLabel) · \(page.saveCount) save\(page.saveCount == 1 ? "" : "s")")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            PageMoneyLabel(grid: page.grid)
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small metadata line: language mix, size, tags.
struct PageMetaLine: View {
    let page: PublicPage

    var body: some View {
        let parts = [page.languageLabel, page.sizeLabel] + page.tags.prefix(3).map { "#\($0)" }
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
                PagePreview(grid: page.grid)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    Text(page.title)
                        .font(BindleFont.largeTitle)
                        .tracking(BindleTracking.largeTitle)
                        .foregroundStyle(BindleColor.ink)
                    creatorLink
                    if let source = page.sourceCreatorUsername {
                        Text("Inspired by @\(source)")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    PageMetaLine(page: page)
                    Text(page.countsLabel)
                        .font(BindleFont.meta.monospacedDigit())
                        .foregroundStyle(BindleColor.secondaryInk)
                    PageMoneyLabel(grid: page.grid)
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
            Text(page.creatorLabel)
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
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

/// Creator profile: grid of published pages, two small totals, no followers (PRD).
struct CreatorProfileView: View {
    let username: String
    @Environment(\.discovery) private var discovery
    @State private var profile: CreatorProfile?
    @State private var pages: [PublicPage] = []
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
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())],
                              spacing: BindleSpacing.md) {
                        ForEach(pages) { page in
                            NavigationLink(value: page) { PublicPageCell(page: page) }
                                .buttonStyle(.plain)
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
                if let profile { pages = try await discovery.pages(byCreator: profile.id) } else { failed = true }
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
