import SwiftData
import SwiftUI

/// Binders tab segments (PRD v1.4 N): binders for the collector, a flat
/// gallery of every page for the designer, and every card you own (like the
/// Wishlist's all-cards list). No sixth tab.
enum BindersSegment: String, CaseIterable, Identifiable {
    case binders, pages, owned

    var id: String { rawValue }
    var title: String {
        switch self {
        case .binders: "Binders"
        case .pages: "Pages"
        case .owned: "Owned"
        }
    }

    var searchPrompt: String {
        switch self {
        case .binders: "Search binders by card"
        case .pages: "Search your pages by card"
        case .owned: "Search owned cards"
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
    @State private var draftTitle = ""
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

    private var access: BinderAccess { BinderAccess(binders: binders, isPro: pro.isPro) }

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
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(BindleColor.background)
            .environment(\.editMode, $editMode)
            .rootScreen(title: "Binders")
            .navigationDestination(for: Binder.self) { BinderDetailView(binder: $0) }
            .navigationDestination(for: Page.self) { PageBuilderView(page: $0) }
            .navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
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
            .alert("New binder", isPresented: $isCreating) {
                TextField("Title", text: $draftTitle)
                    .accessibilityIdentifier("binders.titleField")
                Button("Create") { create() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename binder", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Title", text: $draftTitle)
                Button("Save") {
                    if let renaming { store.rename(renaming, to: draftTitle) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Delete \u{201C}\(deleting?.title ?? "")\u{201D}?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { binder in
                Button("Delete binder and \(binder.pages.count) page\(binder.pages.count == 1 ? "" : "s")", role: .destructive) {
                    store.delete(binder)
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("All pages in this binder will be deleted. This can't be undone.")
            }
        }
    }

    /// The header's actions, on the title's row (owner: never above the title).
    @ViewBuilder
    private var headerActions: some View {
        if segment == .owned {
            EmptyView()
        } else if segment == .pages {
            HeaderIconButton("New blank page", systemImage: "doc.badge.plus") {
                path.append(store.createDraftPage())
                analytics.track(.pageCreated, ["draft": "true"])
            }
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

    private var list: some View {
        let matches = binders.compactMap { binder in
            BinderSearch.match(searchText, title: binder.title, cards: binder.orderedPages.flatMap(\.grid.cards))
                .map { (binder, $0) }
        }
        return List {
            if !access.isPro, searchText.isEmpty {
                BinderUsageView(count: binders.count)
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
            ForEach(matches, id: \.0.id) { binder, match in
                NavigationLink(value: binder) {
                    BinderRow(binder: binder, isReadOnly: access.isReadOnly(binder), matchSummary: match.summary)
                }
                .bindleRow()
                .accessibilityValue(binder.cover.map { "\($0.title) cover" } ?? "")
                .accessibilityIdentifier("binders.row.\(binder.title)")
                .contextMenu {
                    Button("Rename", systemImage: "pencil") {
                        draftTitle = binder.title
                        renaming = binder
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = binder }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = binder }
                }
            }
            .onMove(perform: moveAction)
        }
        .bindleList()
    }

    /// Reordering a filtered list would move binders the user can't see.
    private var moveAction: ((IndexSet, Int) -> Void)? {
        guard searchText.isEmpty else { return nil }
        return { source, destination in store.reorder(binders, from: source, to: destination) }
    }

    private func startMasterSet() {
        if access.canCreate { isCreatingCompleteSet = true } else { paywall = .binders }
    }

    /// Custom master sets are Pro (PRD v1.4 B).
    private func startCustomSet() {
        if !access.isPro {
            paywall = .customMasterSet
        } else if access.canCreate {
            isCreatingCustomSet = true
        } else {
            paywall = .binders
        }
    }

    private func startCreate() {
        guard access.canCreate else {
            paywall = .binders
            return
        }
        draftTitle = ""
        isCreating = true
    }

    private func create() {
        let binder = store.createBinder(title: draftTitle)
        let page = store.addPage(to: binder)
        analytics.track(.binderCreated, ["count": "\(binders.count)"])
        analytics.track(.pageCreated)
        path.append(binder)
        path.append(page)
    }
}

struct BinderRow: View {
    let binder: Binder
    var isReadOnly = false
    /// Matching cards while searching, e.g. "Charizard, Charizard ex".
    var matchSummary: String?

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            if let first = binder.orderedPages.first {
                PagePreview(grid: first.grid, background: binder.pageBackground).frame(width: 56)
                    .overlay(alignment: .leading) { CoverAccent(cover: binder.cover, axis: .vertical).offset(x: -8) }
            } else {
                GridMark(size: 44).frame(width: 56)
                    .overlay(alignment: .leading) { CoverAccent(cover: binder.cover, axis: .vertical).offset(x: -8) }
            }
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text(binder.title)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(binder.pages.count) page\(binder.pages.count == 1 ? "" : "s") · \(binder.progress.label)"
                     + (isReadOnly ? " · Read-only" : ""))
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                if let matchSummary {
                    // An HStack, not a Label: in a List row a Label reserves a wide icon column.
                    HStack(spacing: BindleSpacing.xxs) {
                        Image(systemName: "magnifyingglass")
                            .imageScale(.small)
                            .foregroundStyle(BindleColor.secondaryInk)
                        Text(matchSummary)
                            .foregroundStyle(BindleColor.ink)
                    }
                    .font(BindleFont.meta)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Has \(matchSummary)")
                }
            }
        }
        .padding(.vertical, BindleSpacing.xxs)
    }
}

#Preview {
    BindersView()
        .modelContainer(for: [Binder.self, Page.self, SyncTombstone.self, WishlistItem.self, OwnedCopies.self], inMemory: true)
        .environment(ProStore(backend: FakePurchaseBackend()))
}
