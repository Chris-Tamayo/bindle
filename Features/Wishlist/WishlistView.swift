import SwiftUI

/// Phase 0 placeholder. Wishlist arrives in Phase 6.
struct WishlistView: View {
    var body: some View {
        NavigationStack {
            EmptyStateView(
                title: "Your wishlist is empty",
                message: "Wanted cards from your pages will show up here with their cost to complete."
            )
            .navigationTitle("Wishlist")
        }
    }
}

#Preview {
    WishlistView()
}
