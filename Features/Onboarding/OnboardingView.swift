import SwiftUI

/// Guest-first onboarding (PRD v1.4 L): at most three screens, every one
/// skippable, no sign-in or paywall anywhere in the flow. Data stays on
/// this device until the user chooses an action that needs an account.
struct OnboardingView: View {
    /// Called with the tab to open; onboarding is done either way.
    let finish: (AppTab) -> Void

    @State private var step = 0
    @AppStorage(CollectingPreferences.languageKey) private var languageFocus: LanguageFocus = .english
    @AppStorage(CollectingPreferences.interestsKey) private var storedInterests = ""
    @State private var interests: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                    switch step {
                    case 0: welcome
                    case 1: preferences
                    default: startingActions
                    }
                }
                .padding(BindleSpacing.pageMargin)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(BindleColor.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") { finish(.discover) }
                        .accessibilityIdentifier("onboarding.skip")
                }
            }
            .animation(.easeInOut(duration: 0.2), value: step)
        }
        .onAppear { interests = Set(CollectingPreferences.interests()) }
    }

    // MARK: 1. Value proposition

    private var welcome: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.lg) {
            Text(AppBrand.name)
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.secondaryInk)
            Text(AppBrand.valueProposition)
                .font(.inter(.largeTitle, .bold))
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ExamplePage()
            Button { step = 1 } label: {
                Text("Continue as guest")
                    .font(.inter(.headline))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PrimaryCapsuleStyle())
            .accessibilityIdentifier("onboarding.guest")
            Text("No account needed. Your binders are saved on this iPhone. Sign in later only to publish, like, save or sync.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 2. Language and interests (optional)

    private var preferences: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.lg) {
            Text("What do you collect?")
                .font(.inter(.title, .bold))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Optional. This only sets your starting filters; change them any time.")
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                Text("Card language").font(BindleFont.meta(.semibold)).foregroundStyle(BindleColor.ink)
                Picker("Card language", selection: $languageFocus) {
                    ForEach(LanguageFocus.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("onboarding.language")
            }
            VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                Text("Interests").font(BindleFont.meta(.semibold)).foregroundStyle(BindleColor.ink)
                ChipFlow(items: CollectingPreferences.interestChoices, selected: $interests)
            }
            Button {
                storedInterests = CollectingPreferences.encode(interests)
                step = 2
            } label: {
                Text("Continue").font(.inter(.headline)).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PrimaryCapsuleStyle())
            .accessibilityIdentifier("onboarding.next")
        }
    }

    // MARK: 3. Starting actions

    private var startingActions: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.md) {
            Text("Where do you want to start?")
                .font(.inter(.title, .bold))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            start("Build a page", detail: "Plan a binder page and mark what you own", image: "square.grid.3x3", tab: .binders)
            start("Search a card", detail: "Find pages that use a card you love", image: "magnifyingglass", tab: .search)
            start("Browse the feed", detail: "Shuffle through pages other collectors made", image: "rectangle.stack", tab: .discover)
        }
    }

    private func start(_ title: String, detail: String, image: String, tab: AppTab) -> some View {
        Button { finish(tab) } label: {
            HStack(spacing: BindleSpacing.sm) {
                Image(systemName: image)
                    .font(.title3)
                    .foregroundStyle(BindleColor.accent)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.inter(.headline)).foregroundStyle(BindleColor.ink)
                    Text(detail).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
            }
            .padding(BindleSpacing.md)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BindleColor.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BindleColor.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.start.\(tab.rawValue)")
    }
}

/// A sample 9-pocket page from the bundled cards: some owned, some wanted.
private struct ExamplePage: View {
    private let slots: [Slot] = {
        let cards = FixtureCardCatalog().cards.prefix(9)
        return cards.enumerated().map { index, card in
            Slot(card: card, state: [2, 5, 7].contains(index) ? .wanted : .owned)
        }
    }()

    var body: some View {
        Grid(horizontalSpacing: BindleSpacing.xs, verticalSpacing: BindleSpacing.xs) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        SlotView(slot: slots.indices.contains(index) ? slots[index] : .empty, position: index)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(BindleColor.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(BindleColor.hairline))
        // 240, not wider: on a 6.3" iPhone at the default text size a wider
        // page pushed "Continue as guest" below the fold.
        .frame(maxWidth: 240)
        .frame(maxWidth: .infinity)
        // Decorative and hidden from VoiceOver: at accessibility sizes the
        // slot badges grew over the cards and the "want" label truncated.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example binder page with six cards owned and three wanted")
    }
}

/// Wrapping toggle chips.
private struct ChipFlow: View {
    let items: [String]
    @Binding var selected: Set<String>

    var body: some View {
        WrapLayout(spacing: BindleSpacing.xs) {
            ForEach(items, id: \.self) { item in
                let isOn = selected.contains(item)
                Button {
                    if isOn { selected.remove(item) } else { selected.insert(item) }
                } label: {
                    Text(item)
                        .font(.inter(.subheadline, .medium))
                        .foregroundStyle(isOn ? BindleColor.background : BindleColor.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .background(Capsule().fill(isOn ? BindleColor.accent : BindleColor.surface))
                        .overlay(Capsule().strokeBorder(isOn ? .clear : BindleColor.hairline))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Left-aligned rows that wrap, for chips.
private struct WrapLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var originY = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var originX = bounds.minX
            for index in row.indices {
                let size = fittedSize(of: subviews[index], width: bounds.width)
                subviews[index].place(at: CGPoint(x: originX, y: originY), proposal: ProposedViewSize(size))
                originX += size.width + spacing
            }
            originY += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = fittedSize(of: subviews[index], width: width)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }

    /// A chip's natural size, or the row's width (its text wraps) when it is
    /// wider than a row, as "Japanese exclusives" is at accessibility sizes.
    private func fittedSize(of subview: LayoutSubview, width: CGFloat) -> CGSize {
        let natural = subview.sizeThatFits(.unspecified)
        guard width.isFinite, natural.width > width else { return natural }
        return subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }
}

/// Filled accent capsule for onboarding's main buttons.
private struct PrimaryCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(BindleColor.background)
            .background(Capsule().fill(BindleColor.accent))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
