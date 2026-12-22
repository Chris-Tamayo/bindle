import SwiftData
import SwiftUI

/// Where a page scan's cards go: a new page in one of your binders (the
/// usual case: you scanned a page you have), or an existing page. Free
/// binders hold 40 pages; a full one opens the paywall.
struct PageScanDestinationSheet: View {
    let layout: PageLayout
    let onPick: (Page) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder) private var binders: [Binder]
    @State private var showPaywall = false

    private var access: BinderAccess { BinderAccess(binders: binders, isPro: pro.isPro) }
    private var editable: [Binder] { binders.filter { !access.isReadOnly($0) } }

    var body: some View {
        NavigationStack {
            List {
                if editable.isEmpty {
                    Button("New page in a new binder", systemImage: "plus") { newBinder() }
                        .accessibilityIdentifier("pageScanTo.newBinder")
                }
                ForEach(editable) { binder in
                    Section(binder.title) {
                        Button("New \(binder.pageLayout.title) page in \(binder.title)", systemImage: "plus") { newPage(in: binder) }
                            .accessibilityIdentifier("pageScanTo.new.\(binder.title)")
                        ForEach(binder.orderedPages) { page in
                            Button { pick(page) } label: { row(page) }
                                .disabled(page.grid.slots.allSatisfy { !$0.isEmpty }
                                          && !page.grid.slots.contains { $0.state == .wanted })
                                .accessibilityIdentifier("pageScanTo.page.\(page.title)")
                        }
                    }
                }
            }
            .navigationTitle("Add to a page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
        }
        .presentationBackground(BindleColor.background)
    }

    private func row(_ page: Page) -> some View {
        HStack(spacing: BindleSpacing.sm) {
            PagePreview(grid: page.grid).frame(width: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).foregroundStyle(BindleColor.ink)
                let free = page.grid.slots.filter(\.isEmpty).count
                Text("\(page.grid.layout.title) · \(free == 0 ? "Full" : "\(free) empty pocket\(free == 1 ? "" : "s")")")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
    }

    private func newPage(in binder: Binder) {
        guard access.canAddPages(to: binder) else {
            showPaywall = true
            return
        }
        // Pages follow their binder's size; the scan's cards fill it pocket by pocket.
        let page = BinderStore(context: context).addPage(to: binder)
        analytics.track(.pageCreated, ["from": "page_scan"])
        pick(page)
    }

    private func newBinder() {
        guard access.canCreate else {
            showPaywall = true
            return
        }
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: "Scanned", layout: layout)
        analytics.track(.binderCreated, ["from": "page_scan"])
        let page = store.addPage(to: binder, layout: layout)
        pick(page)
    }

    private func pick(_ page: Page) {
        onPick(page)
        dismiss()
    }
}
