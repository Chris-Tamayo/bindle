import SwiftUI

/// Every public page with a card's Pokémon, or that exact printing.
struct CardPagesRoute: Hashable {
    let card: CardRef
}

/// The page of a card's set.
struct SetPageRoute: Hashable {
    let card: CardRef
}

extension View {
    /// Every screen reachable from a card. Put it on the root of each stack
    /// that shows card detail, and open these screens with
    /// `NavigationLink(value:)` only: a stack with a bound path puts a value
    /// pushed from a `NavigationLink { destination }` screen underneath it.
    /// `navigationDestination(item:)` does the same, so push onto the path instead.
    func cardDestinations() -> some View {
        navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: CardPagesRoute.self) { PagesWithCardList(card: $0.card) }
            .navigationDestination(for: SetPageRoute.self) { SetPageView(card: $0.card) }
            .navigationDestination(for: Page.self) { PageBuilderView(page: $0) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
    }
}
