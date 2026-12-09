import SwiftData
import SwiftUI

/// The page builder (PRD: Builder). Grid centered with generous gaps, card
/// picker as a bottom sheet, one thin progress line, drag to move with
/// tap-to-move always available.
struct PageBuilderView: View {
    @Environment(\.modelContext) private var context
    @Environment(PriceStore.self) private var prices
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query private var allBinders: [Binder]
    @Bindable var page: Page

    @State private var pickerTarget: PickerTarget?
    @State private var actionSlot: Int?
    @State private var moveSource: Int?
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
                progressLine(grid.progress)
                if let moveSource {
                    moveBanner(from: moveSource)
                }
                gridView(grid)
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationTitle(page.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if !isReadOnly { toolbar(grid) } }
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

    // MARK: Pieces

    private func progressLine(_ progress: PageProgress) -> some View {
        let value = prices.value(of: page.grid)
        return VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            HStack {
                Text(progress.label)
                    .accessibilityIdentifier("builder.progress")
                if let total = value.totalLabel {
                    Text("· \(total)")
                }
                Spacer()
                if let cost = value.costLabel {
                    Text(cost).accessibilityIdentifier("builder.cost")
                }
            }
            .font(BindleFont.meta.monospacedDigit())
            .foregroundStyle(BindleColor.secondaryInk)
            if let note = value.coverageNote {
                Text(note)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            ProgressView(value: progress.fractionOwned)
                .tint(BindleColor.accent)
                .accessibilityHidden(true)
        }
    }

    private func moveBanner(from index: Int) -> some View {
        HStack {
            Text("Tap a pocket to move pocket \(index + 1) there")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.ink)
            Spacer()
            Button("Cancel") { moveSource = nil }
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

    @ToolbarContentBuilder
    private func toolbar(_ grid: PageGrid) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Layout", selection: Binding(get: { grid.layout }, set: { requestLayout($0, grid: grid) })) {
                    ForEach(PageLayout.allCases) { layout in
                        Text(layout.title).tag(layout)
                    }
                }
                Button(page.isPublic ? "Published" : "Publish", systemImage: "globe") { isPublishing = true }
                    .accessibilityIdentifier("builder.publish")
                Button("Rename page", systemImage: "pencil") {
                    draftTitle = page.title
                    isRenaming = true
                }
            } label: {
                Label("Page options", systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("builder.options")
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
        Button("Replace card") { pickerTarget = PickerTarget(index: index) }
        Button("Move") { moveSource = index }
        Button("Clear pocket", role: .destructive) { update { $0.clear(at: index) } }
        Button("Cancel", role: .cancel) {}
    }

    // MARK: Behavior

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
        } else if slot.isEmpty {
            pickerTarget = PickerTarget(index: index)
        } else {
            actionSlot = index
        }
    }

    private func requestLayout(_ layout: PageLayout, grid: PageGrid) {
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
