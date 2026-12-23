import SwiftUI

/// Asks before emptying the page, then offers Undo.
private struct ClearPagePrompt: ViewModifier {
    let page: Page
    @Binding var isAsking: Bool
    @Environment(\.modelContext) private var context
    @State private var cleared: ClearedPage?
    @State private var toast: UndoToastContent?

    func body(content: Content) -> some View {
        content
            .confirmSheet(isPresented: $isAsking) {
                ConfirmPrompt(
                    title: "Clear this page?", message: page.clearMessage,
                    actions: [ConfirmAction("Clear page") { clear() }]
                )
            }
            .undoToast($toast) {
                if let cleared { BinderStore(context: context).undo(cleared, on: page) }
                cleared = nil
            }
            // An edit after clearing ends the Undo, which would overwrite it.
            .onChange(of: page.grid.cards.count) { _, count in
                if count > 0 { toast = nil }
            }
    }

    private func clear() {
        cleared = BinderStore(context: context).clear(page)
        toast = UndoToastContent(message: "Page cleared")
    }
}

extension View {
    func clearPagePrompt(_ page: Page, isAsking: Binding<Bool>) -> some View {
        modifier(ClearPagePrompt(page: page, isAsking: isAsking))
    }
}
