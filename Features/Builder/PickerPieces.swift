import SwiftUI

/// Number badge on a selected card, like the photo picker.
struct PickBadge: View {
    let number: Int?

    var body: some View {
        ZStack {
            if let number {
                Text("\(number)")
                    .font(.inter(.caption2, .bold).monospacedDigit())
                    .foregroundStyle(BindleColor.background)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(BindleColor.ink))
                    .overlay(Circle().strokeBorder(BindleColor.background, lineWidth: 2))
            } else {
                Circle()
                    .strokeBorder(BindleColor.surface, lineWidth: 2)
                    .background(Circle().fill(BindleColor.ink.opacity(0.25)))
                    .frame(width: 24, height: 24)
                    // It sits on card art, not on the page: keep the light ring and
                    // dark wash in dark mode too, or it inverts and disappears.
                    .environment(\.colorScheme, .light)
            }
        }
        .padding(6)
        .accessibilityHidden(true)
    }
}

struct PickAccessibility: ViewModifier {
    let card: CardRef
    let number: Int?
    var identifier: String?

    func body(content: Content) -> some View {
        content
            .accessibilityValue(number.map { "Selected, \($0)" } ?? "")
            .accessibilityAddTraits(number == nil ? [] : .isSelected)
            .accessibilityIdentifier(identifier ?? "pick.\(card.providerId)")
    }
}

/// The picker's local sources, as pure functions for tests.
enum PickerLibrary {
    /// Every card owned on any page, most recently changed page first, once each,
    /// then owned cards kept in card banks.
    static func owned(pages: [WishlistPage], bank: [CardRef] = []) -> [CardRef] {
        unique(pages.sorted { $0.updatedAt > $1.updatedAt }.flatMap { page in
            page.grid.slots.compactMap { $0.state == .owned ? $0.card : nil }
        } + bank)
    }

    /// Every wanted card, from pages and standalone items, once each.
    static func wishlist(pages: [WishlistPage], items: [WishlistItem]) -> [CardRef] {
        let entries = Wishlist.entries(pages: pages, items: items.compactMap(\.standalone))
        return unique(entries.sorted { $0.addedAt > $1.addedAt }.map(\.card))
    }

    static func filter(_ cards: [CardRef], text: String) -> [CardRef] {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return cards }
        return cards.filter { SearchNormalizer.matches(text, in: "\($0.name) \($0.setName) \($0.number)") }
    }

    static func unique(_ cards: [CardRef]) -> [CardRef] {
        var seen = Set<String>()
        return cards.filter { seen.insert($0.id).inserted }
    }
}

/// Whether the keyboard is on screen. The picker hides its suggestion strip
/// then: on a small phone, with the keyboard up, the strip and the bottom bar
/// left no room for search results, and a tap meant for a result hit what
/// covered it (Done, on iOS 17). Seen on CI's smaller, older iPhone.
struct KeyboardTracking: ViewModifier {
    @Binding var isUp: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isUp = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isUp = false }
    }
}

extension View {
    func tracksKeyboard(_ isUp: Binding<Bool>) -> some View {
        modifier(KeyboardTracking(isUp: isUp))
    }
}

extension PickerSource {
    var searchPrompt: String {
        switch self {
        case .search: "Card name, set or number"
        case .owned: "Search your owned cards"
        case .wishlist: "Search your wishlist"
        }
    }
}
