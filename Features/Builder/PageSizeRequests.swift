import SwiftUI

/// Changing a standalone page's size: asks first when cards would move to
/// the card bank, and says so when the bank is too full to take them.
private struct PageSizeRequests: ViewModifier {
    let page: Page
    @Binding var request: PageLayout?
    @Environment(\.modelContext) private var context
    @State private var confirming: PageLayout?
    @State private var bankFull = false

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, layout in
                guard let layout else { return }
                request = nil
                guard layout != page.grid.layout else { return }
                if page.grid.cardsLost(changingTo: layout) > 0 {
                    confirming = layout
                } else {
                    apply(layout)
                }
            }
            .confirmSheet(item: $confirming) { layout in
                ConfirmPrompt(
                    title: "Switch to \(layout.title)?",
                    message: page.grid.layoutWarning(changingTo: layout),
                    actions: [ConfirmAction("Switch to \(layout.title)") { apply(layout) }]
                )
            }
            .alert("Page size not changed", isPresented: $bankFull) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The card bank is too full to take the cards that wouldn't fit. Remove some bank cards first.")
            }
    }

    private func apply(_ layout: PageLayout) {
        bankFull = !BinderStore(context: context).setPageLayout(layout, for: page)
    }
}

extension View {
    func pageSizeRequests(_ page: Page, request: Binding<PageLayout?>) -> some View {
        modifier(PageSizeRequests(page: page, request: request))
    }
}
