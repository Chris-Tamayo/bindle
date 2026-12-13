import SwiftUI

/// A short confirmation along the bottom with an Undo, e.g. "Moved Charizard ex
/// to Owned · Undo". Square, surface fill, 1pt field border; goes after a few
/// seconds. VoiceOver reads it when it appears.
struct UndoToastContent: Equatable, Identifiable {
    var id = UUID()
    let message: String
    var canUndo = true
}

private struct UndoToastModifier: ViewModifier {
    @Binding var toast: UndoToastContent?
    let onUndo: () -> Void
    /// Long enough to read and reach the button.
    static let duration: Duration = .seconds(5)

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let toast {
                HStack(spacing: BindleSpacing.sm) {
                    Text(toast.message)
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("toast.message")
                    if toast.canUndo {
                        Button("Undo") {
                            onUndo()
                            self.toast = nil
                        }
                        .font(BindleFont.body(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
                        .accessibilityIdentifier("toast.undo")
                    }
                }
                .padding(.leading, BindleSpacing.sm)
                .padding(.trailing, BindleSpacing.xs)
                .padding(.vertical, BindleSpacing.xxs)
                .background(Rectangle().fill(BindleColor.surface))
                .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
                .padding(.horizontal, BindleSpacing.sm)
                .padding(.bottom, BindleSpacing.xs)
                .task(id: toast.id) {
                    AccessibilityNotification.Announcement(toast.message).post()
                    // A cancelled wait (the view under the toast was rebuilt, as when a
                    // scan review goes back to the camera) is not a timeout: keep the toast.
                    do { try await Task.sleep(for: Self.duration) } catch { return }
                    if self.toast?.id == toast.id { self.toast = nil }
                }
            }
        }
    }
}

extension View {
    /// Shows `toast` with an Undo button until it times out or is undone.
    func undoToast(_ toast: Binding<UndoToastContent?>, onUndo: @escaping () -> Void) -> some View {
        modifier(UndoToastModifier(toast: toast, onUndo: onUndo))
    }
}
