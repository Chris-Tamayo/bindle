import PhotosUI
import SwiftData
import SwiftUI

/// Where a scan goes once confirmed.
enum ScanMode {
    /// From Search: add to a page as owned, mark a wanted pocket owned, or
    /// wishlist it, then scan the next card.
    case collect
    /// From the builder's card picker: use the card for the pocket.
    case pick((CardRef) -> Void)
}

/// Card scan (PRD v1.4 K1): point the camera at one card, or choose a photo;
/// the card is recognised on the phone and matched against the catalog; a
/// review screen confirms before anything is added. Free and unlimited.
struct ScanView: View {
    let mode: ScanMode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cardCatalog) private var catalog
    @Environment(\.analytics) private var analytics
    @State private var model: ScanModel?
    @State private var camera = CameraController()
    @State private var photoItem: PhotosPickerItem?
    @State private var searching = false
    @State private var feedback: OwnedMoveFeedback?
    @State private var scanningPage = false

    /// UI tests feed a rendered card instead of the photo library.
    private static let usesFixturePhoto = ProcessInfo.processInfo.arguments.contains("-scan-fixture")

    var body: some View {
        NavigationStack {
            Group {
                if let model { content(model) } else { Color.clear }
            }
            .background(BindleColor.background)
            .navigationTitle("Scan a card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: (model?.addedCount ?? 0) > 0 ? "Done" : "Cancel") { dismiss() }
                        .accessibilityIdentifier("scan.close")
                }
                .plainToolbarItem()
                if case .collect = mode, model?.phase == .camera {
                    // A whole binder page at once, free like single cards (PRD v1.4 E).
                    ToolbarItem(placement: .primaryAction) {
                        HeaderTextButton(title: "Whole page") { scanningPage = true }
                            .accessibilityIdentifier("scan.wholePage")
                    }
                    .plainToolbarItem()
                }
            }
            .sheet(isPresented: $searching) {
                CardPickerSheet(title: "Find the card", initialQuery: model?.searchHint ?? "", allowsScan: false) { card in
                    model?.picked(card)
                }
            }
            .ownedMoveFeedback($feedback)
            .fullScreenCover(isPresented: $scanningPage) { PageScanView() }
        }
        .onAppear {
            if model == nil { model = ScanModel(catalog: catalog, analytics: analytics) }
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
    private func content(_ model: ScanModel) -> some View {
        switch model.phase {
        case .camera:
            cameraScreen(model)
        case .reading:
            reading(model)
        case .review(let result):
            ScanReviewView(result: result, mode: mode, model: model, feedback: $feedback,
                           onSearch: { searching = true }, onRetake: { model.next() }, onFinish: { dismiss() })
        case .noMatch(let reading, let photo):
            noMatch(reading, photo: photo, model: model)
        case .failed(let error):
            EmptyStateView(
                title: error == .offline ? "You're offline" : "Couldn't look the card up",
                message: error == .offline
                    ? "The card was read on your phone, but finding it in the catalog needs a connection."
                    : "The card was read on your phone, but the catalog isn't answering. Try again in a moment.",
                actionTitle: "Try again", actionKind: .selected
            ) { Task { await model.retry() } }
        }
    }

    // MARK: Camera

    private func cameraScreen(_ model: ScanModel) -> some View {
        VStack(spacing: 0) {
            ZStack {
                BindleColor.cameraBackground
                if case .running = camera.status {
                    CameraPreview(session: camera.session)
                        .accessibilityHidden(true)
                }
                cardGuide
                if case .unavailable(let message) = camera.status {
                    Text(message)
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.cameraGuide)
                        .frame(maxWidth: 260, alignment: .leading)
                        .accessibilityIdentifier("scan.cameraUnavailable")
                }
            }
            .clipped()
            .task { await camera.start() }
            bottomBar(model)
        }
    }

    /// A card-shaped frame to line the card up in.
    private var cardGuide: some View {
        RoundedRectangle(cornerRadius: BindleRadius.card)
            .strokeBorder(BindleColor.cameraGuide, lineWidth: 2)
            .aspectRatio(CGFloat(CardRecognizer.cardAspect), contentMode: .fit)
            .padding(BindleSpacing.xl)
            .accessibilityHidden(true)
    }

    private func bottomBar(_ model: ScanModel) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(model.addedCount > 0
                 ? "\(model.addedCount) added. Fit the next card in the frame."
                 : "Fit the card in the frame, away from glare.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityIdentifier("scan.hint")
            HStack(spacing: BindleSpacing.xs) {
                choosePhotoButton(model)
                // No camera (simulator, or permission off): Choose photo is the only action.
                if !cameraUnavailable {
                    Button {
                        camera.capture { photo in Task { await model.scan(photo) } }
                    } label: {
                        Label("Take photo", systemImage: "camera")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(camera.status != .running)
                    .accessibilityIdentifier("scan.capture")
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
    private func choosePhotoButton(_ model: ScanModel) -> some View {
        // With no camera, choosing a photo is the screen's one action.
        let style = PillButtonStyle(kind: cameraUnavailable ? .primary : .plain)
        if Self.usesFixturePhoto {
            Button { Task { await model.scan(ScanFixture.photo()) } } label: {
                Text("Choose photo").frame(maxWidth: .infinity)
            }
            .buttonStyle(style)
            .accessibilityIdentifier("scan.choosePhoto")
        } else {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text("Choose photo").frame(maxWidth: .infinity)
            }
            .buttonStyle(style)
            .accessibilityIdentifier("scan.choosePhoto")
        }
    }

    private var cameraUnavailable: Bool {
        if case .unavailable = camera.status { return true }
        return false
    }

    // MARK: Reading and no match

    private func reading(_ model: ScanModel) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            if let photo = model.lastPhoto {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 280)
                    .accessibilityHidden(true)
            }
            HStack(spacing: BindleSpacing.xs) {
                ProgressView()
                Text("Reading the card…")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("scan.reading")
            Spacer(minLength: 0)
        }
        .padding(BindleSpacing.pageMargin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func noMatch(_ reading: ScanReading, photo: UIImage, model: ScanModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 220)
                    .accessibilityHidden(true)
                Text(reading.isEmpty ? "Couldn't read this card" : "No card matched")
                    .font(BindleFont.title)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("scan.noMatch")
                Text(Self.describe(reading))
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                Text("Fill the frame with the card, avoid glare, and try it out of its sleeve.")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                Button("Try again") { model.next() }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("scan.tryAgain")
                Button("Search for it") { searching = true }
                    .buttonStyle(PlainTextButtonStyle(weight: .semibold))
                    .accessibilityIdentifier("scan.search")
            }
            .padding(BindleSpacing.pageMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Read “Pikachu” and 58/102." for the no-match screen.
    static func describe(_ reading: ScanReading) -> String {
        var parts: [String] = []
        if let name = reading.name { parts.append("“\(name)”") }
        if let number = reading.number { parts.append(reading.total.map { "\(number)/\($0)" } ?? number) }
        return parts.isEmpty ? "No name or number could be read." : "Read \(parts.joined(separator: " and "))."
    }
}
