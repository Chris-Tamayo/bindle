import SwiftData
import SwiftUI

/// One binder on one screen (PRD v1.4 M): progress at a glance, the pages,
/// the master set inside it, and every missing card with its price and Buy,
/// so "how close am I, and what do I still need?" needs no other tab.
struct BinderDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var pro
    @Environment(PriceStore.self) private var prices
    @Environment(\.analytics) private var analytics
    @Query private var allBinders: [Binder]
    @Bindable var binder: Binder

    @State private var deleting: Page?
    @State private var renaming: Page?
    @State private var draftTitle = ""
    @State private var buying: CardRef?
    @State private var isStartingSet = false
    @State private var showPaywall = false
    @State private var isArranging = false
    @State private var arrangeToast: UndoToastContent?
    @State private var beforeArrange: [UUID: PageGrid] = [:]
    @State private var isStyling = false
    @AppStorage("binder.missingOrder") private var missingOrder: MissingOrder = .set
    /// The eye: every page in full color with no owned or missing marks.
    /// Kept per binder in UserDefaults. Plain state, saved on change: an
    /// `@AppStorage` made in `init` with a per-binder key didn't redraw this
    /// screen on iOS 17 when the eye was tapped (iOS 18 and later did).
    @State private var isDesignView: Bool

    init(binder: Binder) {
        self.binder = binder
        _isDesignView = State(initialValue: DesignViewSetting.isOn(for: binder.id))
    }

    private var store: BinderStore { BinderStore(context: context) }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let pages = binder.orderedPages
        let readOnly = BinderAccess(binders: allBinders, isPro: pro.isPro).isReadOnly(binder)
        let dashboard = BinderDashboard(
            pages: pages.compactMap(\.wishlistPage), prices: prices.prices,
            completeSet: binder.completeSetID == nil ? nil
                : .init(
                    name: binder.completeSetName, language: CardLanguage(rawValue: binder.languageFocusRaw) ?? .en,
                    tier: binder.completeSetTier
                )
        )
        withDialogs(ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                    if readOnly { ReadOnlyBanner() }
                    if isDesignView {
                        // Design view: just the binder's name and its pages.
                        titleText
                        pagesSection(pages, readOnly: readOnly)
                    } else {
                        header(
                            dashboard.headline, note: dashboard.wholeBinderNote,
                            pricesLoading: dashboard.missing.contains { prices.isLoading($0.card) }
                        ) {
                            withAnimation { proxy.scrollTo("missing", anchor: .top) }
                        }
                        pagesSection(pages, readOnly: readOnly)
                        completeSetSection(dashboard.completeSetInfo, readOnly: readOnly)
                        missingSection(dashboard.missing, pages: pages)
                            .id("missing")
                    }
                }
                .padding(.horizontal, BindleSpacing.md)
                .padding(.bottom, BindleSpacing.xl)
            }
        }
        .background(BindleColor.background)
        .onChange(of: isDesignView) { _, isOn in DesignViewSetting.set(isOn, for: binder.id) }
        .navigationTitle(binder.title)
        .plainBackButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            ToolbarItem(placement: .primaryAction) {
                DesignViewButton(isOn: $isDesignView, identifier: "binder.designView")
            }
            .plainToolbarItem()
            ShareToolbarItem(title: "Share binder", identifier: "binder.share", target: .binder(binder))
            if !readOnly && pages.flatMap(\.grid.cards).count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    HeaderIconButton("Arrange", systemImage: "arrow.up.arrow.down") { isArranging = true }
                        .accessibilityIdentifier("binder.arrange")
                }
                .plainToolbarItem()
            }
            if !readOnly {
                ToolbarItem(placement: .primaryAction) {
                    HeaderIconButton("Add page", systemImage: "plus") { addPage() }
                        .accessibilityIdentifier("binder.addPage")
                }
                .plainToolbarItem()
            }
        }
        .task(id: pages.flatMap(\.grid.cards).map(\.id)) {
            await prices.load(pages.flatMap(\.grid.cards))
            if binder.completeSetID != nil {
                analytics.track(.costToCompleteViewed, ["set": binder.completeSetID ?? ""])
            }
        })
    }

    /// Sheets and confirmations, apart from `body` to keep it short.
    private func withDialogs(_ content: some View) -> some View {
        content
            .sheet(item: $buying) { BuySheet(card: $0) }
            .sheet(isPresented: $isStartingSet) { CompleteSetSheet(into: binder) { _ in } }
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
            .sheet(isPresented: $isArranging) {
                ArrangeBinderSheet(binder: binder) { order, snapshot in
                    beforeArrange = snapshot
                    arrangeToast = UndoToastContent(message: "Arranged by \(order.title.lowercased())")
                }
            }
            .undoToast($arrangeToast) { undoArrange() }
            .sheet(isPresented: $isStyling) { BinderStyleSheet(binder: binder) }
            .alert("Rename page", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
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
            ) { page in
                Button("Delete page", role: .destructive) { store.delete(page) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This can't be undone.")
            }
    }

    // MARK: Header

    /// The title sits in the content, on the page margin like the root
    /// headers; the bar above keeps only back and actions.
    private func header(
        _ tally: BinderDashboard.Tally, note: String?, pricesLoading: Bool, showMissing: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            titleText
            Text(tally.total == 0 ? "No cards yet" : tally.label)
                .font(BindleFont.title.monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("binder.progress")
            Button(action: showMissing) {
                ProgressView(value: tally.fraction)
                    .tint(BindleColor.accent)
                    .frame(minHeight: BindleMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(tally.missing) missing. Show missing cards")
            // One left-aligned line under the bar, like every other meta line.
            HStack(spacing: BindleSpacing.xxs) {
                if tally.value.hasPrices { Text("Owned \(Money.format(tally.value.ownedValue)) ·") }
                if pricesLoading, !tally.value.hasPrices, tally.missing > 0 {
                    SkeletonBlock(width: 96, height: 12).skeleton(label: "Loading prices")
                } else {
                    Text(tally.total == 0 ? "" : tally.costLabel)
                        .accessibilityIdentifier("binder.cost")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(BindleFont.meta.monospacedDigit())
            .foregroundStyle(BindleColor.secondaryInk)
            if let note = tally.value.coverageNote {
                Text(note).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
            if let note {
                Text(note)
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("binder.wholeBinder")
            }
        }
    }

    // MARK: Pages

    /// Pages open like a real binder: two-page spreads, the inside cover
    /// beside page 1, then 2|3, 4|5. At accessibility text sizes one page a
    /// row, where half the width cuts names and "7/9" to a few letters.
    private func pagesSection(_ pages: [Page], readOnly: Bool) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            SectionTitle(title: "Pages", detail: pro.isPro ? "\(pages.count)" : BinderLimits.pageUsageLabel(pages.count))
            let layout = pages.first?.grid.layout ?? .default
            LazyVStack(alignment: .leading, spacing: BindleSpacing.md) {
                if typeSize.isAccessibilitySize {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, _ in
                        side(.page(index), pages: pages, layout: layout, readOnly: readOnly)
                    }
                    if !readOnly { side(.addPage, pages: pages, layout: layout, readOnly: readOnly) }
                } else {
                    ForEach(BinderSpreads.spreads(pageCount: pages.count, canAdd: !readOnly)) { spread in
                        HStack(alignment: .top, spacing: BindleSpacing.xs) {
                            side(spread.left, pages: pages, layout: layout, readOnly: readOnly)
                            // The spine between the two pages.
                            Rectangle()
                                .fill(BindleColor.hairline)
                                .frame(width: BindleMetrics.hairlineWidth)
                                .accessibilityHidden(true)
                            side(spread.right, pages: pages, layout: layout, readOnly: readOnly)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func side(_ side: BinderSpreads.Side, pages: [Page], layout: PageLayout, readOnly: Bool) -> some View {
        Group {
            switch side {
            case .insideCover:
                InsideCoverTile(layout: layout)
            case .page(let index):
                let page = pages[index]
                NavigationLink(value: page) { BinderPageTile(page: page).environment(\.isDesignView, isDesignView) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("page.\(page.title)")
                    .contextMenu { pageMenu(page, index: index, pages: pages, readOnly: readOnly) }
            case .addPage:
                Button(action: addPage) { AddPageTile(layout: layout) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("binder.addPageTile")
            case .blank:
                Color.clear.accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func pageMenu(_ page: Page, index: Int, pages: [Page], readOnly: Bool) -> some View {
        if !readOnly {
            Button("Rename", systemImage: "pencil") {
                draftTitle = page.title
                renaming = page
            }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                guard canAddPage() else { return }
                store.duplicate(page)
            }
            if index > 0 {
                Button("Move earlier", systemImage: "arrow.left") { store.reorder(pages, from: [index], to: index - 1) }
            }
            if index < pages.count - 1 {
                Button("Move later", systemImage: "arrow.right") { store.reorder(pages, from: [index], to: index + 2) }
            }
        }
        // Deleting is always allowed, so a lapsed user can get back under the limit.
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
    }

    /// Free binders hold 40 pages; past that, show the paywall instead.
    private func canAddPage() -> Bool {
        let fits = BinderAccess(binders: allBinders, isPro: pro.isPro).canAddPages(to: binder)
        if !fits { showPaywall = true }
        return fits
    }

    private func addPage() {
        guard canAddPage() else { return }
        store.addPage(to: binder)
        analytics.track(.pageCreated)
    }
}

/// The master set and Missing sections, apart from the view to keep its body short.
extension BinderDetailView {
    // MARK: Master set

    @ViewBuilder
    private func completeSetSection(_ set: BinderDashboard.CompleteSet?, readOnly: Bool) -> some View {
        if let set {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                SectionTitle(title: "Master set", detail: nil)
                CompleteSetRow(set: set)
            }
        } else if !readOnly {
            // A quiet text link, like the app's other inline actions (e.g. Wishlist's "Clear").
            Button("Start a master set from this binder") { isStartingSet = true }
                .buttonStyle(InlineLinkButtonStyle())
                .accessibilityIdentifier("binder.startMasterSet")
        }
    }

    // MARK: Missing

    private func missingSection(_ entries: [WishlistEntry], pages: [Page]) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            // Two levels only: the section title (with its sort on the same row)
            // and, by set, each set's small label (owner, 2026-12-11: calmer).
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: "Missing", detail: "\(entries.count)")
                if !entries.isEmpty {
                    Menu {
                        Picker("Sort", selection: $missingOrder) {
                            ForEach(MissingOrder.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        HStack(spacing: BindleSpacing.xxs) {
                            Text(missingOrder.title)
                            Image(systemName: "chevron.down").font(BindleIcon.disclosure)
                        }
                        .font(BindleFont.meta(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Sort missing cards, \(missingOrder.title)")
                    .accessibilityIdentifier("missing.order")
                }
            }
            if entries.isEmpty {
                Text("Nothing missing. Every card on these pages is owned.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            } else {
                let byID = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
                if missingOrder == .set {
                    ForEach(Wishlist.groupsBySet(entries, sort: .set, prices: prices.prices)) { group in
                        EyebrowLabel(group.title)
                            .padding(.top, BindleSpacing.xs)
                        ForEach(group.entries) { missingRow($0, byID: byID) }
                    }
                } else {
                    ForEach(Wishlist.sorted(entries, by: .priceHigh, prices: prices.prices)) { missingRow($0, byID: byID) }
                }
            }
        }
    }

    @ViewBuilder
    private func missingRow(_ entry: WishlistEntry, byID: [UUID: Page]) -> some View {
        if case .slot(let pageID, _) = entry.source, let page = byID[pageID] {
            MissingCardRow(
                entry: entry, price: prices.price(for: entry.card), page: page,
                showsPage: byID.count > 1, isLoadingPrice: prices.isLoading(entry.card)
            ) {
                buying = entry.card
            }
        }
    }
}

extension BinderDetailView {
    /// Puts every page back as it was before Arrange.
    fileprivate func undoArrange() {
        for page in binder.orderedPages {
            if let grid = beforeArrange[page.id] { page.grid = grid }
        }
        beforeArrange = [:]
        store.persist()
    }

    /// The cover colour as a thin accent above the title (PRD v1.4 M), and
    /// the style button beside it, out of the crowded navigation bar.
    var titleText: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            CoverAccent(cover: binder.cover)
                .frame(width: 48)
            HStack(alignment: .firstTextBaseline, spacing: BindleSpacing.sm) {
                Text(binder.title)
                    .font(BindleFont.screenTitle)
                    .tracking(BindleFont.screenTitleTracking)
                    .foregroundStyle(BindleColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue(binder.cover.map { "\($0.title) cover" } ?? "")
                    .accessibilityIdentifier("binder.title")
                Spacer(minLength: 0)
                if !BinderAccess(binders: allBinders, isPro: pro.isPro).isReadOnly(binder) {
                    HeaderIconButton("Binder style", systemImage: "paintpalette") { isStyling = true }
                        .accessibilityIdentifier("binder.style")
                }
            }
        }
    }
}
