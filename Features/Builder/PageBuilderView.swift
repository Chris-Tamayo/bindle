import SwiftData
import SwiftUI

/// The binder page (PRD: Builder), redesigned to the minimalist mock: the
/// grid on a white sheet, page dots to move through the binder, a progress
/// line, and a floating bar with pockets per page, rearrange and Add card.
/// Swipe sideways or tap a dot to change page.
struct PageBuilderView: View {
    let page: Page
    @State private var current: Page?
    /// The eye: full color, no owned or missing marks. Starts as the binder's
    /// eye was left and holds while swiping between pages.
    @State private var isDesignView: Bool

    init(page: Page) {
        self.page = page
        _isDesignView = State(initialValue: DesignViewSetting.isOn(for: page.binder?.id))
    }

    var body: some View {
        let shown = current ?? page
        PageEditor(page: shown, pages: page.binder?.orderedPages ?? [page], isDesignView: $isDesignView) { current = $0 }
            .id(shown.id)
            .environment(\.isDesignView, isDesignView)
    }
}

private struct PageEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query private var allBinders: [Binder]
    @Bindable var page: Page
    let pages: [Page]
    @Binding var isDesignView: Bool
    let select: (Page) -> Void

    @State private var pickerTarget: PickerTarget?
    @State private var actionSlot: Int?
    @State private var moveSource: Int?
    @State private var isRearranging = false
    @State private var pendingLayout: PageLayout?
    @State private var isRenaming = false
    @State private var isPublishing = false
    @State private var showPaywall = false
    @State private var draftTitle = ""
    @State private var buyCard: CardRef?

    /// Multi-select add into empty pockets, or replacing one card.
    enum PickerTarget: Identifiable {
        case add(start: Int, source: PickerSource)
        case replace(Int)

        var id: String {
            switch self {
            case .add(let start, let source): "add-\(start)-\(source.rawValue)"
            case .replace(let index): "replace-\(index)"
            }
        }
    }

    var body: some View {
        let grid = page.grid
        ScrollView {
            VStack(spacing: BindleSpacing.md) {
                if isReadOnly {
                    ReadOnlyBanner()
                }
                if let creator = page.sourceCreatorUsername {
                    // Attribution stays while the page is derived from the source (PRD: Copy flow).
                    Text("Inspired by @\(creator)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("builder.credit")
                }
                if isRearranging || moveSource != nil {
                    MoveBanner(source: moveSource) {
                        moveSource = nil
                        isRearranging = false
                    }
                }
                // On a blank page the ways to start come first, so they're never
                // under the docked bar.
                if grid.cards.isEmpty && !isReadOnly {
                    BlankPageStart { source in
                        pickerTarget = .add(start: 0, source: source)
                    }
                }
                gridView(grid)
                if pages.count > 1 {
                    PageDots(count: pages.count, selected: pageIndex) { select(pages[$0]) }
                }
                if !isDesignView {
                    BuilderProgress(grid: grid)
                }
            }
            .padding(.horizontal, BindleSpacing.md)
            .padding(.top, BindleSpacing.sm)
            .padding(.bottom, BindleSpacing.lg)
        }
        .simultaneousGesture(swipeBetweenPages)
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom) {
            if !isReadOnly {
                // One row at every text size, like the tab bar.
                BuilderBar(layout: grid.layout, canAdd: grid.openPocketCount > 0, isRearranging: isRearranging) { layout in
                    requestLayout(layout, grid: grid)
                } rearrange: {
                    moveSource = nil
                    isRearranging.toggle()
                } addCard: {
                    if let index = grid.slots.firstIndex(where: \.isEmpty) { pickerTarget = .add(start: index, source: .search) }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .sheet(item: $pickerTarget) { target in
            picker(for: target, grid: grid)
        }
        .confirmationDialog(
            layoutWarning(grid),
            isPresented: Binding(get: { pendingLayout != nil }, set: { if !$0 { pendingLayout = nil } }),
            titleVisibility: .visible,
            presenting: pendingLayout
        ) { layout in
            Button("Switch to \(layout.title)", role: .destructive) {
                update { $0.changeLayout(to: layout) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $isPublishing) { PublishSheet(page: page) }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
        .sheet(item: $buyCard) { BuySheet(card: $0) }
        .task(id: grid.cards.map(\.id)) { await prices.load(grid.cards) }
        .alert("Rename page", isPresented: $isRenaming) {
            TextField("Title", text: $draftTitle)
            Button("Save") { BinderStore(context: context).rename(page, to: draftTitle) }
            Button("Cancel", role: .cancel) {}
        }
    }

}

extension PageEditor {
    // MARK: Pieces

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            let heading = BuilderTitle(binderTitle: page.binder?.title, pageTitle: page.title,
                                       index: pageIndex, count: pages.count)
            VStack(spacing: 0) {
                Text(heading.title)
                    .font(.inter(.headline))
                    .foregroundStyle(BindleColor.ink)
                    .lineLimit(1)
                if let subtitle = heading.subtitle {
                    Text(subtitle)
                        .font(.inter(.caption))
                        .foregroundStyle(BindleColor.secondaryInk)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        ToolbarItem(placement: .primaryAction) {
            DesignViewButton(isOn: $isDesignView, identifier: "builder.designView")
        }
        .plainToolbarItem()
        if !isReadOnly {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(page.isPublic ? "Published" : "Publish", systemImage: "globe") { isPublishing = true }
                        .accessibilityIdentifier("builder.publish")
                    Button("Rename page", systemImage: "pencil") {
                        draftTitle = page.title
                        isRenaming = true
                    }
                } label: {
                    // Compact secondary button (DESIGN.md): 1pt ink outline, no fill.
                    Text(page.isPublic ? "Published" : "Publish")
                        .font(BindleFont.body(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .padding(.horizontal, BindleSpacing.row)
                        .frame(height: 34)
                        .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth))
                        .frame(minHeight: BindleMetrics.minTapTarget)
                } primaryAction: {
                    isPublishing = true
                }
                .accessibilityIdentifier("builder.options")
                .accessibilityHint("Hold for rename")
            }
            .plainToolbarItem()
        }
    }

    private func gridView(_ grid: PageGrid) -> some View {
        Grid(horizontalSpacing: BindleSpacing.xs, verticalSpacing: BindleSpacing.xs) {
            ForEach(0..<grid.layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<grid.layout.columns, id: \.self) { column in
                        let index = row * grid.layout.columns + column
                        slotCell(index, slot: grid.slots[index])
                    }
                }
            }
        }
        .padding(12)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
        .frame(maxWidth: 520)
        .animation(.easeInOut(duration: 0.2), value: grid)
    }

    private func slotCell(_ index: Int, slot: Slot) -> some View {
        SlotView(slot: slot, position: index, isMoveSource: moveSource == index)
            .onTapGesture { tapped(index, slot: slot) }
            // Attached per slot so the action sheet points at the tapped card.
            .confirmationDialog(
                slot.card.map { "\($0.name) · \($0.subtitle)" } ?? "",
                isPresented: Binding(get: { actionSlot == index }, set: { if !$0 { actionSlot = nil } }),
                titleVisibility: .visible
            ) {
                slotActions(index, slot: slot)
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tapped(index, slot: slot) }
            .draggable("\(index)") {
                SlotView(slot: slot, position: index).frame(width: 80)
            }
            .dropDestination(for: String.self) { items, _ in
                guard !isReadOnly, let source = items.first.flatMap(Int.init) else { return false }
                update { $0.move(from: source, to: index) }
                return true
            }
    }

    @ViewBuilder
    private func slotActions(_ index: Int, slot: Slot) -> some View {
        switch slot.state {
        case .wanted:
            Button("Mark owned") {
                update { $0.markOwned(at: index) }
                analytics.track(.slotMarkedOwned, ["from": page.sourcePageID == nil ? "builder" : "saved_copy"])
            }
            if let card = slot.card {
                Button("Buy this card") { buyCard = card }
            }
        case .owned:
            Button("Mark wanted") { update { $0.markWanted(at: index) } }
        case .empty:
            EmptyView()
        }
        Button("Replace card") { pickerTarget = .replace(index) }
        Button("Move") { moveSource = index }
        Button("Clear pocket", role: .destructive) { update { $0.clear(at: index) } }
        Button("Cancel", role: .cancel) {}
    }

}

extension PageEditor {
    // MARK: Behavior

    private var pageIndex: Int { pages.firstIndex(where: { $0.id == page.id }) ?? 0 }

    /// Horizontal swipe on the page moves to the neighbouring page.
    private var swipeBetweenPages: some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                let distance = value.translation.width
                guard pages.count > 1, abs(distance) > 80, abs(distance) > abs(value.translation.height) * 2 else { return }
                let next = pageIndex + (distance < 0 ? 1 : -1)
                guard pages.indices.contains(next) else { return }
                select(pages[next])
            }
    }

    /// Over the free limit after Pro lapsed: viewable, not editable.
    private var isReadOnly: Bool {
        guard let binder = page.binder else { return false }
        return BinderAccess(binders: allBinders, isPro: pro.isPro).isReadOnly(binder)
    }

    private func tapped(_ index: Int, slot: Slot) {
        guard !isReadOnly else { return }
        if let source = moveSource {
            update { $0.move(from: source, to: index) }
            moveSource = nil
        } else if isRearranging, !slot.isEmpty {
            moveSource = index
        } else if slot.isEmpty {
            pickerTarget = .add(start: index, source: .search)
        } else {
            actionSlot = index
        }
    }

    @ViewBuilder
    private func picker(for target: PickerTarget, grid: PageGrid) -> some View {
        switch target {
        case .replace(let index):
            CardPickerSheet(cardsOnPage: Set(grid.cards.map(\.id)), title: "Replace card") { card in
                update { $0.setCard(card, at: index) }
            }
        case .add(let start, let source):
            MultiCardPicker(
                openPockets: grid.openPocketCount,
                cardsOnPage: Set(grid.cards.map(\.id)),
                pageCards: grid.cards,
                initialSource: source,
                canAddPageForRest: page.binder != nil
            ) { picks, newPageForRest in
                add(picks, startingAt: start, newPageForRest: newPageForRest)
            }
        }
    }

    /// Fills empty pockets in selection order; what doesn't fit goes on a
    /// new page in the same binder when the user chose that (PRD v1.4 I).
    private func add(_ picks: [CardSelection.Pick], startingAt start: Int, newPageForRest: Bool) {
        var leftover: [CardSelection.Pick] = []
        update { leftover = $0.fill(with: picks, startingAt: start) }
        guard newPageForRest, !leftover.isEmpty, let binder = page.binder else { return }
        let store = BinderStore(context: context)
        let access = BinderAccess(binders: allBinders, isPro: pro.isPro)
        while !leftover.isEmpty {
            // Free binders stop at 40 pages; the rest stays unplaced.
            guard access.canAddPages(to: binder) else {
                showPaywall = true
                break
            }
            let next = store.addPage(to: binder, layout: page.grid.layout)
            var grid = next.grid
            leftover = grid.fill(with: leftover)
            next.grid = grid
        }
        store.persist()
    }

    private func requestLayout(_ layout: PageLayout, grid: PageGrid) {
        guard layout != grid.layout else { return }
        if grid.cardsLost(changingTo: layout) > 0 {
            pendingLayout = layout
        } else {
            update { $0.changeLayout(to: layout) }
        }
    }

    private func update(_ change: (inout PageGrid) -> Void) {
        guard !isReadOnly else { return }
        var grid = page.grid
        change(&grid)
        page.grid = grid
        BinderStore(context: context).persist()
    }

    private func layoutWarning(_ grid: PageGrid) -> String {
        guard let pendingLayout else { return "" }
        let removed = grid.cardsRemoved(changingTo: pendingLayout).map(\.name)
        let names = ListFormatter.localizedString(byJoining: removed)
        let verb = removed.count == 1 ? "doesn't" : "don't"
        return "\(names) \(verb) fit on a \(pendingLayout.title) page and will be removed."
    }
}
