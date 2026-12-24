import SwiftData
import SwiftUI

/// A page to copy: one of yours, or a public one from Saved or Discover.
enum PageDesign: Hashable {
    case mine(Page)
    case shared(PublicPage)

    var title: String {
        switch self {
        case .mine(let page): page.title
        case .shared(let page): page.title
        }
    }

    var grid: PageGrid {
        switch self {
        case .mine(let page): page.grid
        case .shared(let page): page.grid
        }
    }
}

/// "Copy a page" on a blank page (Chris, 2026-12-23): choose from pages you made,
/// the ones you saved, or Discover. Tapping one previews it; "Use this page"
/// fills the blank page.
struct CopyPageSheet: View {
    enum Source: String, CaseIterable {
        case mine, saved, discover

        var title: String {
            switch self {
            case .mine: "My pages"
            case .saved: "Saved"
            case .discover: "Discover"
            }
        }
    }

    let page: Page
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Page.updatedAt, order: .reverse) private var pages: [Page]
    @State private var chosen: Source?
    @State private var browse: BrowseModel?
    @State private var saved: SavedItems?
    @Environment(\.discovery) private var discovery
    @Environment(\.modelContext) private var context

    var body: some View {
        let mine = pages.filter { $0.id != page.id && !$0.isSetPage && !$0.grid.cards.isEmpty }
        // Nothing of your own to copy yet: start where the designs are.
        let source = chosen ?? (mine.isEmpty ? .discover : .mine)
        NavigationStack {
            VStack(spacing: 0) {
                UnderlineTabs(
                    options: Source.allCases, selection: Binding(get: { source }, set: { chosen = $0 }),
                    title: \.title, identifier: "copyPage.source"
                )
                .padding(.horizontal, BindleSpacing.pageMargin)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Group {
                    switch source {
                    case .mine: MyPageDesigns(pages: mine)
                    case .saved: SavedPageDesigns(items: $saved)
                    case .discover:
                        if let browse { DiscoverPageDesigns(model: browse) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .background(BindleColor.background)
            .navigationTitle("Copy a page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
            .navigationDestination(for: PageDesign.self) { design in
                CopyPagePreview(design: design, page: page) { dismiss() }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if browse == nil {
                let context = context
                browse = BrowseModel(discovery: discovery) { FeedInterests.current(context: context) }
            }
        }
    }
}

/// Two columns of designs, each opening its preview.
private struct DesignGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let design: (Item) -> PageDesign
    var onShow: @MainActor (Item) async -> Void = { _ in }
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top),
                ],
                spacing: BindleSpacing.md
            ) {
                ForEach(items) { item in
                    NavigationLink(value: design(item)) { cell(item) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("copyPage.item.\(design(item).title)")
                        .task { await onShow(item) }
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.sm)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

private struct MyPageDesigns: View {
    let pages: [Page]
    @State private var text = ""

    var body: some View {
        if pages.isEmpty {
            EmptyStateView(title: "No pages to copy yet", message: "Pages you've put cards on show up here.")
        } else {
            let shown = pages.filter { PageGallery.matches($0.galleryItem, PageGallery.Filter(text: text)) }
            VStack(spacing: 0) {
                BindleSearchField(text: $text, prompt: "Search your pages by card")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                if shown.isEmpty {
                    EmptyStateView(title: "No matches", message: "None of your pages match \u{201C}\(text)\u{201D}.")
                } else {
                    DesignGrid(items: shown, design: PageDesign.mine, cell: { page in
                        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                            PagePreview(grid: page.grid)
                            Text(page.title)
                                .font(BindleFont.body(.semibold))
                                .foregroundStyle(BindleColor.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(page.galleryItem.placeLabel)
                                .font(BindleFont.meta)
                                .foregroundStyle(BindleColor.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    })
                }
            }
        }
    }
}

/// Pages saved from other collectors. Saving needs an account.
private struct SavedPageDesigns: View {
    @Binding var items: SavedItems?
    @Environment(AuthService.self) private var auth
    @Environment(\.social) private var social
    @State private var failed = false
    @State private var isSigningIn = false

    var body: some View {
        Group {
            if auth.session == nil {
                EmptyStateView(
                    title: "Your saved pages", message: "Sign in to copy a page you saved from Discover.",
                    actionTitle: "Sign in", actionKind: .selected
                ) { isSigningIn = true }
            } else if let pages = items?.pages, !pages.isEmpty {
                DesignGrid(items: pages, design: PageDesign.shared, cell: { PublicPageCell(page: $0) })
            } else if items != nil {
                EmptyStateView(title: "Nothing saved yet", message: "Tap Save on a page in Discover to keep it here.")
            } else if failed {
                EmptyStateView(
                    title: "Couldn't load Saved", message: "Check your connection and try again.",
                    actionTitle: "Try again", actionKind: .selected
                ) { Task { await load() } }
            } else {
                SkeletonPageGrid().padding(BindleSpacing.pageMargin)
            }
        }
        .task(id: auth.session?.userID) { await load() }
        .sheet(isPresented: $isSigningIn) {
            SignInPromptSheet(message: "Sign in to see your saved pages." + SignInPromptSheet.localDataNote)
        }
    }

    private func load() async {
        guard auth.session != nil else { return }
        failed = false
        do {
            items = try await social.savedItems()
        } catch {
            if !Task.isCancelled, items == nil { failed = true }
        }
    }
}

/// Discover's pages, with its search, sort and filters.
private struct DiscoverPageDesigns: View {
    @Bindable var model: BrowseModel

    var body: some View {
        VStack(spacing: 0) {
            BindleSearchField(text: $model.text, prompt: "Search by Pokémon")
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xs)
            BrowseBar(model: model)
            results.frame(maxHeight: .infinity, alignment: .top)
        }
        .task(id: model.request) { await model.run() }
    }

    @ViewBuilder
    private var results: some View {
        switch model.phase {
        case .loading:
            ScrollView { SkeletonPageGrid(count: 6).padding(BindleSpacing.pageMargin) }
                .scrollDisabled(true)
        case .failed(let offline):
            EmptyStateView(
                title: offline ? "You're offline" : "Pages didn't load",
                message: offline ? "Discover needs a connection. You can still copy your own pages." : "Try again in a moment.",
                actionTitle: "Retry", actionKind: .selected
            ) { Task { await model.refresh() } }
        case .ready where model.pages.isEmpty:
            EmptyStateView(
                title: "No pages found", message: "Try another Pokémon or fewer filters.",
                actionTitle: model.hasFilters ? "Clear filters" : nil, actionKind: .selected
            ) { model.clearFilters() }
        case .ready:
            DesignGrid(items: model.pages, design: PageDesign.shared) { page in
                await model.loadMoreIfNeeded(current: page)
            } cell: { page in
                PublicPageCell(page: page, savesLabel: model.sort.savesLabel(for: page))
            }
        }
    }
}
