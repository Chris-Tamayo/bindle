import SwiftData
import SwiftUI
import UIKit

/// Sharing without a link, under the link in the share sheet (PRD v1.4 D):
/// a page as a picture, a binder as a CSV checklist. Free, and no account
/// needed: nothing leaves the phone until the user picks where it goes.
struct ShareExports: View {
    let target: ShareTarget

    @State private var isRendering = false

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.row) {
            Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
            EyebrowLabel("Without a link")
            switch target {
            case .page(let page):
                Button { Task { await shareImage(of: page) } } label: {
                    HStack(spacing: BindleSpacing.xs) {
                        if isRendering { ProgressView() }
                        Text(isRendering ? "Making the picture…" : "Share page image")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .plain))
                .disabled(isRendering)
                .accessibilityIdentifier("share.image")
                note("A picture of the page with its title and cards, for a chat or a post.")
            case .binder(let binder):
                let checklist = BinderChecklist(binder: binder)
                ShareLink(item: checklist, preview: SharePreview(checklist.fileName)) {
                    Text("Export checklist").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .plain))
                .accessibilityIdentifier("share.checklist")
                note("Every card as a spreadsheet: page, pocket, set, number, name, owned or wanted, copies and condition.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func shareImage(of page: Page) async {
        isRendering = true
        defer { isRendering = false }
        await PageImageExport.share(page)
    }
}

extension PageImageExport {
    /// Draws the page and opens the share sheet with the picture.
    @MainActor
    static func share(_ page: Page) async {
        let grid = page.grid
        let images = await loadImages(for: grid)
        let exported = ExportedPage(title: page.title, binderTitle: page.binder?.title,
                                    creator: page.sourceCreatorUsername, grid: grid,
                                    background: page.binder?.pageBackground ?? .standard, images: images)
        if let url = try? file(for: exported) { SystemShareSheet.present([url]) }
    }
}

extension BinderChecklist {
    init(binder: Binder) {
        self.init(binderTitle: binder.title, pages: binder.orderedPages.map { Page(title: $0.title, grid: $0.grid) })
        if let context = binder.modelContext {
            let records = CopiesRecord.byPrinting((try? context.fetch(FetchDescriptor<OwnedCopies>())) ?? [])
            let grids = ((try? context.fetch(FetchDescriptor<SwiftDataPage>())) ?? []).map(\.grid)
            library = Self.library(records: records, grids: grids)
        }
    }

    /// Extra copies are the library's count less every pocket, in any binder, that holds the printing.
    static func library(records: [String: CopiesRecord], grids: [PageGrid]) -> [String: Library] {
        var pockets: [String: Int] = [:]
        for slot in grids.flatMap(\.slots) where slot.state == .owned {
            if let card = slot.card { pockets[card.printingKey, default: 0] += 1 }
        }
        var library: [String: Library] = [:]
        for (key, record) in records {
            let held = pockets[key] ?? 0
            let copies = CopiesRecord.copies(recorded: record.quantity, pockets: held)
            library[key] = Library(copies: copies, extraCopies: max(copies - max(held, 1), 0), condition: record.condition)
        }
        return library
    }
}

private typealias SwiftDataPage = Bindle.Page

/// The system share sheet for a file made on demand. `ShareLink` needs its
/// item up front, and a share sheet wrapped in a SwiftUI sheet shows up
/// empty, so this presents it from the top view controller, as UIKit does.
@MainActor
enum SystemShareSheet {
    static func present(_ items: [Any]) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // iPad shows it as a popover from the middle of the screen.
        controller.popoverPresentationController?.sourceView = top.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY,
                                                                      width: 0, height: 0)
        top.present(controller, animated: true)
    }
}
