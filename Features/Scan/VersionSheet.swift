import SwiftUI

/// Asks which version of a scanned card it is: the same card in another set,
/// with a promo stamp or in another foil (owner, 2026-12-23). Likeliest first.
/// Closing it keeps the likeliest.
struct VersionSheet: View {
    let versions: [ScanCandidate]
    let photo: UIImage
    let onChoose: (ScanCandidate) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                HStack(alignment: .top, spacing: BindleSpacing.sm) {
                    VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                        Text("Which version is it?")
                            .font(BindleFont.title)
                            .foregroundStyle(BindleColor.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("versionSheet.title")
                        Text("\(versions.first.map { ScanText.printedName($0.card.name) } ?? "This card") has \(versions.count) versions. "
                             + "Compare the picture, set and number with your card.")
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64)
                        .accessibilityLabel("Your photo of the card")
                }
                VersionList(versions: versions, selected: nil) { version in
                    onChoose(version)
                    dismiss()
                }
                Button { dismiss() } label: {
                    Text("Not sure").frame(maxWidth: .infinity)
                }
                .buttonStyle(PlainTextButtonStyle())
                .accessibilityIdentifier("versionSheet.notSure")
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.top, BindleSpacing.lg)
            .padding(.bottom, BindleSpacing.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(BindleColor.background)
    }
}

/// Versions of one card as rows: picture, name, set, number and year.
struct VersionList: View {
    let versions: [ScanCandidate]
    /// The version in use, if one is settled.
    let selected: String?
    let onChoose: (ScanCandidate) -> Void

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(versions) { version in
                Button { onChoose(version) } label: { row(version) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(version.card.name), \(Self.detail(version))")
                    .accessibilityAddTraits(version.id == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("version.\(version.card.providerId)")
            }
        }
    }

    private func row(_ version: ScanCandidate) -> some View {
        HStack(spacing: BindleSpacing.row) {
            CardThumbnail(card: version.card)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                Text(version.card.name)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text(Self.detail(version))
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if version.id == selected {
                Image(systemName: "checkmark")
                    .font(BindleIcon.badge)
                    .foregroundStyle(BindleColor.ink)
            }
        }
        .padding(.vertical, BindleSpacing.row)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth) }
    }

    /// "Base Set 2 · 4 · 2000 · EN"
    static func detail(_ version: ScanCandidate) -> String {
        [version.card.setAndNumber, version.year, version.card.language.shortLabel].compactMap { $0 }.joined(separator: " · ")
    }
}
