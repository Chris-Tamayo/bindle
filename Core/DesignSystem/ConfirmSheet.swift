import SwiftUI

/// A yes/no question that slides up from the bottom edge, as tall as its text:
/// title, one line, the confirming button, then Cancel as plain text
/// (owner, 2026-12-22). Show it with `.confirmSheet`, not on its own.
private struct ConfirmSheet: View {
    let title: String
    let message: String
    let confirmTitle: String
    let onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// The content's own height; the first value only shows until it is measured.
    @State private var height: CGFloat = 240

    var body: some View {
        // Scrolls only when large text makes it taller than the screen.
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                    Text(title)
                        .font(BindleFont.title)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: BindleSpacing.xs) {
                    Button {
                        dismiss()
                        onConfirm()
                    } label: {
                        Text(confirmTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("confirmSheet.confirm")
                    Button { dismiss() } label: {
                        Text("Cancel").frame(maxWidth: .infinity)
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

extension View {
    /// Asks before an action in a sheet from the bottom edge. Swiping it down,
    /// tapping outside and Cancel all leave things as they were.
    func confirmSheet(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String,
        confirmTitle: String,
        onConfirm: @escaping () -> Void
    ) -> some View {
        sheet(isPresented: isPresented) {
            ConfirmSheet(title: title, message: message, confirmTitle: confirmTitle, onConfirm: onConfirm)
        }
    }
}
