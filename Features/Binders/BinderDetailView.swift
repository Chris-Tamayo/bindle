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
    @Query private var allPages: [Page]
    @Bindable var binder: Binder

    @State private var deleting: Page?
    @State private var renaming: Page?
    @State private var buying: CardRef?
    @State private var paywall: PaywallView.Reason?
    @State private var isEditing = false
    @AppStorage("binder.missingOrder") private var missingOrder: MissingOrder = .set
    /// Design view: every page in full color with no owned or missing marks.
    /// Kept per binder in UserDefaults. Plain state, saved on change: an
    /// `@AppStorage` made in `init` with a per-binder key didn't redraw this
    /// screen on iOS 17 when the button was tapped (iOS 18 and later did).
    @State private var isDesignView: Bool
    /// Scrolled far enough that the binder's name is under the bar.
    @State private var isTitleHidden = false

    init(binder: Binder) {
        self.binder = binder
        _isDesignView = State(initialValue: DesignViewSetting.isOn(for: binder.id))
    }

    private var store: BinderStore { BinderStore(context: context) }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let pages = binder.orderedPages
        let dashboard = BinderDashboard(
            pages: pages.compactMap(\.wishlistPage), prices: prices.prices,
            completeSet: binder.setScope
        )
        withDialogs(ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                    if isDesignView {
                        // Design view: just the binder's name and its pages.
                        titleText
                        pagesSection(pages).id("pages")
                    } else {
                        header(
                            dashboard.headline, note: dashboard.wholeBinderNote,
                            pricesLoading: dashboard.missing.contains { prices.isLoading($0.card) }
                        ) {
                            withAnimation { proxy.scrollTo("missing", anchor: .top) }
                        }
                        pagesSection(pages).id("pages")
                        completeSetSection(dashboard.completeSetInfo)
                        missingSection(dashboard.missing, pages: pages)
                            .id("missing")
                    }
                }
                .padding(.horizontal, BindleSpacing.md)
                .padding(.bottom, BindleSpacing.xl)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY < -44 } action: { isTitleHidden = $0 }
            }
            .onChange(of: isDesignView) {
                // Hiding the progress above would carry the switch off the
                // screen when scrolled down, or with large text.
                if typeSize.isAccessibilitySize || (isDesignView && isTitleHidden) {
                    proxy.scrollTo("pages", anchor: .top)
                }
            }
        }
        .background(BindleColor.background)
        .onChange(of: isDesignView) { _, isOn in DesignViewSetting.set(isOn, for: binder.id) }
        .navigationTitle(binder.title)
        .plainBackButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            ShareToolbarItem(title: "Share binder", identifier: "binder.share", target: .binder(binder))
            ToolbarItem(placement: .primaryAction) {
                HeaderIconButton("Add page", systemImage: "plus") { addPage() }
                    .accessibilityIdentifier("binder.addPage")
            }
            .plainToolbarItem()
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
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $isEditing) { EditBinderSheet(binder: binder) }
            .nameSheet(item: $renaming) { page in
                NamePrompt(title: "Rename page", placeholder: "Title", current: page.title) { store.rename(page, to: $0) }
            }
            .confirmSheet(item: $deleting) { page in
                ConfirmPrompt(
                    title: "Delete \u{201C}\(page.title)\u{201D}?",
                    message: "This can't be undone.",
                    actions: [ConfirmAction("Delete page") { store.delete(page) }]
                )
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
            // One left-aligned line under the bar, like every other meta line;
            // two at accessibility sizes, where the halves would wrap side by side.
            let isStacked = typeSize.isAccessibilitySize
            let line = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: BindleSpacing.xxs))
                : AnyLayout(HStackLayout(spacing: BindleSpacing.xxs))
            line {
                if tally.value.hasPrices { Text("Owned \(Money.format(tally.value.ownedValue))\(isStacked ? "" : " ·")") }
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

    /// Pages open like a real binder: page 1 on its own in the middle,
    /// then the spreads 2|3, 4|5. At accessibility text sizes one page a
    /// row, where half the width cuts names and "7/9" to a few letters.
    private func pagesSection(_ pages: [Page]) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            // Side by side, or stacked when large text doesn't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BindleSpacing.xs) {
                    SectionTitle(title: "Pages", detail: "\(pages.count)").fixedSize()
                    Spacer(minLength: 0)
                    highlightSwitch.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(title: "Pages", detail: "\(pages.count)")
                    highlightSwitch
                }
            }
            let layout = pages.first?.grid.layout ?? .default
            LazyVStack(alignment: .leading, spacing: BindleSpacing.md) {
                if typeSize.isAccessibilitySize {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, _ in
                        side(.page(index), pages: pages, layout: layout)
                    }
                    side(.addPage, pages: pages, layout: layout)
                } else {
                    ForEach(BinderSpreads.spreads(pageCount: pages.count, canAdd: true)) { spread in
                        if let right = spread.right {
                            HStack(alignment: .top, spacing: BindleSpacing.xs) {
                                side(spread.left, pages: pages, layout: layout)
                                // The spine between the two pages.
                                Rectangle()
                                    .fill(BindleColor.hairline)
                                    .frame(width: BindleMetrics.hairlineWidth)
                                    .accessibilityHidden(true)
                                side(right, pages: pages, layout: layout)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        } else {
                            SinglePageRow(gutter: BindleSpacing.xs * 2 + BindleMetrics.hairlineWidth) {
                                side(spread.left, pages: pages, layout: layout)
                            }
                        }
                    }
                }
            }
        }
    }

    private var highlightSwitch: some View {
        HighlightOwnedSwitch(isDesignView: $isDesignView, identifier: "binder.highlightOwned")
    }

    @ViewBuilder
    private func side(_ side: BinderSpreads.Side, pages: [Page], layout: PageLayout) -> some View {
        Group {
            switch side {
            case .page(let index):
                let page = pages[index]
                NavigationLink(value: page) { BinderPageTile(page: page).environment(\.isDesignView, isDesignView) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("page.\(page.title)")
                    .contextMenu { pageMenu(page, index: index, pages: pages) }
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
    private func pageMenu(_ page: Page, index: Int, pages: [Page]) -> some View {
        Button("Rename", systemImage: "pencil") {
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
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
    }

    private var access: BinderAccess { BinderAccess(pages: allPages, isPro: pro.isPro) }

    /// The free plan holds 20 pages; past that, show the paywall instead.
    private func canAddPage() -> Bool {
        let fits = access.canAddPages()
        if !fits { paywall = .pages }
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
    private func completeSetSection(_ set: BinderDashboard.CompleteSet?) -> some View {
        if let set {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                SectionTitle(title: "Master set", detail: nil)
                CompleteSetRow(set: set)
            }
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
    /// The title with Edit beside it (name, page size and background), out of
    /// the crowded navigation bar.
    var titleText: some View {
        HStack(alignment: .firstTextBaseline, spacing: BindleSpacing.sm) {
            Text(binder.title)
                .font(BindleFont.screenTitle)
                .tracking(BindleFont.screenTitleTracking)
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("binder.title")
            Spacer(minLength: 0)
            HeaderTextButton(title: "Edit") { isEditing = true }
                .accessibilityLabel("Edit binder")
                .accessibilityIdentifier("binder.edit")
        }
    }
}
