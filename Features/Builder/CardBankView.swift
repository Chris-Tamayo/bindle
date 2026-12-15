import SwiftUI

/// The card bank under the pockets: cards you're considering, shared by every
/// page in the binder (a standalone page has its own). Tap one to put it in
/// the next empty pocket, or hold and drag it onto a pocket to swap it in (the
/// pocket's card comes back here); drag a pocket's card here to set it aside.
/// Each card's x removes it. "Owned only" narrows it to cards you've marked
/// owned on any page.
struct CardBankView: View {
    let page: Page
    let bank: CardBank
    let ownedIDs: Set<String>
    let drag: CardDrag
    let canEdit: Bool
    let hasOpenPocket: Bool
    let putInPocket: (CardRef) -> Void

    @Environment(\.modelContext) private var context
    @AppStorage("bank.ownedOnly") private var ownedOnly = false
    @State private var isAdding = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    private var shown: [CardRef] { bank.shown(ownedOnly: ownedOnly, ownedIDs: ownedIDs) }
    private var isTarget: Bool { drag.target == .bank }

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            header
            if shown.isEmpty {
                Text(emptyText)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                    .accessibilityIdentifier("bank.empty")
            } else {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(shown) { card in
                        item(card)
                    }
                }
            }
        }
        .padding(BindleSpacing.row)
        .background(Rectangle().fill(isTarget ? BindleColor.ink.opacity(0.04) : BindleColor.surface))
        .overlay {
            if isTarget {
                Rectangle().strokeBorder(BindleColor.ink, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            } else {
                Rectangle().strokeBorder(BindleColor.hairline)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isTarget)
        .frame(maxWidth: 520)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drag.bankFrame = $0 }
        .onAppear { report() }
        .onChange(of: shown) { report() }
        .onDisappear {
            drag.bankFrame = nil
            drag.bankItemFrames = [:]
            drag.bankCards = [:]
        }
        .sheet(isPresented: $isAdding) {
            let grid = page.grid
            MultiCardPicker(
                title: "Add to bank",
                cardsOnPage: Set(grid.cards.map(\.id)).union(bank.cards.map(\.id)),
                pageCards: grid.cards,
                initialSource: .search
            ) { picks, _ in
                change { bank in
                    for pick in picks { bank.add(pick.card) }
                }
            }
        }
    }

    private func change(_ edit: (inout CardBank) -> Void) {
        var bank = page.bank
        edit(&bank)
        page.bank = bank
        BinderStore(context: context).persist()
    }

    private var emptyText: String {
        if ownedOnly && !bank.isEmpty { return "None of the cards in your bank are owned yet." }
        let scope = page.binder == nil ? "" : " They're ready for any page in this binder."
        return "Keep cards you're considering here.\(scope) Tap one to put it in the next empty pocket, "
            + "or hold and drag it onto a pocket. Drag a card here to set it aside."
    }

    private var header: some View {
        HStack(spacing: BindleSpacing.xs) {
            Text(bank.isEmpty ? "Card bank" : "Card bank · \(bank.cards.count)")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { ownedOnly.toggle() } label: {
                Text("Owned only")
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(ownedOnly ? BindleColor.background : BindleColor.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(minHeight: 30)
                    .background(Rectangle().fill(ownedOnly ? BindleColor.ink : .clear))
                    .overlay(Rectangle().strokeBorder(ownedOnly ? BindleColor.ink : BindleColor.fieldBorder,
                                                      lineWidth: BindleMetrics.hairlineWidth))
                    .frame(minHeight: BindleMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(ownedOnly ? .isSelected : [])
            .accessibilityIdentifier("bank.ownedOnly")
            if canEdit {
                Button { isAdding = true } label: {
                    Label("Add", systemImage: "plus")
                        .font(BindleFont.meta(.semibold))
                        .foregroundStyle(BindleColor.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .frame(minHeight: 30)
                        .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: BindleMetrics.hairlineWidth))
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(bank.isFull)
                .accessibilityLabel("Add cards to bank")
                .accessibilityIdentifier("bank.add")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func item(_ card: CardRef) -> some View {
        let isLifted = drag.origin == .bank(card.id)
        let owned = ownedIDs.contains(card.id)
        return CardThumbnail(card: card, cornerRadius: 4)
            .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
            .overlay(alignment: .bottomTrailing) {
                if owned {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(BindleColor.surface, BindleColor.ink)
                        .padding(3)
                        .accessibilityHidden(true)
                }
            }
            .opacity(isLifted ? 0.25 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drag.bankItemFrames[card.id] = $0 }
            .contentShape(Rectangle())
            .onTapGesture { putIn(card) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(card.name), \(card.subtitle)\(owned ? ", owned" : "")")
            .accessibilityHint(hasOpenPocket ? "In the card bank. Puts it in the next empty pocket" : "In the card bank")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("bank.card.\(card.id)")
            .accessibilityAction { putIn(card) }
            .overlay(alignment: .topTrailing) {
                if canEdit && !isLifted { removeButton(card) }
            }
    }

    /// A small x at the card's corner, with a full-size tap target that
    /// reaches past the corner so the rest of the card stays tappable.
    private func removeButton(_ card: CardRef) -> some View {
        Button {
            change { $0.remove(card.id) }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(BindleColor.background)
                .frame(width: 18, height: 18)
                .background(Circle().fill(BindleColor.ink))
                .overlay(Circle().strokeBorder(BindleColor.surface, lineWidth: 1))
                .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: BindleMetrics.minTapTarget / 2 - 12, y: 12 - BindleMetrics.minTapTarget / 2)
        .accessibilityLabel("Remove \(card.name) from bank")
        .accessibilityIdentifier("bank.remove.\(card.id)")
    }

    private func putIn(_ card: CardRef) {
        guard canEdit, hasOpenPocket else { return }
        putInPocket(card)
    }

    private func report() {
        let ids = Set(shown.map(\.id))
        drag.bankCards = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0) })
        drag.bankItemFrames = drag.bankItemFrames.filter { ids.contains($0.key) }
    }
}
