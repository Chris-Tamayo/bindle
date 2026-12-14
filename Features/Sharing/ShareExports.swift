import SwiftUI
import UIKit

/// Sharing without a link, under the link in the share sheet (PRD v1.4 D):
/// a page as a picture, a binder as a CSV checklist. Free, and no account
/// needed: nothing leaves the phone until the user picks where it goes.
struct ShareExports: View {
    let target: ShareTarget

    @State private var imageFile: SharedFile?
    @State private var isRendering = false

    struct SharedFile: Identifiable {
        let url: URL
        var id: URL { url }
    }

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
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .disabled(isRendering)
                .accessibilityIdentifier("share.image")
                note("A picture of the page with its title and cards, for a chat or a post.")
            case .binder(let binder):
                let checklist = BinderChecklist(binder: binder)
                ShareLink(item: checklist, preview: SharePreview(checklist.fileName)) {
                    Text("Export checklist").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .accessibilityIdentifier("share.checklist")
                note("Every card as a spreadsheet: page, pocket, set, number, name and owned or wanted.")
            }
        }
        .sheet(item: $imageFile) { file in
            ActivityView(items: [file.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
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
        let grid = page.grid
        let images = await PageImageExport.loadImages(for: grid)
        let exported = ExportedPage(title: page.title, binderTitle: page.binder?.title,
                                    creator: page.sourceCreatorUsername, grid: grid, images: images)
        if let url = try? PageImageExport.file(for: exported) { imageFile = SharedFile(url: url) }
    }
}

extension BinderChecklist {
    init(binder: Binder) {
        self.init(binderTitle: binder.title, pages: binder.orderedPages.map { Page(title: $0.title, grid: $0.grid) })
    }
}

/// The system share sheet for a file made on demand. `ShareLink` needs its
/// item up front; this is shown once the picture is ready.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
