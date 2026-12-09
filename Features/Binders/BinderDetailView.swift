import SwiftData
import SwiftUI

/// A binder's pages, each as a grid preview with progress.
struct BinderDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query private var allBinders: [Binder]
    @Bindable var binder: Binder

    @State private var deleting: Page?
    @State private var renaming: Page?
    @State private var draftTitle = ""

    private var store: BinderStore { BinderStore(context: context) }

    var body: some View {
        let pages = binder.orderedPages
        let readOnly = BinderAccess(binders: allBinders, isPro: pro.isPro).isReadOnly(binder)
        Group {
            if pages.isEmpty, readOnly {
                ReadOnlyBanner().padding(BindleSpacing.pageMargin)
            } else if pages.isEmpty {
                EmptyStateView(
                    title: "No pages yet",
                    message: "Add a page and start filling pockets.",
                    actionTitle: "Add page"
                ) { addPage() }
            } else {
                List {
                    if readOnly {
                        ReadOnlyBanner().listRowSeparator(.hidden)
                    }
                    if binder.completeSetID != nil {
                        CompleteSetHeader(binder: binder)
                    }
                    ForEach(pages) { page in
                        NavigationLink(value: page) {
                            PageRow(page: page)
                        }
                        .accessibilityIdentifier("page.\(page.title)")
                        .contextMenu { if !readOnly { menu(for: page) } }
                        .swipeActions {
                            // Deleting is always allowed, so a lapsed user can get back under the limit.
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
                            if !readOnly {
                                Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(page) }
                            }
                        }
                    }
                    .onMove(perform: readOnly ? nil : { (source: IndexSet, destination: Int) in
                        store.reorder(pages, from: source, to: destination)
                    })
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(BindleColor.background)
        .navigationTitle(binder.title)
        .toolbar {
            if !readOnly {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add page", systemImage: "plus") { addPage() }
                        .accessibilityIdentifier("binder.addPage")
                }
            }
            if !pages.isEmpty, !readOnly {
                ToolbarItem(placement: .secondaryAction) { EditButton() }
            }
        }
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

    private func addPage() {
        store.addPage(to: binder)
        analytics.track(.pageCreated)
    }

    @ViewBuilder
    private func menu(for page: Page) -> some View {
        Button("Rename", systemImage: "pencil") {
            draftTitle = page.title
            renaming = page
        }
        Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(page) }
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
    }
}

private struct PageRow: View {
    let page: Page

    var body: some View {
        let grid = page.grid
        HStack(spacing: BindleSpacing.sm) {
            PagePreview(grid: grid).frame(width: 96)
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text(page.title)
                    .font(BindleFont.body.weight(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(grid.layout.title) · \(grid.progress.label)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                ProgressView(value: grid.progress.fractionOwned)
                    .tint(BindleColor.accent)
                    .frame(maxWidth: 120)
            }
        }
        .padding(.vertical, BindleSpacing.xxs)
    }
}

/// Master-set progress: owned, total, percentage, missing, cost to complete
/// with price coverage, and exactly what's included (PRD: Master sets).
struct CompleteSetHeader: View {
    let binder: Binder
    @Environment(PriceStore.self) private var prices
    @Environment(\.analytics) private var analytics

    var body: some View {
        let grids = binder.pages.map(\.grid)
        let progress = binder.progress
        let value = PageValue(adding: grids.map { prices.value(of: $0) })
        let total = progress.filled
        let percent = total == 0 ? 0 : Int((Double(progress.owned) / Double(total) * 100).rounded(.down))
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("\(progress.owned) of \(total) · \(percent)%")
                .font(BindleFont.title.monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("masterSet.progress")
            ProgressView(value: progress.fractionOwned).tint(BindleColor.accent)
            Text("\(progress.wanted) missing · \(value.costLabel ?? (progress.wanted == 0 ? "complete" : "no price data"))")
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            if let note = value.coverageNote {
                Text(note).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
            Text("Main set: \(binder.completeSetCardCount ?? total) cards. Reverse holos and other variants aren't included.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
        }
        .padding(.vertical, BindleSpacing.xs)
        .task(id: binder.id) {
            analytics.track(.costToCompleteViewed, ["set": binder.completeSetID ?? ""])
            await prices.load(grids.flatMap(\.cards))
        }
    }
}
