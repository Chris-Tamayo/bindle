import SwiftUI

/// The text field on both username screens. An x at the end clears it, so
/// trying another name starts from blank (Chris, 2026-12-24).
struct UsernameField: View {
    let prompt: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let identifier: String

    var body: some View {
        HStack(spacing: 0) {
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused(isFocused)
                .padding(.vertical, BindleSpacing.row)
                .padding(.leading, BindleSpacing.sm)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button {
                    text = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(BindleIcon.row)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear username")
                .accessibilityIdentifier("\(identifier).clear")
            }
        }
        .frame(minHeight: BindleMetrics.fieldHeight)
    }
}
