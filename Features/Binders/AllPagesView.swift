import SwiftData
import SwiftUI

/// Binders tab › Pages (PRD v1.4 N): every page you have, across all
/// binders plus drafts, in one grid. Tap to open in the builder; the menu
/// duplicates, adds to or moves between binders, and deletes.
struct AllPagesView: View {
    /// From the Binders tab's search bar, shared with the Binders segment.
    var searchText = ""
    let open: (Page) -> Void

    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var pro
    @Query(sort: \Page.updatedAt, order: .reverse) private var pages: [Page]
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]

    @AppStorage("pages.sort") private var sort: PageGallery.Sort = .recent
    @AppStorage("pages.kind") private var kind: PageKindFilter = .created
    @State private var filter = PageGallery.Filter()
    @State private var deleting: Page?
    @State private var showPaywall = false
    @State private var isCreatingPage = false

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Three across; one at accessibility text sizes, where a third of the
    /// width cuts the page name and "1/9 · Binder" to a few letters.
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top),
            count: typeSize.isAccessibilitySize ? 1 : 3
        )
    }

    /// Only when you have pages of both kinds; otherwise every page shows.
    private var showsKinds: Bool {
        PageKindFilter.isNeeded(hasCreated: pages.contains { !$0.isSetPage }, hasSetPages: pages.contains(where: \.isSetPage))
    }

    /// The chips' filter plus the shared search text.
    private var activeFilter: PageGallery.Filter {
        var active = filter
        active.kind = showsKinds ? kind : .all
        active.text = searchText
        return active
    }

    var body: some View {
        let items = pages.map(\.galleryItem)
        let shown = PageGallery.apply(items, filter: activeFilter, sort: sort)
        let byID = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
        Group {
            if pages.isEmpty {
                EmptyStateView(
                    title: "No pages yet",
                    message: "Pages from all your binders show up here, plus drafts that aren't in a binder yet.",
                    actionTitle: "New blank page"
                ) { newDraft() }
            } else {
                ScrollView {
                    if !pro.isPro, searchText.isEmpty {
                        PageUsageView(count: access.ownPageCount)
                            .padding(.horizontal, BindleSpacing.pageMargin)
                            .padding(.top, BindleSpacing.sm)
                    }
                    if showsKinds {
                        OptionBoxes(options: PageKindFilter.allCases, selection: $kind, title: \.title, identifier: "pages.kind")
                            .padding(.horizontal, BindleSpacing.pageMargin)
                            .padding(.top, BindleSpacing.sm)
                    }
                    filterBar(items.filter { activeFilter.kind.includes(isSetPage: $0.isSetPage) })
                    if shown.isEmpty {
                        Text("No pages match.")
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .padding(.top, BindleSpacing.xl)
                    }
                    LazyVGrid(columns: columns, spacing: BindleSpacing.md) {
                        ForEach(shown) { item in
                            if let page = byID[item.id] { cell(item, page: page) }
                        }
                    }
                    .padding(.horizontal, BindleSpacing.md)
                    .padding(.bottom, BindleSpacing.lg)
                }
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
        .confirmSheet(item: $deleting) { page in
            ConfirmPrompt(
                title: "Delete \u{201C}\(page.title)\u{201D}?",
                message: "This can't be undone.",
                actions: [ConfirmAction("Delete page") { BinderStore(context: context).delete(page) }]
            )
        }
        .sheet(isPresented: $isCreatingPage) { NewPageSheet { open($0) } }
    }

    private var access: BinderAccess { BinderAccess(pages: pages, isPro: pro.isPro) }

    /// A standalone page asks for its size up front; it can change later.
    func newDraft() {
        if allowed(access.canAddPages()) { isCreatingPage = true }
    }

    private func filterBar(_ items: [PageGallery.Item]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BindleSpacing.xs) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(PageGallery.Sort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label(sort.title, systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()
                .accessibilityIdentifier("pages.sort")
                chip("EN", selected: filter.language == .en) { filter.language = filter.language == .en ? nil : .en }
                chip("JP", selected: filter.language == .ja) { filter.language = filter.language == .ja ? nil : .ja }
                Menu {
                    Button("All sets") { filter.setName = nil }
                    ForEach(PageGallery.setNames(items), id: \.self) { name in
                        Button(name) { filter.setName = name }
                    }
                } label: {
                    // A Label, like Sort: iOS 18 gives a Menu's bare Text label a one-line, tight-height box that can clip.
                    Label(filter.setName ?? "Set", systemImage: "square.stack")
                }
                .buttonStyle(PillButtonStyle(kind: filter.setName == nil ? .secondary : .selected, compact: true))
                // Full label in the scrolling row, never clipped.
                .fixedSize()
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: selected ? .selected : .secondary, compact: true))
            // Full label in the scrolling row, never clipped.
            .fixedSize()
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func cell(_ item: PageGallery.Item, page: Page) -> some View {
        let progress = item.grid.progress
        return Button { open(page) } label: {
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                PagePreview(grid: item.grid)
                    .overlay(alignment: .topTrailing) {
                        if progress.isComplete && progress.filled == progress.capacity {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(BindleColor.background, BindleColor.ink)
                                .background(Circle().fill(BindleColor.background))
                                .padding(4)
                        }
                    }
                Text(item.title)
                    .font(.inter(.caption, .semibold))
                    .foregroundStyle(BindleColor.ink)
                    .lineLimit(1)
                Text("\(progress.owned)/\(progress.capacity) · \(item.placeLabel)")
                    .font(.inter(.caption2))
                    .foregroundStyle(BindleColor.secondaryInk)
                    .lineLimit(1)
                if let languages = item.mixedLanguageLabel {
                    Text(languages)
                        .font(.inter(.caption2))
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(progress.owned) of \(progress.capacity) owned, \(item.placeLabel)"
            + (item.mixedLanguageLabel.map { ", \($0)" } ?? ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("pages.item.\(item.title)")
        .contextMenu { menu(page) }
    }

    @ViewBuilder
    private func menu(_ page: Page) -> some View {
        let store = BinderStore(context: context)
        Button("Duplicate", systemImage: "plus.square.on.square") {
            guard allowed(access.canAddPages()) else { return }
            store.duplicate(page)
        }
        let others = AddToPageRules.binders(binders).filter { $0.id != page.binder?.id }
        if !others.isEmpty {
            Menu(page.binder == nil ? "Add to binder" : "Move to binder", systemImage: "folder") {
                ForEach(others) { binder in
                    Button(binder.title) {
                        if allowed(access.canMove(page)) { store.move(page, to: binder) }
                    }
                }
            }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
    }

    /// The free plan holds 20 pages; past that, show the paywall instead.
    private func allowed(_ fits: Bool) -> Bool {
        if !fits { showPaywall = true }
        return fits
    }
}

extension Page {
    var galleryItem: PageGallery.Item {
        PageGallery.Item(
            id: id, title: title, binderTitle: binder?.title,
            binderOrder: binder?.sortOrder ?? 0, pageOrder: sortOrder,
            grid: grid, updatedAt: updatedAt, isSetPage: isSetPage
        )
    }
}
