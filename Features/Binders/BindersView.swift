import SwiftUI

/// Phase 0 placeholder. The local builder arrives in Phase 1.
struct BindersView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: BindleSpacing.md) {
                GridMark(size: 72)
                EmptyStateView(
                    title: "Start your first binder",
                    message: "Plan a 4, 9 or 12-pocket page. No account needed."
                )
                .frame(maxHeight: 200)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BindleColor.background)
            .navigationTitle("Binders")
        }
    }
}

#Preview {
    BindersView()
}
