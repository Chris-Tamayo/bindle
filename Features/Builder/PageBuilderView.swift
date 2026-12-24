import SwiftData
import SwiftUI

/// The binder page (PRD: Builder): its name, the grid, page dots, a progress
/// line, and a docked bar with the fade switch and Add cards. Changes save by
/// themselves, with Undo in the header. Press and hold a card, then drag it to another pocket to move it. Under the
/// pockets, the card bank holds cards you're considering for the page.
/// Swipe sideways or tap a dot to change page.
struct PageBuilderView: View {
    let page: Page
    @State private var current: Page?
    /// Design view: full color, no owned or missing marks. Starts as the binder's
    /// was left and holds while swiping between pages.
    @State private var isDesignView: Bool
    @State private var histories = PageHistories()

    init(page: Page) {
        self.page = page
        _isDesignView = State(initialValue: DesignViewSetting.isOn(for: page.binder?.id))
    }

    var body: some View {
        let shown = current ?? page
        PageEditor(page: shown, pages: page.binder?.orderedPages ?? [page], history: histories.history(for: shown),
                   isDesignView: $isDesignView) { current = $0 }
            .id(shown.id)
            .environment(\.isDesignView, isDesignView)
    }
}

private struct PageEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query private var allPages: [Page]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]
    @Bindable var page: Page
    let pages: [Page]
    @Bindable var history: PageHistory
    @Binding var isDesignView: Bool
    let select: (Page) -> Void

    @State private var pickerTarget: PickerTarget?
    @State private var actionSlot: Int?
    @State private var drag = CardDrag()
    @State private var owned = OwnedSet()
    @State private var requestedLayout: PageLayout?
    @State private var isRenaming = false
    @State private var isCopyingPage = false
    @State private var isScanningPage = false
    /// Shown once the scan's screen is gone.
    @State private var scanFeedback: OwnedMoveFeedback?
    @State private var isClearing = false
    @State private var bankNotice: ConfirmPrompt?
    @State private var showPaywall = false
    @State private var buyCard: CardRef?
    @State private var ownedFeedback: OwnedMoveFeedback?
    @State private var conditionCard: CardRef?

    /// Multi-select add into empty pockets, or replacing one card.
    enum PickerTarget: Identifiable {
        case add(start: Int)
        case replace(Int)

        var id: String {
            switch self {
            case .add(let start): "add-\(start)"
            case .replace(let index): "replace-\(index)"
            }
        }
    }

    var body: some View {
        let grid = page.grid
        ScrollView {
            VStack(spacing: BindleSpacing.md) {
                PageTitle(heading: heading, creator: page.sourceCreatorUsername) { isRenaming = true }
                // On a blank page this comes first, so it's never under the docked bar.
                if grid.cards.isEmpty {
                    BlankPageStart(copy: { isCopyingPage = true }, scan: { isScanningPage = true })
                }
                gridView(grid)
                    .zIndex(1)
                if !isDesignView { CompletePageRow(page: page, owned: owned, drag: drag) }
                bankView(page.bank, grid: grid)
                if pages.count > 1 {
                    PageDots(count: pages.count, selected: pageIndex) { select(pages[$0]) }
                }
                if !isDesignView {
                    BuilderProgress(grid: grid)
                }
            }
            .padding(.horizontal, BindleSpacing.md)
            .padding(.top, BindleSpacing.xs)
            .padding(.bottom, BindleSpacing.lg)
            .background(PocketScrollerFinder(ref: drag.scroller))
        }
        .overlay { LiftedBankCard(drag: drag) }
        .scrollDisabled(drag.isDragging)
        .sensoryFeedback(.impact(weight: .medium), trigger: drag.pickups)
        .sensoryFeedback(.selection, trigger: drag.retargets)
        .onAppear {
            configureDrag()
            refreshOwned()
            history.resume(page)
        }
        .onChange(of: PageEdit(page)) { history.record(page) }
        .onChange(of: page.gridData) { refreshOwned() }
        .onChange(of: ownedCards.count) { refreshOwned() }
        .onDisappear {
            drag.cancel()
            drag.scroller.detach()
        }
        .simultaneousGesture(swipeBetweenPages)
        .background(BindleColor.background)
        .navigationTitle(heading.title)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom) {
            // One row at every text size, like the tab bar.
            BuilderBar(fadesWanted: grid.cards.isEmpty ? nil : fadesWanted, canAdd: grid.openPocketCount > 0) {
                if let index = grid.slots.firstIndex(where: \.isEmpty) { pickerTarget = .add(start: index) }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .sheet(item: $pickerTarget) { target in
            picker(for: target, grid: grid)
        }
        .sheet(isPresented: $isCopyingPage) { CopyPageSheet(page: page) }
        .fullScreenCover(isPresented: $isScanningPage, onDismiss: {
            ownedFeedback = scanFeedback
            scanFeedback = nil
        }, content: {
            PageScanView(filling: page) { scanFeedback = $0 }
        })
        .pageSizeRequests(page, request: $requestedLayout)
        .clearPagePrompt(page, history: history, isAsking: $isClearing)
        .undoToast($history.toast) { undo() }
        .confirmSheet(item: $bankNotice) { $0 }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
        .sheet(item: $buyCard) { BuySheet(card: $0) }
        .sheet(item: $conditionCard) { OwnedCardSheet(card: $0) }
        .ownedMoveFeedback($ownedFeedback)
        .task(id: grid.cards.map(\.id)) { await prices.load(grid.cards) }
        .nameSheet(isPresented: $isRenaming) {
            NamePrompt(title: "Rename page", placeholder: "Title", current: page.title) {
                BinderStore(context: context).rename(page, to: $0)
            }
        }
    }
}

extension PageEditor {
    // MARK: Pieces

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        // The name is above the pockets, so the bar doesn't repeat it.
        ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        ToolbarItem(placement: .primaryAction) {
            HeaderIconButton("Undo", systemImage: "arrow.uturn.backward") {
                withAnimation(.easeInOut(duration: 0.2)) { undo() }
            }
            .disabled(!history.canUndo)
            .opacity(history.canUndo ? 1 : 0.4)
            .accessibilityIdentifier("builder.undo")
        }
        .plainToolbarItem()
        ToolbarItem(placement: .primaryAction) {
            PageOptionsMenu(page: page, history: history, requestedLayout: $requestedLayout) { isClearing = true }
        }
        .plainToolbarItem()
    }

    private var heading: BuilderTitle { BuilderTitle(pageTitle: page.title, index: pageIndex, count: pages.count) }

    /// The switch reads the other way round from design view, which is no fading.
    private var fadesWanted: Binding<Bool> {
        Binding { !isDesignView } set: { isDesignView = !$0 }
    }

    private func gridView(_ grid: PageGrid) -> some View {
        PocketGrid(
            grid: grid,
            drag: drag,
            actionSlot: $actionSlot,
            onTap: tapped,
            onMove: { source, destination in update { $0.move(from: source, to: destination) } },
            actions: slotActions
        )
        .padding(12).pageSurface(page.binder?.pageBackground ?? .standard)
        .background(Rectangle().fill((page.binder?.pageBackground ?? .standard).fill))
        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
        .frame(maxWidth: 520)
    }

    private func bankView(_ bank: CardBank, grid: PageGrid) -> some View {
        CardBankView(page: page, bank: bank, owned: owned, drag: drag,
                     hasOpenPocket: grid.openPocketCount > 0) { card in
            if let pocket = page.grid.slots.firstIndex(where: \.isEmpty) { place(card.printingKey, into: pocket) }
        }
    }

    private func slotActions(_ index: Int, slot: Slot) -> [ConfirmAction] {
        var actions: [ConfirmAction] = []
        switch slot.state {
        case .wanted:
            actions.append(ConfirmAction("Mark owned") {
                analytics.track(.slotMarkedOwned, ["from": page.sourcePageID == nil ? "builder" : "saved_copy"])
                if let card = slot.card {
                    ownedFeedback = OwnedMoveFeedback(card: card, move: OwnedMoves(context: context).cardsBecameOwned([card]))
                }
            })
            if let card = slot.card {
                actions.append(ConfirmAction("Buy this card") { buyCard = card })
            }
        case .owned:
            if let card = slot.card {
                actions.append(ConfirmAction("Mark wanted") {
                    ownedFeedback = OwnedMoveFeedback(card: card, move: OwnedMoves(context: context).disown(card))
                })
                actions.append(ConfirmAction("Condition") { conditionCard = card })
            }
        case .empty:
            break
        }
        actions.append(ConfirmAction("Replace card") { pickerTarget = .replace(index) })
        if slot.card != nil {
            actions.append(ConfirmAction("Move to card bank") { stash(index) })
        }
        actions.append(ConfirmAction("Clear pocket") { update { $0.clear(at: index) } })
        return actions
    }
}

extension PageEditor {
    // MARK: Behavior

    private var pageIndex: Int { pages.firstIndex(where: { $0.id == page.id }) ?? 0 }

    private func undo() {
        history.undo(on: page, store: BinderStore(context: context))
        AccessibilityNotification.Announcement("Change undone").post()
    }

    /// Horizontal swipe on the page moves to the neighbouring page.
    private var swipeBetweenPages: some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                let distance = value.translation.width
                // A card being dragged isn't a page turn.
                guard !drag.isDragging, pages.count > 1, abs(distance) > 80,
                      abs(distance) > abs(value.translation.height) * 2 else { return }
                let next = pageIndex + (distance < 0 ? 1 : -1)
                guard pages.indices.contains(next) else { return }
                select(pages[next])
            }
    }

    /// What you own, for the bank's "Owned only" and for cards going into
    /// pockets. Cached: it reads the whole list.
    private func refreshOwned() {
        owned = OwnedSet(ownedCards)
    }

    private func configureDrag() {
        drag.onMove = { source, destination in update { $0.move(from: source, to: destination) } }
        drag.onPlace = { id, pocket in place(id, into: pocket) }
        drag.onStash = { pocket in stash(pocket) }
        drag.onPlaceSuggestion = { card, pocket in placeSuggestion(card, into: pocket) }
    }

    /// A bank card into a pocket; the pocket's card, if any, goes to the bank.
    private func place(_ key: String, into pocket: Int) {
        guard let card = page.bank.cards.first(where: { $0.printingKey == key }) else { return }
        page.placeFromBank(key, into: pocket, state: owned.covers(card) ? .owned : .wanted)
        BinderStore(context: context).persist()
    }

    /// A "Complete this page" card dropped on a pocket. A card already there
    /// goes to the bank first, as when a bank card swaps in; if the bank is
    /// full, nothing moves.
    private func placeSuggestion(_ card: CardRef, into pocket: Int) {
        guard page.grid.slots.indices.contains(pocket) else { return }
        if !page.grid.slots[pocket].isEmpty { stash(pocket) }
        guard page.grid.slots[pocket].isEmpty else { return }
        update { $0.setCard(card, at: pocket, state: owned.covers(card) ? .owned : .wanted) }
    }

    /// A pocket's card out to the bank.
    private func stash(_ pocket: Int) {
        if !page.stashInBank(pocket) { bankNotice = .bankFull("The card stays in its pocket.") }
        BinderStore(context: context).persist()
    }

    private func tapped(_ index: Int, slot: Slot) {
        if slot.isEmpty {
            pickerTarget = .add(start: index)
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
        case .add(let start):
            MultiCardPicker(
                openPockets: grid.openPocketCount,
                cardsOnPage: Set(grid.cards.map(\.id)),
                pageCards: grid.cards,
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
        ownedFeedback = OwnedMoves(context: context).feedback(forOwned: picks.filter { $0.state == .owned }.map(\.card))
        guard newPageForRest, !leftover.isEmpty, let binder = page.binder else { return }
        let store = BinderStore(context: context)
        let access = BinderAccess(pages: allPages, isPro: pro.isPro)
        var added = 0
        while !leftover.isEmpty {
            // The free plan stops at 20 pages; the rest stays unplaced.
            guard access.canAddPages(added + 1) else {
                showPaywall = true
                break
            }
            let next = store.addPage(to: binder)
            added += 1
            var grid = next.grid
            leftover = grid.fill(with: leftover)
            next.grid = grid
        }
        store.persist()
    }

    private func update(_ change: (inout PageGrid) -> Void) {
        var grid = page.grid
        change(&grid)
        page.grid = grid
        BinderStore(context: context).persist()
    }
}

/// Changes whenever something Undo covers may have.
private struct PageEdit: Equatable {
    let grid: Data
    let title: String
    let bank: Data?
    let binderBank: Data?

    init(_ page: Page) {
        grid = page.gridData
        title = page.title
        bank = page.bankData
        binderBank = page.binder?.bankData
    }
}
