import SwiftData
import SwiftUI

/// The 100% moment: a short burst of confetti, a success haptic, a seal and
/// an offer to share the page as a picture. Dismissed with Done; it never
/// blocks the screen and never asks twice. Reduce Motion (and UI tests,
/// which need the app to go idle) get the card without the burst.
struct CelebrationCard: View {
    let milestone: CompletionCelebration.Milestone
    let onDone: () -> Void

    private static let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.modelContext) private var context
    @State private var appeared = false
    @State private var isSharing = false

    private var reduceMotion: Bool { systemReduceMotion || Self.isUITesting }

    var body: some View {
        VStack(spacing: BindleSpacing.sm) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 40))
                .foregroundStyle(BindleColor.ink)
                .accessibilityHidden(true)
            VStack(spacing: BindleSpacing.xxs) {
                Text(milestone.kind.headline)
                    .font(BindleFont.title)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("celebration.headline")
                Text("\(milestone.title) is 100% owned.")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if milestone.pageID != nil {
                Button { Task { await share() } } label: {
                    HStack(spacing: BindleSpacing.xs) {
                        if isSharing { ProgressView() }
                        Text(isSharing ? "Making the picture…" : "Share page image")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .primary))
                .disabled(isSharing)
                .accessibilityIdentifier("celebration.share")
            }
            Button(action: onDone) {
                Text("Done").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: .secondary))
            .accessibilityIdentifier("celebration.done")
        }
        .padding(BindleSpacing.md)
        .background(BindleColor.surface)
        .overlay(Rectangle().strokeBorder(BindleColor.ink, lineWidth: 1))
        .overlay(alignment: .top) {
            if !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.bottom, 64)
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            appeared = true
            UIAccessibility.post(notification: .announcement, argument: "\(milestone.kind.headline). \(milestone.title) is 100% owned.")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("celebration")
    }

    private func share() async {
        guard let id = milestone.pageID else { return }
        isSharing = true
        defer { isSharing = false }
        let descriptor = FetchDescriptor<Page>(predicate: #Predicate { $0.id == id })
        guard let page = try? context.fetch(descriptor).first else { return }
        await PageImageExport.share(page)
    }
}

/// One burst of small paper squares that rise and fall once (about 1.6 s), then stop.
private struct ConfettiBurst: View {
    @State private var start = Date.now
    @State private var finished = false
    private let pieces: [Piece] = (0..<36).map { Piece(seed: $0) }
    private let duration: TimeInterval = 1.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: finished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                guard !finished, elapsed < duration else { return }
                let progress = elapsed / duration
                for piece in pieces {
                    let x = size.width / 2 + piece.spread * size.width * 0.5 * progress
                    let y = -piece.lift * 160 * progress + 260 * progress * progress
                    let rect = CGRect(x: x, y: y, width: 6, height: 9)
                    let rotated = Path(rect).applying(
                        CGAffineTransform(translationX: rect.midX, y: rect.midY)
                            .rotated(by: piece.spin * progress * .pi * 4)
                            .translatedBy(x: -rect.midX, y: -rect.midY)
                    )
                    context.opacity = 1 - progress
                    context.fill(rotated, with: .color(piece.isInk ? BindleColor.ink : BindleColor.secondaryInk))
                }
            }
        }
        .frame(height: 280)
        .offset(y: -140)
        .accessibilityHidden(true)
        .task {
            // Stop drawing once the burst is over: nothing animates forever.
            try? await Task.sleep(for: .seconds(duration))
            finished = true
        }
    }

    private struct Piece {
        let spread: Double
        let lift: Double
        let spin: Double
        let isInk: Bool

        init(seed: Int) {
            // Fixed, varied values: no randomness, so it looks the same each time.
            let unit = Double((seed * 37) % 36) / 35
            spread = unit * 2 - 1
            lift = 0.6 + Double((seed * 11) % 7) / 10
            spin = Double((seed * 5) % 9) / 8 - 0.5
            isInk = seed.isMultiple(of: 2)
        }
    }
}
