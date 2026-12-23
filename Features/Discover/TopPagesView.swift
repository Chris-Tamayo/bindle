import SwiftUI

struct TopPagesRoute: Hashable {}

/// This week's link to the full Top pages (this month, all time), above the feed.
struct TopPagesLink: View {
    var body: some View {
        NavigationLink(value: TopPagesRoute()) {
            // Side by side when it fits, stacked at large text sizes, never clipped.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BindleSpacing.xxs) {
                    caption.fixedSize()
                    Spacer(minLength: BindleSpacing.xs)
                    link.fixedSize()
                }
                VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                    caption.fixedSize(horizontal: false, vertical: true)
                    link.fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, BindleSpacing.xs)
            }
            .font(BindleFont.meta)
            .frame(maxWidth: .infinity, minHeight: BindleMetrics.minTapTarget)
            .padding(.horizontal, BindleSpacing.pageMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Top pages this month and of all time")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("discover.top")
    }

    private var caption: some View {
        Text("Ranked by saves in the last 7 days")
            .foregroundStyle(BindleColor.secondaryInk)
    }

    private var link: some View {
        HStack(spacing: BindleSpacing.xxs) {
            Text("Month, all time")
                .foregroundStyle(BindleColor.ink)
                .underline()
            Image(systemName: "chevron.right")
                .font(BindleIcon.chevron)
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityHidden(true)
        }
    }
}

/// The ranked list behind Top: loads a period, keeps the others it loaded.
@Observable @MainActor
final class TopPagesModel {
    enum Phase: Equatable {
        case loading
        case loaded([PublicPage])
        case failed(offline: Bool)
    }

    var period: TopPeriod = .week
    private(set) var phase: Phase = .loading
    private var cache: [TopPeriod: [PublicPage]] = [:]
    private let service: any TopPagesService

    init(service: any TopPagesService) {
        self.service = service
    }

    func load(refresh: Bool = false) async {
        if !refresh, let pages = cache[period] {
            phase = .loaded(pages)
            return
        }
        if cache[period] == nil { phase = .loading }
        let period = period
        do {
            let pages = try await service.topPages(period, limit: 50)
            cache[period] = pages
            if period == self.period { phase = .loaded(pages) }
        } catch {
            if period == self.period { phase = .failed(offline: error as? SupabaseError == .offline) }
        }
    }
}

/// Top pages: most saved this week, this month or of all time, likes breaking
/// ties. Automatic from saves and likes; nothing to set up.
struct TopPagesView: View {
    @Environment(\.topPages) private var service
    @State private var model: TopPagesModel?

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                OptionBoxes(options: TopPeriod.allCases, selection: Bindable(model).period, title: \.title, identifier: "top.period")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.vertical, BindleSpacing.xs)
                content(model)
            } else {
                Spacer(minLength: 0)
            }
        }
        .background(BindleColor.background)
        .navigationTitle("Top pages")
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .onAppear { if model == nil { model = TopPagesModel(service: service) } }
        .task(id: model?.period) { await model?.load() }
    }

    @ViewBuilder
    private func content(_ model: TopPagesModel) -> some View {
        switch model.phase {
        case .loading:
            ScrollView { SkeletonTextRows().padding(BindleSpacing.pageMargin) }
                .scrollDisabled(true)
        case .failed(let offline):
            EmptyStateView(
                title: offline ? "You're offline" : "Top pages didn't load",
                message: offline ? "Top pages need a connection." : "Try again in a moment.",
                actionTitle: "Retry",
                actionKind: .selected
            ) {
                Task { await model.load(refresh: true) }
            }
        case .loaded(let pages) where pages.isEmpty:
            EmptyStateView(
                title: "No saves \(model.period == .all ? "yet" : model.period.title.lowercased())",
                message: "Pages people save show up here. Publish one and share it to get it going."
            )
        case .loaded(let pages):
            // A ScrollView, not a List: List rows can report clipped text
            // on iOS 17/18 that no element owns (as custom master sets did).
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                        NavigationLink(value: page) { TopPageRow(rank: index + 1, page: page, period: model.period) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("top.page.\(index + 1)")
                        Divider()
                    }
                }
                .padding(.horizontal, BindleSpacing.pageMargin)
            }
            .refreshable { await model.load(refresh: true) }
        }
    }
}

/// "1  [preview]  Eeveelutions / @ash / 12 saves this week · 3 likes"
struct TopPageRow: View {
    let rank: Int
    let page: PublicPage
    let period: TopPeriod

    var body: some View {
        HStack(alignment: .top, spacing: BindleSpacing.row) {
            Text("\(rank)")
                .font(BindleFont.title.monospacedDigit())
                .foregroundStyle(BindleColor.ink)
                .fixedSize()
                .frame(minWidth: 28, alignment: .leading)
            PublicPagePreview(grid: page.grid)
                .frame(width: 84)
            VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                Text(page.title)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text(page.creatorLabel)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                Text(page.periodLabel(period))
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(BindleIcon.chevron)
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, BindleSpacing.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(rank), \(page.title), \(page.creatorLabel), \(page.periodLabel(period))")
    }
}
