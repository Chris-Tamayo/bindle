import PhotosUI
import SwiftData
import SwiftUI

/// Whole-page scan (PRD v1.4 E): photograph a 4, 9 or 12-pocket binder page;
/// each pocket is read on the phone and matched; a review grid confirms or
/// fixes every pocket before the cards are saved as owned into a page you
/// pick, or fill the blank page it was opened from. Free and unlimited.
struct PageScanView: View {
    /// The blank page to fill, from "Scan a page" there (Chris, 2026-12-23).
    var filling: Page?
    /// Told once the page is filled, with what that took off the wishlist.
    var onFilled: (OwnedMoveFeedback?) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @Environment(\.analytics) private var analytics
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]
    @State private var model: PageScanModel?
    @State private var camera = CameraController()
    @State private var photoItem: PhotosPickerItem?
    @State private var choosingPage = false
    @State private var saved: SavedPage?
    @State private var feedback: OwnedMoveFeedback?

    /// What the last save did, for the done screen.
    struct SavedPage: Equatable {
        let page: Page
        let placed: Int
        let skipped: Int
    }

    /// UI tests feed a rendered page instead of the photo library.
    private static let usesFixturePhoto = ProcessInfo.processInfo.arguments.contains("-scan-fixture")

    var body: some View {
        NavigationStack {
            Group {
                if let saved {
                    PageScanDoneView(saved: saved, onAnother: {
                        self.saved = nil
                        model?.retake()
                    }, onDone: { dismiss() })
                } else if let model {
                    content(model)
                } else {
                    Color.clear
                }
            }
            .background(BindleColor.background)
            .navigationTitle("Scan a page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: saved == nil ? "Cancel" : "Done") { dismiss() }
                        .accessibilityIdentifier("pageScan.close")
                }
                .plainToolbarItem()
            }
            .sheet(isPresented: $choosingPage) {
                if let model {
                    PageScanDestinationSheet(layout: model.layout, cards: model.selected.compactMap(\.chosen)) { page in
                        save(model, to: page)
                    }
                }
            }
            .ownedMoveFeedback($feedback)
        }
        .onAppear {
            if model == nil {
                let ownedCards = ownedCards
                model = PageScanModel(catalog: catalog, analytics: analytics, layout: filling?.grid.layout ?? .pocket9,
                                      fillsPage: filling != nil, owned: { OwnedSet(ownedCards) })
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                await model?.scan(image)
            }
        }
        .onDisappear { camera.stop() }
    }

    @ViewBuilder
    private func content(_ model: PageScanModel) -> some View {
        switch model.phase {
        case .camera:
            cameraScreen(model)
        case .reading(let done, let total):
            reading(done: done, total: total * 2,
                    message: done == 0 ? "Finding the pockets…" : "Read \(done) of \(total) pockets…")
        case .matching(let done, let total):
            reading(done: total + done, total: total * 2, message: "Matching pocket \(min(done + 1, total)) of \(total)…")
        case .review:
            PageScanReviewView(model: model, onRetake: { model.retake() }, onSave: {
                if let filling { fill(filling, with: model) } else { choosingPage = true }
            })
        }
    }

    // MARK: Camera

    private func cameraScreen(_ model: PageScanModel) -> some View {
        VStack(spacing: 0) {
            ZStack {
                BindleColor.cameraBackground
                if case .running = camera.status {
                    CameraPreview(session: camera.session).accessibilityHidden(true)
                }
                pageGuide(model.layout)
                if case .unavailable(let message) = camera.status {
                    // The camera's message talks about a card; this screen is for a page.
                    Text(message.replacingOccurrences(of: "of the card", with: "of the page"))
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.cameraGuide)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 260, alignment: .leading)
                        .padding(BindleSpacing.sm)
                        .background(BindleColor.cameraBackground)
                        .accessibilityIdentifier("pageScan.cameraUnavailable")
                }
            }
            // The camera takes what the controls leave: on a small phone the
            // guide shrinks rather than pushing the buttons off the screen.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .task { await camera.start() }
            bottomBar(model)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The page's pockets, to line the page up in.
    private func pageGuide(_ layout: PageLayout) -> some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<layout.rows, id: \.self) { _ in
                GridRow {
                    ForEach(0..<layout.columns, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(BindleColor.cameraGuide, lineWidth: 1.5)
                    }
                }
            }
        }
        .aspectRatio(PageSplit.pageAspect(layout), contentMode: .fit)
        .padding(BindleSpacing.lg)
        .accessibilityHidden(true)
    }

    private func bottomBar(_ model: PageScanModel) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            // A page in a binder keeps the binder's size.
            if filling?.binder == nil {
                HStack(spacing: BindleSpacing.xs) {
                    Text("Pockets")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    OptionBoxes(options: PageLayout.allCases, selection: $model.layout,
                                title: { "\($0.capacity)" }, identifier: "pageScan.layout")
                }
            }
            Text("Fit the whole page in the frame, flat and away from glare.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pageScan.hint")
            HStack(spacing: BindleSpacing.xs) {
                choosePhotoButton(model)
                if !cameraUnavailable {
                    Button {
                        camera.capture { photo in Task { await model.scan(photo) } }
                    } label: {
                        Label("Take photo", systemImage: "camera").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(camera.status != .running)
                    .accessibilityIdentifier("pageScan.capture")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.vertical, BindleSpacing.sm)
        .background(BindleColor.surface)
        .overlay(alignment: .top) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
    }

    @ViewBuilder
    private func choosePhotoButton(_ model: PageScanModel) -> some View {
        let style = PillButtonStyle(kind: cameraUnavailable ? .primary : .plain)
        if Self.usesFixturePhoto {
            Button { Task { await model.scan(ScanFixture.page()) } } label: {
                Text("Choose photo").frame(maxWidth: .infinity)
            }
            .buttonStyle(style)
            .accessibilityIdentifier("pageScan.choosePhoto")
        } else {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text("Choose photo").frame(maxWidth: .infinity)
            }
            .buttonStyle(style)
            .accessibilityIdentifier("pageScan.choosePhoto")
        }
    }

    private var cameraUnavailable: Bool {
        if case .unavailable = camera.status { return true }
        return false
    }

    private func reading(done: Int, total: Int, message: String) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(BindleColor.ink)
            Text(message)
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.ink)
            Spacer(minLength: 0)
        }
        .padding(BindleSpacing.pageMargin)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pageScan.reading")
    }

    // MARK: Save

    /// The blank page takes the cards in the pockets they were scanned in.
    private func fill(_ page: Page, with model: PageScanModel) {
        let picks = model.selected.compactMap { pocket in pocket.chosen.map { (pocket: pocket.index, card: $0) } }
        page.grid = PageScanPlacement.fill(picks, layout: model.layout, marksOwned: model.marksOwned, owned: OwnedSet(ownedCards))
        BinderStore(context: context).persist()
        model.saved(count: picks.count, to: "blank_page")
        let owned = page.grid.slots.filter { $0.state == .owned }.compactMap(\.card)
        onFilled(OwnedMoves(context: context).feedback(forOwned: owned))
        dismiss()
    }

    private func save(_ model: PageScanModel, to page: Page) {
        let picks = model.selected.compactMap { pocket in pocket.chosen.map { (pocket: pocket.index, card: $0) } }
        let result = PageScanPlacement.place(picks, on: page.grid)
        page.grid = result.grid
        page.updatedAt = .now
        // Owned cards leave the wishlist, with an Undo (owner, 2026-12-12).
        feedback = OwnedMoves(context: context).feedback(forOwned: result.placed.map(\.card))
        BinderStore(context: context).persist()
        model.saved(count: result.placed.count, to: page.binder == nil ? "draft" : "binder")
        saved = SavedPage(page: page, placed: result.placed.count, skipped: result.skipped.count)
    }
}

/// After saving: how many went where, and what next.
struct PageScanDoneView: View {
    let saved: PageScanView.SavedPage
    let onAnother: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            PagePreview(grid: saved.page.grid).frame(width: 160)
            Text("Added \(saved.placed) card\(saved.placed == 1 ? "" : "s") to \(saved.page.title)")
                .font(BindleFont.title)
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("pageScan.saved")
            Text(saved.skipped > 0
                 ? "\(saved.skipped) didn't fit: the page is full. They're still in the catalog to add another way."
                 : "They're marked owned. Any you had on your wishlist moved to Owned.")
                .font(BindleFont.body)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Scan another page", action: onAnother)
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("pageScan.another")
            Button("Done", action: onDone)
                .buttonStyle(PlainTextButtonStyle())
                .accessibilityIdentifier("pageScan.done")
            Spacer(minLength: 0)
        }
        .padding(BindleSpacing.pageMargin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
