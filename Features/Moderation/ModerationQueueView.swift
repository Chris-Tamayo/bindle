import SwiftUI

/// Admin-only review queue: oldest reports first (PRD: Moderation).
struct ModerationQueueView: View {
    @Environment(\.moderation) private var moderation
    @State private var items: [ModerationItem]?
    @State private var errorText: String?

    var body: some View {
        List {
            if let items, items.isEmpty {
                Text("Nothing to review.").foregroundStyle(BindleColor.secondaryInk)
            }
            ForEach(items ?? []) { item in
                ModerationRow(item: item) { await perform($0, on: item) }
            }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        }
        .overlay { if items == nil, errorText == nil { ProgressView() } }
        .navigationTitle("Moderation")
        .plainBackButton()
        .task { await load() }
        .refreshable { await load() }
    }

    enum Decision {
        case moderate(ModerationAction), suspend, dismiss
    }

    private func load() async {
        do {
            items = try await moderation.queue()
            errorText = nil
        } catch {
            errorText = PageSocialModel.message(for: error, doing: "load the queue")
        }
    }

    private func perform(_ decision: Decision, on item: ModerationItem) async {
        do {
            switch decision {
            case .moderate(let action):
                try await moderation.moderatePage(item.targetId, action: action, note: nil)
            case .suspend:
                guard let owner = item.ownerId else { return }
                try await moderation.suspend(owner, days: 7, note: nil)
            case .dismiss:
                try await moderation.dismissReports(on: item.isPage ? .page(item.targetId) : .user(item.targetId), note: nil)
            }
            await load()
        } catch {
            errorText = PageSocialModel.message(for: error, doing: "apply that")
        }
    }
}

private struct ModerationRow: View {
    let item: ModerationItem
    let act: (ModerationQueueView.Decision) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            Text(item.title ?? (item.isPage ? "Page" : "Collector"))
                .font(BindleFont.body(.semibold))
            Text("\(item.isPage ? "Page" : "User") · @\(item.ownerUsername ?? "unknown") · "
                 + "\(item.reportCount) report\(item.reportCount == 1 ? "" : "s")\(item.isHeld ? " · held" : "")")
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            Text(item.reasonLabels).font(BindleFont.meta)
            ForEach(item.details ?? [], id: \.self) { detail in
                Text("\u{201C}\(detail)\u{201D}").font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
            Menu("Decide") {
                if item.isPage {
                    Button("Restore") { Task { await act(.moderate(.restore)) } }
                    Button("Hold") { Task { await act(.moderate(.hold)) } }
                    Button("Remove page", role: .destructive) { Task { await act(.moderate(.remove)) } }
                }
                if item.ownerId != nil {
                    Button("Suspend owner 7 days", role: .destructive) { Task { await act(.suspend) } }
                }
                Button("Dismiss reports") { Task { await act(.dismiss) } }
            }
            .font(BindleFont.meta(.semibold))
        }
        .padding(.vertical, BindleSpacing.xxs)
    }
}
