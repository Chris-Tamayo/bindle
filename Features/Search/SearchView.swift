import SwiftUI

/// Phase 0 placeholder. Card search arrives in Phase 2, page results in Phase 4.
struct SearchView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "Search a card",
                message: "Find binder pages that include any card, like Entei."
            )
            .navigationTitle("Search")
        }
    }
}

#Preview {
    SearchView()
}
