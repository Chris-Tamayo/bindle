import SwiftUI
import UIKit

/// The system share sheet for items made on demand (a rendered page image).
/// `ShareLink` needs its item up front; this one is shown once it's ready.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Renders `page` when `isPresented` turns on, then shows the share sheet
/// with the PNG. A brief progress sheet covers the render.
struct PageImageShareModifier: ViewModifier {
    let page: Page
    @Binding var isPresented: Bool
    @State private var file: SharedFile?

    struct SharedFile: Identifiable {
        let url: URL
        var id: URL { url }
    }

    func body(content: Content) -> some View {
        content
            .task(id: isPresented) {
                guard isPresented else { return }
                let grid = page.grid
                let images = await PageImageExport.loadImages(for: grid)
                let exported = ExportedPage(title: page.title, binderTitle: page.binder?.title,
                                            creator: page.sourceCreatorUsername, grid: grid, images: images)
                isPresented = false
                if let url = try? PageImageExport.file(for: exported) { file = SharedFile(url: url) }
            }
            .sheet(item: $file) { file in
                ActivityView(items: [file.url])
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
    }
}

extension View {
    func pageImageShare(_ page: Page, isPresented: Binding<Bool>) -> some View {
        modifier(PageImageShareModifier(page: page, isPresented: isPresented))
    }
}
