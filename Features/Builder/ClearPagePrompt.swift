import SwiftUI

/// Asks before emptying the page, then offers Undo.
private struct ClearPagePrompt: ViewModifier {
    let page: Page
    let history: PageHistory
    @Binding var isAsking: Bool
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .confirmSheet(isPresented: $isAsking) {
                ConfirmPrompt(
                    title: "Clear this page?", message: page.clearMessage,
                    actions: [ConfirmAction("Clear page") {
                        BinderStore(context: context).clear(page)
                        history.record(page)
                        history.offerUndo("Page cleared")
                    }]
                )
            }
    }
}

extension View {
    func clearPagePrompt(_ page: Page, history: PageHistory, isAsking: Binding<Bool>) -> some View {
        modifier(ClearPagePrompt(page: page, history: history, isAsking: isAsking))
    }
}
