import SwiftUI

/// A custom master set (PRD v1.4 B, Pro): pick a Pokémon or its family, a
/// language and, if you like, a run of sets. The catalog finds the cards,
/// oldest set first; leave out any you don't want, then make the binder.
struct CustomMasterSetSheet: View {
    var onCreate: (Binder) -> Void

    @Environment(\.cardCatalog) private var catalog
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var custom = CustomMasterSet()
    @State private var layout: PageLayout = .pocket9
    @State private var sets: [CardSetSummary] = []
    /// The cards found, once searched; nil while choosing.
    @State private var found: [CardRef]?
    @State private var isSearching = false
    @State private var left: Set<String> = []
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if let found { review(found) } else { criteria }
            }
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .navigationTitle(found == nil ? "Custom master set" : custom.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: found == nil ? "Cancel" : "Back") {
                        if found == nil { dismiss() } else { found = nil }
                    }
                }
                .plainToolbarItem()
            }
            .task(id: custom.language) { await loadSets() }
        }
    }

    // MARK: Criteria

    private var criteria: some View {
        VStack(spacing: 0) {
            // The same underline tabs as Binders and Wishlist (owner, 2026-12-15).
            LanguageTabs(selection: $custom.language, identifier: "customSet.language")
            criteriaForm
        }
    }

    private var criteriaForm: some View {
        Form {
            Section {
                BindleSearchField(text: $custom.pokemon, prompt: "Pokémon name") { search() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("customSet.pokemon")
                if let family = custom.family, family.count > 1 {
                    Toggle("Include its evolution family", isOn: $custom.includesFamily)
                        .tint(BindleColor.accent)
                        .accessibilityIdentifier("customSet.family")
                }
            } header: {
                Text("Pokémon")
            } footer: {
                Text(pokemonFooter)
                    .fixedSize(horizontal: false, vertical: true)
            }
            setsSection
            Section {
                Button { search() } label: {
                    Text(isSearching ? "Finding cards…" : "Find cards").frame(maxWidth: .infinity)
                }
                    .buttonStyle(PillButtonStyle())
                    // On the page, not in the form's rounded row.
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .disabled(custom.species.isEmpty || isSearching)
                    .accessibilityIdentifier("customSet.find")
                if let errorText {
                    Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                }
            }
        }
        .onChange(of: custom.language) { _, _ in
            custom.firstSet = nil
            custom.lastSet = nil
        }
    }

    private var pokemonFooter: String {
        if custom.language == .ja {
            return "Japanese cards use Japanese names, as printed, like ピカチュウ."
        }
        if custom.includesFamily, let family = custom.family {
            return family.joined(separator: ", ")
        }
        return "Every card with this Pokémon in its name, like Pikachu ex or Ash's Pikachu."
    }

    private var setsSection: some View {
        let ordered = CustomMasterSet.releaseOrder(sets)
        return Section {
            Picker("From", selection: $custom.firstSet) {
                Text("First set").tag(CardSetSummary?.none)
                ForEach(ordered) { Text($0.name).tag(Optional($0)) }
            }
            .accessibilityIdentifier("customSet.from")
            Picker("To", selection: $custom.lastSet) {
                Text("Latest set").tag(CardSetSummary?.none)
                ForEach(ordered) { Text($0.name).tag(Optional($0)) }
            }
            .accessibilityIdentifier("customSet.to")
        } header: {
            Text("Sets")
        } footer: {
            Text("Every set, or only a run of them, like one era. Sets are in release order.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Review

    /// A plain scrolling stack, not a Form: the cards list can be long.
    private func review(_ cards: [CardRef]) -> some View {
        let picked = cards.filter { !left.contains($0.id) }
        let pageCount = (picked.count + layout.capacity - 1) / layout.capacity
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: BindleSpacing.md) {
                if cards.isEmpty {
                    Text("No \(custom.language == .ja ? "Japanese" : "English") cards found for "
                         + "\(custom.species.joined(separator: ", ")). Check the spelling, or try every set.")
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("customSet.noCards")
                } else {
                    reviewHeader(picked: picked, pageCount: pageCount)
                    Text("Cards")
                        .font(BindleFont.title)
                        .tracking(BindleTracking.title)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Tap a card to leave it out.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    VStack(spacing: 0) {
                        ForEach(cards) { card in
                            row(card).padding(.vertical, BindleSpacing.xs)
                            Divider().overlay(BindleColor.hairline)
                        }
                    }
                }
            }
            .padding(BindleSpacing.md)
        }
    }

    private func reviewHeader(picked: [CardRef], pageCount: Int) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            Text("Pockets per page")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
            OptionBoxes(options: PageLayout.allCases, selection: $layout,
                        title: { "\($0.capacity)" }, identifier: "customSet.layout")
            Text("\(picked.count) cards on \(pageCount) page\(pageCount == 1 ? "" : "s"), oldest set first. "
                 + "Every card starts as wanted.")
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("customSet.count")
            Button("Create custom set") { create(picked) }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .disabled(picked.isEmpty)
                .accessibilityIdentifier("customSet.create")
        }
    }

    private func row(_ card: CardRef) -> some View {
        let isPicked = !left.contains(card.id)
        return Button {
            if isPicked { left.insert(card.id) } else { left.remove(card.id) }
        } label: {
            HStack(spacing: BindleSpacing.sm) {
                CardThumbnail(card: card, cornerRadius: 4)
                    .frame(width: 36, height: 36 / CardThumbnail.aspectRatio)
                    .opacity(isPicked ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.name).font(BindleFont.body).foregroundStyle(BindleColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(card.setName) · \(card.number)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isPicked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isPicked ? BindleColor.ink : BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("customSet.card.\(card.id)")
    }

    // MARK: Actions

    private func loadSets() async {
        sets = (try? await catalog.sets(language: custom.language)) ?? []
    }

    private func search() {
        guard !custom.species.isEmpty, !isSearching else { return }
        isSearching = true
        errorText = nil
        Task {
            defer { isSearching = false }
            do {
                let cards = try await custom.cards(from: catalog, sets: sets)
                left = []
                found = cards
            } catch {
                errorText = "Cards didn't load. Check your connection and try again."
            }
        }
    }

    private func create(_ cards: [CardRef]) {
        let binder = BinderStore(context: context).createCustomSet(custom, cards: cards, layout: layout)
        dismiss()
        onCreate(binder)
    }
}
