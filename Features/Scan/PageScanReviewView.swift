import SwiftUI

/// The page scan's review (PRD v1.4 E: never add without asking): the page's
/// pockets as a grid, each showing the match or what it needs. Tap a pocket
/// to check it, pick another card, search, or leave it out.
struct PageScanReviewView: View {
    @Bindable var model: PageScanModel
    let onRetake: () -> Void
    let onSave: () -> Void

    @State private var checking: PocketScan?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                    summary
                    grid
                    Button("Scan again", action: onRetake)
                        .font(BindleFont.body(.medium))
                        .foregroundStyle(BindleColor.accent)
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .accessibilityIdentifier("pageScan.retake")
                }
                .padding(BindleSpacing.pageMargin)
            }
            actionBar
        }
        .sheet(item: $checking) { pocket in
            PocketCheckSheet(pocket: pocket, model: model)
        }
    }

    private var summary: some View {
        let found = model.pockets.filter { $0.status != .empty }.count
        let review = model.reviewCount
        let ready = model.fillsPage ? "Check the matches, then fill the page." : "Check the matches, then add them."
        return VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            EyebrowLabel("\(found) card\(found == 1 ? "" : "s") found")
            Text(review == 0 ? ready : "\(review) need\(review == 1 ? "s" : "") a look. Tap to check.")
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.ink)
                .accessibilityIdentifier("pageScan.summary")
        }
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: BindleSpacing.xs, alignment: .top),
                            count: model.layout.columns)
        return LazyVGrid(columns: columns, spacing: BindleSpacing.sm) {
            ForEach(model.pockets) { pocket in
                Button { if pocket.status != .empty { checking = pocket } } label: { cell(pocket) }
                    .buttonStyle(.plain)
                    .disabled(pocket.status == .empty)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(pocket))
                    .accessibilityAddTraits(pocket.status == .empty ? [] : .isButton)
                    .accessibilityIdentifier("pageScan.pocket.\(pocket.index)")
            }
        }
    }

    private func cell(_ pocket: PocketScan) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            ZStack(alignment: .topTrailing) {
                if let card = pocket.chosen {
                    CardThumbnail(card: card)
                        .opacity(pocket.include ? 1 : 0.4)
                } else if pocket.status == .empty {
                    Rectangle()
                        .strokeBorder(BindleColor.secondaryInk.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .aspectRatio(CGFloat(CardRecognizer.cardAspect), contentMode: .fit)
                } else {
                    Image(uiImage: pocket.photo)
                        .resizable()
                        .aspectRatio(CGFloat(CardRecognizer.cardAspect), contentMode: .fit)
                        .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: 2))
                }
                badge(pocket)
            }
            Text(caption(pocket))
                .font(.inter(.caption, .semibold))
                .foregroundStyle(pocket.needsReview ? BindleColor.ink : BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func badge(_ pocket: PocketScan) -> some View {
        if pocket.chosen != nil, pocket.include, !pocket.versionUnsure {
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(BindleColor.background, BindleColor.ink)
                .padding(4)
        } else if pocket.needsReview {
            Image(systemName: "questionmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(BindleColor.background, BindleColor.ink)
                .padding(4)
        }
    }

    private func caption(_ pocket: PocketScan) -> String {
        if let card = pocket.chosen {
            if pocket.alreadyOwned, !pocket.include { return "\(card.name) · You own it" }
            if pocket.versionUnsure { return "\(card.name) · Which version?" }
            return pocket.include ? card.name : "\(card.name) · Left out"
        }
        switch pocket.status {
        case .empty: return "Empty"
        case .matched: return "Which card?"
        case .noMatch: return "No match"
        case .failed: return "Offline"
        }
    }

    private func label(_ pocket: PocketScan) -> String {
        "Pocket \(pocket.index + 1), \(caption(pocket))"
    }

    private var actionBar: some View {
        let count = model.selected.count
        let cards = "\(count) card\(count == 1 ? "" : "s")"
        return VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            if model.fillsPage {
                Toggle(isOn: $model.marksOwned) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("I own these cards").font(BindleFont.body).foregroundStyle(BindleColor.ink)
                        if !model.marksOwned {
                            Text("Cards you don't own yet go in as wanted.")
                                .font(BindleFont.meta)
                                .foregroundStyle(BindleColor.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .tint(BindleColor.switchOn)
                .accessibilityIdentifier("pageScan.own")
                if model.leftEmpty > 0 {
                    Text("\(model.leftEmpty) pocket\(model.leftEmpty == 1 ? "" : "s") without a match will be left empty.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("pageScan.leftEmpty")
                }
            }
            Button(action: onSave) {
                Text(count == 0 ? "Nothing to add yet" : model.fillsPage ? "Fill page with \(cards)" : "Add \(cards) to a page")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            .disabled(count == 0)
            .accessibilityIdentifier("pageScan.save")
        }
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.sm)
        .background(BindleColor.surface)
        .overlay(alignment: .top) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
    }
}

/// One pocket up close: your photo beside the match, other cards it might
/// be, search, and whether to add it.
struct PocketCheckSheet: View {
    let pocket: PocketScan
    let model: PageScanModel

    @Environment(\.dismiss) private var dismiss
    @State private var searching = false

    private var current: PocketScan { model.pockets.first { $0.id == pocket.id } ?? pocket }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    HStack(alignment: .top, spacing: BindleSpacing.sm) {
                        Image(uiImage: current.photo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120)
                            .accessibilityLabel("Your photo of pocket \(current.index + 1)")
                        if let card = current.chosen {
                            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                                CardThumbnail(card: card).frame(width: 120).accessibilityHidden(true)
                                Text(card.name).font(BindleFont.body(.semibold)).foregroundStyle(BindleColor.ink)
                                    .accessibilityIdentifier("pocketCheck.name")
                                Text("\(card.setAndNumber) · \(card.language.shortLabel)")
                                    .font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                            }
                        } else {
                            Text(current.status == .matched ? "Pick the card below, or search for it."
                                 : "No card matched. Search for it, or leave the pocket out.")
                                .font(BindleFont.body)
                                .foregroundStyle(BindleColor.secondaryInk)
                        }
                    }
                    if current.chosen != nil {
                        Toggle(isOn: Binding(get: { current.include },
                                             set: { model.setIncluded($0, pocket: current.index) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Add this card").font(BindleFont.body).foregroundStyle(BindleColor.ink)
                                if current.alreadyOwned {
                                    Text("You own it already." + (model.fillsPage ? "" : " Turn on to add it to this page too."))
                                        .font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
                                }
                            }
                        }
                        .tint(BindleColor.switchOn)
                        .accessibilityIdentifier("pocketCheck.include")
                    }
                    if current.versions.count > 1, current.chosen != nil { versions }
                    alternatives
                    Button("Search for it") { searching = true }
                        .font(BindleFont.body(.medium))
                        .foregroundStyle(BindleColor.accent)
                        .frame(minHeight: BindleMetrics.minTapTarget)
                        .accessibilityIdentifier("pocketCheck.search")
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle("Pocket \(current.index + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Done", weight: .semibold) { dismiss() }
                        .accessibilityIdentifier("pocketCheck.done")
                }
                .plainToolbarItem()
            }
            .sheet(isPresented: $searching) {
                CardPickerSheet(title: "Find the card", initialQuery: current.reading.name ?? current.reading.number ?? "",
                                allowsScan: false) { card in
                    model.pick(card, forPocket: current.index)
                }
            }
        }
        .presentationBackground(BindleColor.background)
    }

    private var versions: some View {
        VStack(alignment: .leading, spacing: 0) {
            EyebrowLabel(current.versionUnsure ? "Which version is it?" : "Versions")
            VersionList(versions: current.versions, selected: current.versionUnsure ? nil : current.chosen?.id) { version in
                model.pick(version.card, forPocket: current.index)
            }
        }
    }

    @ViewBuilder
    private var alternatives: some View {
        let versionIDs = current.chosen == nil ? [] : Set(current.versions.map(\.id))
        let others = current.candidates.filter { $0.card.id != current.chosen?.id && !versionIDs.contains($0.id) }.prefix(8)
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                EyebrowLabel(current.chosen == nil ? "Could be" : "Or it might be")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BindleSpacing.xs), count: 4),
                          spacing: BindleSpacing.xs) {
                    ForEach(Array(others)) { candidate in
                        Button { model.pick(candidate.card, forPocket: current.index) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                CardThumbnail(card: candidate.card)
                                Text(candidate.card.setAndNumber)
                                    .font(.inter(.caption2))
                                    .foregroundStyle(BindleColor.secondaryInk)
                                    .lineLimit(2)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(candidate.card.name), \(candidate.card.setAndNumber)")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("pocketCheck.alternative.\(candidate.card.providerId)")
                    }
                }
            }
        }
    }
}
