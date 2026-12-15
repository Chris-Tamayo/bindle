import SwiftUI

/// Discover's weekly theme entry point (PRD: Information architecture,
/// "weekly theme entry point"). Shown only while a theme runs.
struct ThemeBanner: View {
    let theme: WeeklyTheme

    var body: some View {
        NavigationLink(value: theme) {
            HStack(spacing: BindleSpacing.sm) {
                VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                    Text("This week's theme")
                        .font(BindleFont.eyebrow)
                        .foregroundStyle(BindleColor.secondaryInk)
                    Text(theme.title)
                        .font(BindleFont.body(.semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text("\(theme.pageCountLabel) · \(theme.dateRange())")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(BindleIcon.chevron)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, BindleSpacing.sm)
            .padding(.vertical, BindleSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: BindleMetrics.minTapTarget, alignment: .leading)
            .background(BindleColor.well, in: RoundedRectangle(cornerRadius: BindleRadius.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("discover.theme")
    }
}

/// Loads the running theme for Discover and the publish sheet.
@Observable @MainActor
final class CurrentThemeModel {
    private(set) var theme: WeeklyTheme?
    private let service: any ThemeService

    init(service: any ThemeService) {
        self.service = service
    }

    func load() async {
        theme = await service.currentTheme()
    }
}

/// A theme's pages, plus earlier themes under the running one.
@Observable @MainActor
final class ThemePagesModel {
    enum Phase: Equatable {
        case loading
        case loaded([PublicPage])
        case failed(offline: Bool)
    }

    let theme: WeeklyTheme
    var sort: ThemeSort = .saves
    private(set) var phase: Phase = .loading
    private(set) var earlier: [WeeklyTheme] = []
    private let service: any ThemeService

    init(theme: WeeklyTheme, service: any ThemeService) {
        self.theme = theme
        self.service = service
    }

    func load() async {
        do {
            phase = .loaded(try await service.pages(in: theme, sort: sort))
        } catch {
            phase = .failed(offline: error as? SupabaseError == .offline)
        }
        if theme.isCurrent, earlier.isEmpty {
            earlier = ((try? await service.themes(limit: 8)) ?? []).filter { !$0.isCurrent }
        }
    }
}

/// A theme's page: its prompt, how to join, its pages, earlier themes.
struct ThemeView: View {
    let theme: WeeklyTheme
    @Environment(\.themes) private var service
    @State private var model: ThemePagesModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                header
                if let model {
                    OptionBoxes(options: ThemeSort.allCases, selection: Bindable(model).sort, title: \.title, identifier: "theme.sort")
                    pages(model)
                    if !model.earlier.isEmpty { earlier(model.earlier) }
                }
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationTitle(theme.isCurrent ? "This week's theme" : "Theme")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if model == nil { model = ThemePagesModel(theme: theme, service: service) } }
        .task(id: model?.sort) { await model?.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(theme.title)
                .font(BindleFont.title)
                .tracking(BindleTracking.title)
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            if !theme.prompt.isEmpty {
                Text(theme.prompt)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
            }
            Text("\(theme.dateRange()) · \(theme.hashtag)")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
            if theme.isCurrent {
                Text("To join, publish a new page this week and turn on \u{201C}Add to this week's theme\u{201D}.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("theme.howToJoin")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func pages(_ model: ThemePagesModel) -> some View {
        switch model.phase {
        case .loading:
            SkeletonPageGrid()
        case .failed(let offline):
            note(offline ? "You're offline. Theme pages need a connection." : "Theme pages didn't load. Try again in a moment.")
        case .loaded(let pages) where pages.isEmpty:
            note(theme.isCurrent ? "No pages yet. Yours could be the first." : "No pages joined this theme.")
        case .loaded(let pages):
            LazyVGrid(columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())], spacing: BindleSpacing.md) {
                ForEach(pages) { page in
                    NavigationLink(value: page) { PublicPageCell(page: page) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("themePage.\(page.title)")
                }
            }
        }
    }

    private func earlier(_ themes: [WeeklyTheme]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Earlier themes")
                .font(BindleFont.sectionTitle)
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, BindleSpacing.xs)
            ForEach(themes) { theme in
                NavigationLink(value: theme) {
                    HStack {
                        VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                            Text(theme.title).font(BindleFont.body).foregroundStyle(BindleColor.ink)
                            Text("\(theme.dateRange()) · \(theme.pageCountLabel)")
                                .font(BindleFont.meta)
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
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("theme.earlier.\(theme.tag)")
                Divider()
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BindleFont.meta)
            .foregroundStyle(BindleColor.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("theme.note")
    }
}
