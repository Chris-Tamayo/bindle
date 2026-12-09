import SwiftData
import SwiftUI

/// The binder page (PRD: Builder), redesigned to the minimalist mock: the
/// grid on a white sheet, page dots to move through the binder, a progress
/// line, and a floating bar with pockets per page, rearrange and Add card.
/// Swipe sideways or tap a dot to change page.
struct PageBuilderView: View {
    let page: Page
    @State private var current: Page?

    var body: some View {
        let shown = current ?? page
        PageEditor(page: shown, pages: page.binder?.orderedPages ?? [page]) { current = $0 }
            .id(shown.id)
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
    let select: (Page) -> Void

    @State private var pickerTarget: PickerTarget?
    @State private var actionSlot: Int?
    @State private var moveSource: Int?
    @State private var isRearranging = false
    @State private var pendingLayout: PageLayout?
    @State private var isRenaming = false
    @State private var isPublishing = false
    @State private var draftTitle = ""
    @State private var buyCard: CardRef?

    private struct PickerTarget: Identifiable {
        let index: Int
        var id: Int { index }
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
                    moveBanner
                }
                gridView(grid)
                if pages.count > 1 {
                    PageDots(count: pages.count, selected: pageIndex) { select(pages[$0]) }
                }
                progressBlock(grid.progress)
            }
            .padding(.horizontal, BindleSpacing.md)
            .padding(.top, BindleSpacing.sm)
            .padding(.bottom, BindleSpacing.lg)
        }
        .simultaneousGesture(swipeBetweenPages)
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom) {
            if !isReadOnly { bottomBar(grid).dynamicTypeSize(...DynamicTypeSize.xxxLarge) } // one row, like the tab bar
        }
        .sheet(item: $pickerTarget) { target in
            CardPickerSheet(cardsOnPage: Set(grid.cards.map(\.id))) { card in
                update { $0.setCard(card, at: target.index) }
            }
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
                    .font(.headline)
                    .foregroundStyle(BindleColor.ink)
                    .lineLimit(1)
                if let subtitle = heading.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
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
                    Text(page.isPublic ? "Published" : "Publish")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Capsule().fill(BindleColor.hairline))
                } primaryAction: {
                    isPublishing = true
                }
                .accessibilityIdentifier("builder.options")
                .accessibilityHint("Hold for rename")
            }
        }
    }

    private func progressBlock(_ progress: PageProgress) -> some View {
        let value = prices.value(of: page.grid)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(progress.pageLabel)
                    .font(BindleFont.meta.weight(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("builder.progress")
                Spacer()
                Text(progress.remainingLabel)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .monospacedDigit()
            ProgressView(value: progress.fractionOfPage)
                .tint(BindleColor.accent)
                .accessibilityHidden(true)
            if value.totalLabel != nil || value.costLabel != nil {
                HStack {
                    if let total = value.totalLabel { Text("Page value \(total)") }
                    Spacer()
                    if let cost = value.costLabel {
                        Text(cost).accessibilityIdentifier("builder.cost")
                    }
                }
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            }
            if let note = value.coverageNote {
                Text(note)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
    }

    private var moveBanner: some View {
        HStack {
            Text(moveSource.map { "Tap a pocket to move pocket \($0 + 1) there" } ?? "Tap a card to move it")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.ink)
            Spacer()
            Button("Done") {
                moveSource = nil
                isRearranging = false
            }
            .font(BindleFont.meta.weight(.semibold))
            .frame(minHeight: BindleMetrics.minTapTarget)
        }
        .padding(.horizontal, BindleSpacing.sm)
        .background(Capsule().fill(BindleColor.surface))
        .overlay(Capsule().strokeBorder(BindleColor.hairline))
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
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(BindleColor.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(BindleColor.hairline))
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

    private func layoutPicker(_ grid: PageGrid) -> some View {
        HStack(spacing: 2) {
            ForEach(PageLayout.allCases) { layout in
                Button { requestLayout(layout, grid: grid) } label: {
                    Text("\(layout.capacity)")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(grid.layout == layout ? BindleColor.ink : BindleColor.secondaryInk)
                        .frame(width: 44, height: 44)
                        .background(Capsule().fill(grid.layout == layout ? BindleColor.ink.opacity(0.07) : .clear).frame(height: 40))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(layout.capacity) pockets per page")
                .accessibilityAddTraits(grid.layout == layout ? .isSelected : [])
                .accessibilityIdentifier("builder.layout.\(layout.capacity)")
            }
        }
    }

    /// Floating capsule: pockets per page, rearrange, Add card.
    private func bottomBar(_ grid: PageGrid) -> some View {
        HStack(spacing: 0) {
            layoutPicker(grid)
            Spacer(minLength: BindleSpacing.xs)
            Button {
                moveSource = nil
                isRearranging.toggle()
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.body.weight(.medium))
                    .foregroundStyle(isRearranging ? BindleColor.background : BindleColor.ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(isRearranging ? BindleColor.accent : .clear))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rearrange pockets")
            .accessibilityAddTraits(isRearranging ? .isSelected : [])
            Spacer(minLength: BindleSpacing.xs)
            Button {
                if let index = grid.slots.firstIndex(where: \.isEmpty) { pickerTarget = PickerTarget(index: index) }
            } label: {
                Label("Add card", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize()
                    .foregroundStyle(BindleColor.background)
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .background(Capsule().fill(BindleColor.accent))
            }
            .buttonStyle(.plain)
            .disabled(!grid.slots.contains(where: \.isEmpty))
            .opacity(grid.slots.contains(where: \.isEmpty) ? 1 : 0.5)
            .layoutPriority(1)
            .accessibilityIdentifier("builder.addCard")
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(minHeight: 60)
        .background(Capsule().fill(.regularMaterial))
        .overlay(Capsule().strokeBorder(BindleColor.ink.opacity(0.08)))
        .padding(.horizontal, BindleSpacing.md)
        .padding(.bottom, BindleSpacing.xs)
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
        Button("Replace card") { pickerTarget = PickerTarget(index: index) }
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
            pickerTarget = PickerTarget(index: index)
        } else {
            actionSlot = index
        }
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
