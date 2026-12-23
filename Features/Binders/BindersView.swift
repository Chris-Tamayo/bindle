import SwiftData
import SwiftUI

/// Binders tab segments (PRD v1.4 N): binders for the collector, a flat
/// gallery of every page for the designer, every card you own (like the
/// Wishlist's all-cards list), and what you saved from other collectors,
/// apart from your own binders (owner, 2026-12-23). No sixth tab.
enum BindersSegment: String, CaseIterable, Identifiable {
    case binders, pages, owned, saved

    var id: String { rawValue }
    var title: String {
        switch self {
        case .binders: "Binders"
        case .pages: "Pages"
        case .owned: "Owned"
        case .saved: "Saved"
        }
    }

    var searchPrompt: String {
        switch self {
        case .binders: "Search binders by card"
        case .pages: "Search your pages by card"
        case .owned: "Search owned cards"
        case .saved: "Search saved pages and binders"
        }
    }
}

/// The Binders tab: a simple list of binders with progress. No shelf, cover
/// or spine metaphor (PRD: Per-screen design).
struct BindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]

    @State private var isCreating = false
    @State private var isCreatingPage = false
    @State private var renaming: Binder?
    @State private var deleting: Binder?
    @State private var path = NavigationPath()
    @State private var isCreatingCompleteSet = false
    @State private var isCreatingCustomSet = false
    /// The paywall, and why it's showing.
    @State private var paywall: PaywallView.Reason?
    @State private var segment: BindersSegment = .binders
    /// One search bar for both segments, so it doesn't come and go on switch.
    @State private var searchText = ""
    @State private var editMode: EditMode = .inactive
    @Query private var pages: [Page]
    @Query(sort: \BinderFolder.sortOrder) private var folders: [BinderFolder]
    /// Naming a new folder; the binder to put in it, when made from a binder's menu.
    @State private var isNamingFolder = false
    @State private var folderFor: Binder?
    @State private var renamingFolder: BinderFolder?
    @State private var deletingFolder: BinderFolder?

    private var access: BinderAccess { BinderAccess(pages: pages, isPro: pro.isPro) }

    private var store: BinderStore { BinderStore(context: context) }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader("Binders") { headerActions }
                BindleSearchField(
                    text: $searchText,
                    prompt: segment.searchPrompt
                )
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xs)
                UnderlineTabs(options: BindersSegment.allCases, selection: $segment, title: \.title, identifier: "binders.segment")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
                switch segment {
                case .binders:
                    if binders.isEmpty { emptyState } else { list }
                case .pages:
                    AllPagesView(searchText: searchText) { path.append($0) }
                case .owned:
                    OwnedCardsView(searchText: searchText)
                case .saved:
                    SavedItemsView(searchText: searchText)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(BindleColor.background)
            .environment(\.editMode, $editMode)
            .rootScreen(title: "Binders")
            .navigationDestination(for: Binder.self) { BinderDetailView(binder: $0) }
            .navigationDestination(for: Page.self) { PageBuilderView(page: $0) }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .onChange(of: segment) { _, _ in editMode = .inactive }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $isCreatingCustomSet) {
                CustomMasterSetSheet { binder in
                    analytics.track(.completeSetCreated, ["cards": "\(binder.completeSetCardCount ?? 0)", "custom": "true"])
                    path.append(binder)
                }
            }
            .sheet(isPresented: $isCreatingCompleteSet) {
                CompleteSetSheet { binder in
                    analytics.track(.completeSetCreated, ["cards": "\(binder.completeSetCardCount ?? 0)"])
                    path.append(binder)
                }
            }
            .sheet(isPresented: $isCreatingPage) { NewPageSheet { path.append($0) } }
            .sheet(isPresented: $isCreating) {
                NewBinderSheet { title, layout in create(title: title, layout: layout) }
            }
            .nameSheet(item: $renaming) { binder in
                NamePrompt(title: "Rename binder", placeholder: "Title", current: binder.title) { store.rename(binder, to: $0) }
            }
            .confirmSheet(item: $deleting) { binder in
                ConfirmPrompt(
                    title: "Delete \u{201C}\(binder.title)\u{201D}?",
                    message: "All pages in this binder will be deleted. This can't be undone.",
                    actions: [
                        ConfirmAction("Delete binder and \(binder.pages.count) page\(binder.pages.count == 1 ? "" : "s")") {
                            store.delete(binder)
                        }
                    ]
                )
            }
            .modifier(FolderDialogs(
                isNaming: $isNamingFolder, renaming: $renamingFolder, deleting: $deletingFolder,
                create: createFolder
            ))
        }
    }

    /// The header's actions, on the title's row (owner: never above the title).
    @ViewBuilder
    private var headerActions: some View {
        if segment == .owned || segment == .saved {
            EmptyView()
        } else if segment == .pages {
            HeaderIconButton("New blank page", systemImage: "doc.badge.plus") { startPage() }
            .accessibilityIdentifier("pages.new")
        } else {
            if !binders.isEmpty {
                HeaderTextButton(title: editMode.isEditing ? "Done" : "Edit") {
                    withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                }
                .accessibilityIdentifier("binders.edit")
            }
            // One "+" for both kinds of binder (owner, 2026-12-12).
            Menu {
                Button("Blank binder", systemImage: "plus.square") { startCreate() }
                    .accessibilityIdentifier("binders.new.blank")
                Button("Master set binder", systemImage: "square.stack.3d.up") { startMasterSet() }
                    .accessibilityIdentifier("binders.new.masterSet")
                Button("Custom master set", systemImage: "sparkles.rectangle.stack") { startCustomSet() }
                    .accessibilityIdentifier("binders.new.customSet")
                // Folders only matter with many binders, so they're for Pro (PRD v1.4 K6).
                if access.isPro {
                    Divider()
                    Button("New folder", systemImage: "folder.badge.plus") { startFolder(for: nil) }
                        .accessibilityIdentifier("binders.new.folder")
                }
            } label: {
                HeaderIcon(systemImage: "plus")
            }
            .accessibilityLabel("New binder")
            .accessibilityIdentifier("binders.new")
        }
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "Start your first binder",
            message: "Plan a 4, 9 or 12-pocket page, or start from a whole set in order. No account needed.",
            actionTitle: "Blank binder",
            secondaryTitle: "Master set binder",
            secondaryAction: { startMasterSet() },
            action: { startCreate() }
        )
    }

    private func startMasterSet() {
        if access.canStartMasterSet { isCreatingCompleteSet = true } else { paywall = .masterSets }
    }

    /// Custom master sets are Pro (PRD v1.4 B).
    private func startCustomSet() {
        if access.isPro { isCreatingCustomSet = true } else { paywall = .customMasterSet }
    }

    /// A new binder starts with a page, so it needs room for one.
    private func startCreate() {
        if access.canAddPages() { isCreating = true } else { paywall = .pages }
    }

    private func startPage() {
        if access.canAddPages() { isCreatingPage = true } else { paywall = .pages }
    }

    private func create(title: String, layout: PageLayout) {
        let binder = store.createBinder(title: title, layout: layout)
        let page = store.addPage(to: binder)
        analytics.track(.binderCreated, ["count": "\(binders.count)"])
        analytics.track(.pageCreated)
        path.append(binder)
        path.append(page)
    }
}

/// The binder list, with folders (PRD v1.4 K6).
extension BindersView {
    private var list: some View {
        let matches = Dictionary(uniqueKeysWithValues: binders.compactMap { binder in
            BinderSearch.match(searchText, title: binder.title, cards: binder.orderedPages.flatMap(\.grid.cards))
                .map { (binder.id, (binder, $0)) }
        })
        let isSearching = !searchText.isEmpty
        let layout = BinderFolderLayout.layout(
            folderIDs: folders.map(\.id),
            binders: binders.filter { matches[$0.id] != nil }.map { (id: $0.id, folderID: $0.folder?.id) },
            isSearching: isSearching
        )
        let byID = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })
        return List {
            if !access.isPro, !isSearching {
                PageUsageView(count: access.ownPageCount)
                    .bindleRow()
                    .listRowSeparator(.hidden)
            }
            if matches.isEmpty {
                Text("No binders match.")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .bindleRow()
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("binders.noMatches")
            }
            ForEach(layout.folders, id: \.id) { entry in
                if let folder = byID[entry.id] {
                    folderSection(folder, rows: entry.binderIDs.compactMap { matches[$0] }, isSearching: isSearching)
                }
            }
            looseBinders(layout.loose.compactMap { matches[$0] }, isSearching: isSearching)
        }
        .bindleList()
    }

    /// Binders in no folder: your own, then master sets, under headers. With
    /// only one kind, a plain list (owner, 2026-12-23).
    @ViewBuilder
    private func looseBinders(_ rows: [(Binder, BinderSearch.Match)], isSearching: Bool) -> some View {
        let own = rows.filter { !$0.0.isMasterSetBinder }
        let sets = rows.filter { $0.0.isMasterSetBinder }
        if own.isEmpty || sets.isEmpty {
            movableRows(rows, isSearching: isSearching)
        } else {
            Section { movableRows(own, isSearching: isSearching) } header: { ListSectionLabel("Binders") }
            Section { movableRows(sets, isSearching: isSearching) } header: { ListSectionLabel("Master sets") }
        }
    }

    private func movableRows(_ rows: [(Binder, BinderSearch.Match)], isSearching: Bool) -> some View {
        ForEach(rows, id: \.0.id) { binder, match in binderRow(binder, match: match) }
            .onMove(perform: isSearching ? nil : { store.reorder(rows.map(\.0), from: $0, to: $1) })
            // Edit mode's delete control asks first, like every other delete.
            .onDelete { askToDelete(rows.map(\.0), at: $0) }
    }

    /// A folder's header, then its binders unless it's collapsed. While
    /// searching, every folder with a match is open.
    @ViewBuilder
    private func folderSection(_ folder: BinderFolder, rows: [(Binder, BinderSearch.Match)], isSearching: Bool) -> some View {
        let isOpen = isSearching || !folder.isCollapsed
        FolderHeaderRow(folder: folder, count: rows.count, isOpen: isOpen, canCollapse: !isSearching) {
            withAnimation { store.setCollapsed(folder, isOpen) }
        } rename: {
            renamingFolder = folder
        } delete: {
            deletingFolder = folder
        }
        if isOpen {
            if rows.isEmpty {
                Text("Empty. Move a binder here from its menu: touch and hold it.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .padding(.leading, BindleSpacing.md)
                    .bindleRow()
                    .accessibilityIdentifier("folder.empty.\(folder.name)")
            }
            ForEach(rows, id: \.0.id) { binder, match in
                binderRow(binder, match: match).padding(.leading, BindleSpacing.md)
            }
            .onMove(perform: isSearching ? nil : { store.reorder(rows.map(\.0), from: $0, to: $1) })
            .onDelete { askToDelete(rows.map(\.0), at: $0) }
        }
    }

    private func askToDelete(_ binders: [Binder], at offsets: IndexSet) {
        if let index = offsets.first, binders.indices.contains(index) { deleting = binders[index] }
    }

    private func binderRow(_ binder: Binder, match: BinderSearch.Match) -> some View {
        NavigationLink(value: binder) {
            BinderRow(binder: binder, matchSummary: match.summary)
        }
        .bindleRow()
        .accessibilityValue(binder.cover.map { "\($0.title) cover" } ?? "")
        .accessibilityIdentifier("binders.row.\(binder.title)")
        .contextMenu {
            Button("Rename", systemImage: "pencil") {
                renaming = binder
            }
            if !folders.isEmpty || access.isPro {
                MoveToFolderMenu(
                    binder: binder, folders: folders, canCreate: access.isPro,
                    move: { store.move(binder, to: $0) }, newFolder: { startFolder(for: binder) }
                )
            }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = binder }
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = binder }
        }
    }

    private func startFolder(for binder: Binder?) {
        folderFor = binder
        isNamingFolder = true
    }

    private func createFolder(named name: String) {
        let folder = store.createFolder(named: name)
        if let folderFor { store.move(folderFor, to: folder) }
        folderFor = nil
    }
}

#Preview {
    BindersView()
        .modelContainer(
            for: [Binder.self, Page.self, SyncTombstone.self, WishlistItem.self, OwnedCopies.self, BinderFolder.self],
            inMemory: true
        )
        .environment(ProStore(backend: FakePurchaseBackend()))
}
