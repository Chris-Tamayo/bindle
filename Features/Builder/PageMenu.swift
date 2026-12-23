import SwiftUI

/// The page's title at the top of the builder: the page's name, with its
/// place in the binder under it. Tap it to rename the page.
struct PageTitleButton: View {
    let heading: BuilderTitle
    let rename: () -> Void

    var body: some View {
        Button(action: rename) {
            VStack(spacing: 0) {
                HStack(spacing: BindleSpacing.xxs) {
                    Text(heading.title)
                        .font(.inter(.headline))
                        .foregroundStyle(BindleColor.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.inter(.caption2, .semibold))
                        .foregroundStyle(BindleColor.secondaryInk)
                        .accessibilityHidden(true)
                }
                if let subtitle = heading.subtitle {
                    Text(subtitle)
                        .font(.inter(.caption))
                        .foregroundStyle(BindleColor.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Renames the page")
        .accessibilityIdentifier("builder.title")
    }
}

/// The page's ••• menu: share a link, make the page public or private,
/// export a picture, edit the binder (or, for a page outside a binder, its
/// own size), and clear the page. Each opens its own sheet.
struct PageOptionsMenu: View {
    let page: Page
    /// A size picked for a standalone page; the builder confirms and applies it.
    @Binding var requestedLayout: PageLayout?
    let clear: () -> Void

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
