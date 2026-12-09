import SwiftData
import SwiftUI

/// A binder's pages, each as a grid preview with progress.
struct BinderDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var binder: Binder

    @State private var deleting: Page?
    @State private var renaming: Page?
    @State private var draftTitle = ""

    private var store: BinderStore { BinderStore(context: context) }

    var body: some View {
        let pages = binder.orderedPages
        Group {
            if pages.isEmpty {
                EmptyStateView(
                    title: "No pages yet",
                    message: "Add a page and start filling pockets.",
                    actionTitle: "Add page"
                ) { store.addPage(to: binder) }
            } else {
                List {
                    ForEach(pages) { page in
                        NavigationLink(value: page) {
                            PageRow(page: page)
                        }
                        .accessibilityIdentifier("page.\(page.title)")
                        .contextMenu { menu(for: page) }
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
                            Button("Duplicate", systemImage: "plus.square.on.square") { store.duplicate(page) }
                        }
                    }
                    .onMove { source, destination in
                        BinderStore.reorder(pages, from: source, to: destination) { $0.sortOrder = $1 }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(BindleColor.background)
        .navigationTitle(binder.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add page", systemImage: "plus") { store.addPage(to: binder) }
                    .accessibilityIdentifier("binder.addPage")
            }
            if !pages.isEmpty {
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
