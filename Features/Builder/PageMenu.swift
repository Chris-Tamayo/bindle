import SwiftUI

/// The page's name, centered above the pockets with a pencil, and its place in
/// the binder under it. Tap it to rename the page. A copied page's credit
/// comes last.
struct PageTitle: View {
    let heading: BuilderTitle
    let creator: String?
    let rename: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: rename) {
                VStack(spacing: BindleSpacing.tight) {
                    HStack(alignment: .firstTextBaseline, spacing: BindleSpacing.xs) {
                        // Balances the pencil, so the name itself is centered.
                        pencil.hidden()
                        Text(heading.title)
                            .font(BindleFont.title)
                            .tracking(BindleTracking.title)
                            .foregroundStyle(BindleColor.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        pencil
                    }
                    if let subtitle = heading.subtitle {
                        Text(subtitle)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Renames the page")
            .accessibilityIdentifier("builder.title")
            if let creator {
                // Attribution stays while the page is derived from the source (PRD: Copy flow).
                Text("Inspired by @\(creator)")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("builder.credit")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var pencil: some View {
        Image(systemName: "pencil")
            .font(BindleIcon.row)
            .foregroundStyle(BindleColor.secondaryInk)
            .accessibilityHidden(true)
    }
}

/// The page's ••• menu: share a link, make the page public or private,
/// export a picture, edit the binder (or, for a page outside a binder, its
/// own size), undo every change made since the page was opened, and clear the
/// page.
struct PageOptionsMenu: View {
    let page: Page
    let history: PageHistory
    /// A size picked for a standalone page; the builder confirms and applies it.
    @Binding var requestedLayout: PageLayout?
    let clear: () -> Void

    @Environment(\.modelContext) private var context
    @State private var sheet: Sheet?
    @State private var isExporting = false

    private enum Sheet: String, Identifiable {
        case share, publish, editBinder
        var id: String { rawValue }
    }

    var body: some View {
        Menu {
            Button("Share link", systemImage: "link") { sheet = .share }
                .accessibilityIdentifier("builder.share")
            // Master set pages stay out of Discover: everyone's would look the same.
            if !page.isSetPage || page.isPublic {
                Button(page.isPublic ? "Make private" : "Make public",
                       systemImage: page.isPublic ? "lock" : "globe") { sheet = .publish }
                    .accessibilityIdentifier("builder.publish")
            }
            Button("Export image", systemImage: "photo") { export() }
                .disabled(isExporting)
                .accessibilityIdentifier("builder.export")
            if page.binder != nil {
                Button("Edit binder", systemImage: "pencil") { sheet = .editBinder }
                    .accessibilityIdentifier("builder.editBinder")
            }
            if page.binder == nil {
                // A standalone page keeps its own size; a binder's pages follow the binder.
                Picker(selection: Binding(get: { page.grid.layout }, set: { requestedLayout = $0 })) {
                    ForEach(PageLayout.allCases) { Text($0.title).tag($0) }
                } label: {
                    Label("Page size", systemImage: "square.grid.3x3")
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("builder.pageSize")
            }
            Button("Undo all changes", systemImage: "arrow.uturn.backward") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    history.undoAll(on: page, store: BinderStore(context: context))
                }
            }
            .disabled(!history.canUndoAll)
            .accessibilityIdentifier("builder.undoAll")
            // A master set's pages are the set, in order.
            if !page.isSetPage {
                Button("Clear page", systemImage: "eraser", role: .destructive, action: clear)
                    .disabled(page.grid.cards.isEmpty)
                    .accessibilityIdentifier("builder.clear")
            }
        } label: {
            HeaderIcon(systemImage: isExporting ? "hourglass" : "ellipsis")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page options")
        .accessibilityIdentifier("builder.options")
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .share: ShareLinkSheet(target: .page(page))
            case .publish: PublishSheet(page: page)
            case .editBinder:
                if let binder = page.binder { EditBinderSheet(binder: binder) }
            }
        }
    }

    private func export() {
        isExporting = true
        Task {
            await PageImageExport.share(page)
            isExporting = false
        }
    }
}
