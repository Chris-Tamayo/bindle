import SwiftUI

/// Pick a set, language and tier, then generate a binder in set order with
/// every card wanted (PRD: Master sets, v1.4 B tiers).
struct CompleteSetSheet: View {
    /// Adds the set's pages to this binder instead of making a new one.
    var into: Binder?
    /// Opens straight to this set (from Search's set filter or card detail).
    var preselected: CardSetSummary?
    var onCreate: (Binder) -> Void

    @Environment(\.cardCatalog) private var catalog
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro

    @State private var language: CardLanguage = .en
    @State private var layout: PageLayout = .pocket9
    @State private var tier: SetTier = .standard
    @State private var sets: [CardSetSummary] = []
    @State private var filter = ""
    @State private var chosen: CardSetSummary?
    @State private var cards: [CardRef]?
    @State private var errorText: String?
    @State private var showPaywall = false
    /// Back from a preselected set shows the list, not the set again.
    @State private var openedPreselected = false

    var body: some View {
        NavigationStack {
            Group {
                if let chosen { confirm(chosen) } else { setList }
            }
            .background(BindleColor.background)
            .navigationTitle(chosen?.name ?? "New master set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: chosen == nil ? "Cancel" : "Back") {
                        if chosen == nil {
                            dismiss()
                        } else {
                            chosen = nil
                            cards = nil
                        }
                    }
                }
                .plainToolbarItem()
            }
            .task(id: language) { await loadSets() }
            .onAppear {
                if let into { layout = into.pageLayout }
                guard let preselected, !openedPreselected else { return }
                openedPreselected = true
                language = preselected.language
                choose(preselected)
            }
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
        }
    }

    private var setList: some View {
        VStack(spacing: 0) {
            // The same underline tabs as Binders and Wishlist (owner, 2026-12-15).
            LanguageTabs(selection: $language, identifier: "masterSet.language")
            BindleSearchField(text: $filter, prompt: "Find a set")
                .padding(.horizontal, BindleSpacing.pageMargin)
                .padding(.top, BindleSpacing.xs)
            if language == .ja {
                Text("Japanese sets are their own sets with their own numbering.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.top, BindleSpacing.xs)
            }
            List {
                if let errorText {
                    Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                }
                Section("Sets") {
                    if sets.isEmpty, errorText == nil { SkeletonTextRows(count: 6) }
                    ForEach(filteredSets) { set in
                        Button {
                            choose(set)
                        } label: {
                            SetPickerRow(set: set)
                        }
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("masterSet.set.\(set.name)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    private var filteredSets: [CardSetSummary] {
        filter.isEmpty ? sets : sets.filter { SearchNormalizer.matches(filter, in: $0.name) }
    }

    private func confirm(_ set: CardSetSummary) -> some View {
        Form {
            Section {
                if let into {
                    // Pages follow their binder's size (owner, 2026-12-15).
                    LabeledContent("Page size", value: into.pageLayout.title)
                        .accessibilityIdentifier("masterSet.binderSize")
                } else {
                    Picker("Page size", selection: $layout) {
                        ForEach(PageLayout.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            if let cards {
                tierSection(cards)
                Section {
                    let slots = tier.slots(for: cards).count
                    let pageCount = pagesNeeded(cards)
                    Text("\(slots) cards on \(pageCount) page\(pageCount == 1 ? "" : "s"), in set order. "
                         + "Every card starts as wanted.")
                        .accessibilityIdentifier("masterSet.count")
                    if !fits(cards) {
                        Text("Free binders hold \(BinderLimits.freePagesPerBinder) pages. "
                             + "Try a bigger page size, or get \(AppBrand.pro) for unlimited pages.")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .accessibilityIdentifier("masterSet.overLimit")
                    }
                }
                Section {
                    Button {
                        if fits(cards) { create(set, cards: cards) } else { showPaywall = true }
                    } label: {
                        Text("Create \(tier.title.lowercased()) set").frame(maxWidth: .infinity)
                    }
                        .buttonStyle(PillButtonStyle())
                        // On the page, not in the form's rounded row.
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .disabled(cards.isEmpty)
                        .accessibilityIdentifier("masterSet.create")
                }
            } else if let errorText {
                Section { Text(errorText) }
            } else {
                Section { SkeletonTextRows(count: 2) }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func pagesNeeded(_ cards: [CardRef]) -> Int {
        (tier.slots(for: cards).count + layout.capacity - 1) / layout.capacity
    }

    private func fits(_ cards: [CardRef]) -> Bool {
        BinderLimits.canAddPages(pagesNeeded(cards), existing: into?.pages.count ?? 0, isPro: pro.isPro)
    }

    /// Standard, Master or Grand Master, with what each includes. Without
    /// printing data for the set, only Standard is offered, and we say why.
    @ViewBuilder
    private func tierSection(_ cards: [CardRef]) -> some View {
        let hasPrintings = SetTier.hasPrintingData(cards)
        Section {
            if hasPrintings {
                Picker("Tier", selection: $tier) {
                    ForEach(SetTier.allCases) { option in
                        Text("\(option.title) · \(option.slots(for: cards).count)").tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("masterSet.tier")
            }
        } header: {
            Text("Tier")
        } footer: {
            Text(hasPrintings ? tier.summary
                 : "Standard: one of every numbered card. Printing data for this set isn't in yet, "
                   + "so Master and Grand Master aren't available.")
        }
        .onAppear { if !hasPrintings { tier = .standard } }
    }

    private func loadSets() async {
        do {
            sets = try await catalog.sets(language: language)
            errorText = nil
        } catch {
            sets = []
            errorText = "Sets didn't load. Check your connection and try again."
        }
    }

    private func choose(_ set: CardSetSummary) {
        chosen = set
        cards = nil
        errorText = nil
        Task {
            do {
                cards = try await catalog.cards(inSet: set)
            } catch {
                errorText = "This set's cards didn't load. Try again."
            }
        }
    }

    private func create(_ set: CardSetSummary, cards: [CardRef]) {
        let store = BinderStore(context: context)
        let binder: Binder
        if let into {
            store.addCompleteSet(set, cards: cards, tier: tier, to: into, layout: layout)
            binder = into
        } else {
            binder = store.createCompleteSet(set, cards: cards, tier: tier, layout: layout)
        }
        dismiss()
        onCreate(binder)
    }
}
