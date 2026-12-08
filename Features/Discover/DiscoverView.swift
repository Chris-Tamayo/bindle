import SwiftUI

/// Phase 0 placeholder. Shuffle feed arrives in Phase 4.
struct DiscoverView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "Nothing to shuffle yet",
                message: "Binder pages from other collectors will appear here."
            )
            .navigationTitle("Discover")
        }
    }
}

#Preview {
    DiscoverView()
}
