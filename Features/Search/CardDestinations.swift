import SwiftUI

/// Every public page with a card's Pokémon, or that exact printing.
struct CardPagesRoute: Hashable {
    let card: CardRef
}

/// The page of a card's set.
struct SetPageRoute: Hashable {
    let card: CardRef
}

extension EnvironmentValues {
    /// Opens a binder made on this screen, on top of the stack it is in.
    @Entry var openBinder: @MainActor (Binder) -> Void = { _ in }
}

extension View {
    /// Every screen reachable from a card. Put it on the root of each stack
    /// that shows card detail, and open these screens with
    /// `NavigationLink(value:)` only: a stack with a bound path puts a value
    /// pushed from a `NavigationLink { destination }` screen underneath it.
    /// `navigationDestination(item:)` does the same, so push onto the path instead.
    func cardDestinations(path: Binding<NavigationPath>) -> some View {
        let openBinder: @MainActor (Binder) -> Void = { path.wrappedValue.append($0) }
        return navigationDestination(for: CardRef.self) { CardDetailView(card: $0) }
            .navigationDestination(for: CardPagesRoute.self) { PagesWithCardList(card: $0.card) }
            .navigationDestination(for: SetPageRoute.self) {
                // Pushed screens don't get the root's environment.
                SetPageView(card: $0.card).environment(\.openBinder, openBinder)
            }
            .navigationDestination(for: Binder.self) { BinderDetailView(binder: $0) }
            .navigationDestination(for: Page.self) { PageBuilderView(page: $0) }
            .navigationDestination(for: PublicPage.self) { PublicPageView(page: $0) }
            .navigationDestination(for: CreatorRoute.self) { CreatorProfileView(username: $0.username) }
            .navigationDestination(for: PublicBinderRoute.self) { PublicBinderView(id: $0.id) }
            .environment(\.openBinder, openBinder)
    }
}
