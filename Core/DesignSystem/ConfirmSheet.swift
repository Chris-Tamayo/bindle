import SwiftUI

/// One choice on a confirm sheet, such as "Sign out" or "Delete page".
struct ConfirmAction {
    let title: String
    let perform: () -> Void

    init(_ title: String, perform: @escaping () -> Void) {
        self.title = title
        self.perform = perform
    }
}

/// What a confirm sheet asks. The first action is the solid button; any others
/// are outlined; Cancel is always last, as plain text.
struct ConfirmPrompt {
    let title: String
    var message: String?
    let actions: [ConfirmAction]
    var cancelTitle = "Cancel"
}

/// A question that slides up from the bottom edge, as tall as its text
/// (owner, 2026-12-22). Show it with `.confirmSheet`, not on its own.
private struct ConfirmSheet: View {
    let prompt: ConfirmPrompt
    let choose: (ConfirmAction) -> Void

    @Environment(\.dismiss) private var dismiss
    /// The content's own height; the first value only shows until it is measured.
    @State private var height: CGFloat = 240

    var body: some View {
        // Scrolls only when large text makes it taller than the screen.
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                    Text(prompt.title)
                        .font(BindleFont.title)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let message = prompt.message {
                        Text(message)
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: BindleSpacing.xs) {
                    ForEach(Array(prompt.actions.enumerated()), id: \.offset) { index, action in
                        Button {
                            choose(action)
                            dismiss()
                        } label: {
                            Text(action.title).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(kind: index == 0 ? .primary : .secondary))
                        .accessibilityIdentifier(index == 0 ? "confirmSheet.confirm" : "confirmSheet.option\(index)")
                    }
                    Button { dismiss() } label: {
                        Text(prompt.cancelTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PlainTextButtonStyle())
                    .accessibilityIdentifier("confirmSheet.cancel")
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.top, BindleSpacing.lg)
            .padding(.bottom, BindleSpacing.xs)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        // Solid, so the screen behind never shows through.
        .presentationBackground(BindleColor.background)
    }
}

/// Runs the chosen action once the sheet has gone, so an action can show
/// another sheet or alert, or delete what the sheet was about.
private struct ConfirmSheetModifier<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let prompt: (Item) -> ConfirmPrompt
    @State private var chosen: ConfirmAction?

    func body(content: Content) -> some View {
        content.sheet(item: $item, onDismiss: {
            let action = chosen
            chosen = nil
            action?.perform()
        }, content: { item in
            ConfirmSheet(prompt: prompt(item)) { chosen = $0 }
        })
    }
}

/// Stands in for an item when a sheet is shown by a Bool.
private struct Asked: Identifiable {
    let id = 0
}

extension View {
    /// Asks about `item` in a sheet from the bottom edge. Swiping it down,
    /// tapping outside and Cancel all leave things as they were.
    func confirmSheet<Item: Identifiable>(
        item: Binding<Item?>, prompt: @escaping (Item) -> ConfirmPrompt
    ) -> some View {
        modifier(ConfirmSheetModifier(item: item, prompt: prompt))
    }

    func confirmSheet(isPresented: Binding<Bool>, prompt: @escaping () -> ConfirmPrompt) -> some View {
        confirmSheet(item: Binding<Asked?>(
            get: { isPresented.wrappedValue ? Asked() : nil },
            set: { isPresented.wrappedValue = $0 != nil }
        )) { _ in prompt() }
    }
}
