import SwiftUI
import UIKit

// Squarespace-inspired controls (Docs/design/SPEC.md): square corners, 1pt
// outlines that meet 3:1, underline tabs, and a root header that keeps a
// screen's actions on the same row as its title.

/// A root tab's header: title on the left, actions on the right, one row.
/// The screen hides the system navigation bar (`.rootScreen(title:)`).
struct ScreenHeader<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: Actions
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.actions = actions()
    }

    var body: some View {
        // Accessibility sizes put the actions under the title rather than squeezing it.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: BindleSpacing.xs))
        layout {
            Text(title)
                .font(BindleFont.screenTitle)
                .tracking(BindleFont.screenTitleTracking)
                .foregroundStyle(BindleColor.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("screen.title")
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: 0) { actions }
                .padding(.trailing, -10) // optical: icons line up with the page margin
        }
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.top, BindleSpacing.xs)
        .padding(.bottom, BindleSpacing.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension ScreenHeader where Actions == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// A plain icon button for headers: no glass circle, 44pt target, spoken label.
struct HeaderIconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HeaderIcon(systemImage: systemImage)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// The glyph a header button or menu shows, sized as a 44pt target.
struct HeaderIcon: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(BindleIcon.large)
            .foregroundStyle(BindleColor.ink)
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
    }
}

/// A text button for headers and toolbars, such as Edit, Cancel and Done.
/// Semibold for the action that confirms a sheet (Save, Create).
struct HeaderTextButton: View {
    let title: String
    var weight: Font.Weight = .medium
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PlainTextButtonStyle(weight: weight))
            .lineLimit(1)
            // A toolbar offers only the 44pt minimum, which would break "Cancel"
            // in two. Sizing the whole button to its text keeps it all tappable.
            .fixedSize()
    }
}

/// Bare ink text on a 44pt target: no outline, fill or glass. For buttons that
/// leave or finish a screen (Later, Cancel, Done), in a toolbar or under a
/// primary button (owner, 2026-12-22).
struct PlainTextButtonStyle: ButtonStyle {
    var weight: Font.Weight = .medium

    func makeBody(configuration: Configuration) -> some View {
        PlainTextBody(configuration: configuration, weight: weight)
    }
}

/// A view, so it can read whether the button is enabled.
private struct PlainTextBody: View {
    let configuration: ButtonStyleConfiguration
    let weight: Font.Weight
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(BindleFont.body(weight))
            .foregroundStyle(BindleColor.ink)
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    /// A root tab screen: the system bar is hidden (the screen draws a
    /// `ScreenHeader`), but the title still names the back button of pushed screens.
    func rootScreen(title: String) -> some View {
        navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
    }
}

/// Small UPPERCASE grey label over a list section or a field.
struct EyebrowLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(BindleFont.eyebrow)
            .tracking(0.6)
            .foregroundStyle(BindleColor.secondaryInk)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Underline tabs

/// Tabs that switch what a screen shows: equal-width labels with a 2pt ink
/// underline under the selected one, and a hairline under the row.
struct UnderlineTabs<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    /// Prefix for each tab's accessibility identifier, e.g. "binders.segment".
    var identifier: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    if reduceMotion {
                        selection = option
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) { selection = option }
                    }
                } label: {
                    Text(title(option))
                        .font(isSelected ? BindleFont.body(.semibold) : BindleFont.body)
                        .foregroundStyle(isSelected ? BindleColor.ink : BindleColor.secondaryInk)
                        // Wraps rather than shrinks: on a small phone or at large text
                        // a one-line, scaled label reads as clipped (CI audit, iPhone SE).
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(BindleColor.accent)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(identifier.map { "\($0).\(title(option))" } ?? title(option))
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
        }
        .accessibilityElement(children: .contain)
    }
}

/// English / Japanese as underline tabs, the app's tabs everywhere else.
/// Tab identifiers are "<identifier>.English" and "<identifier>.Japanese".
struct LanguageTabs: View {
    @Binding var selection: CardLanguage
    let identifier: String

    var body: some View {
        UnderlineTabs(
            options: CardLanguage.allCases,
            selection: $selection,
            title: { $0 == .en ? "English" : "Japanese" },
            identifier: identifier
        )
        .padding(.horizontal, BindleSpacing.pageMargin)
        .padding(.top, BindleSpacing.xxs)
    }
}

// MARK: - Option boxes

/// A choice among a few values (language, tier): square boxes with a 1pt
/// outline; the selected one is solid ink.
struct OptionBoxes<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var identifier: String?

    var body: some View {
        HStack(spacing: BindleSpacing.xs) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    Text(title(option))
                        .font(BindleFont.body(isSelected ? .semibold : .regular))
                        // Wraps at large text sizes rather than shrinking or clipping.
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, BindleSpacing.xxs)
                        .foregroundStyle(isSelected ? BindleColor.background : BindleColor.ink)
                        .frame(maxWidth: .infinity, minHeight: BindleMetrics.minTapTarget)
                        .background(Rectangle().fill(isSelected ? BindleColor.ink : BindleColor.surface))
                        .overlay(Rectangle().strokeBorder(isSelected ? BindleColor.ink : BindleColor.fieldBorder,
                                                          lineWidth: BindleMetrics.hairlineWidth))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(identifier.map { "\($0).\(title(option))" } ?? title(option))
            }
        }
    }
}

// MARK: - Lists

extension View {
    /// A plain list row on the page margins, with a full-width hairline divider
    /// (Squarespace lists: no inset grouped cards).
    func bindleRow(vertical: CGFloat = 12) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: BindleSpacing.pageMargin,
                                 bottom: vertical, trailing: BindleSpacing.pageMargin))
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(BindleColor.hairline)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    /// A plain list on the page background.
    func bindleList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .environment(\.defaultMinListHeaderHeight, 0)
    }
}

/// A list section label: eyebrow text on the page background, with room above.
struct ListSectionLabel: View {
    let text: String
    var trailing: String?

    init(_ text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            EyebrowLabel(text)
            Spacer(minLength: BindleSpacing.xs)
            if let trailing {
                Text(trailing)
                    .font(BindleFont.eyebrow.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
        .padding(.top, BindleSpacing.md)
        .padding(.bottom, BindleSpacing.xxs)
        .padding(.horizontal, BindleSpacing.pageMargin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets())
        .background(BindleColor.background)
    }
}

// MARK: - Bottom bars

extension View {
    /// A sheet's one primary button, docked under its content: surface with a
    /// hairline on top (DESIGN.md, Sheets).
    func sheetActionBar(@ViewBuilder content: () -> some View) -> some View {
        let bar = VStack(alignment: .leading, spacing: BindleSpacing.xs, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.row)
            .background(BindleColor.surface)
            .overlay(alignment: .top) {
                Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
            }
        return safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }
}

// MARK: - Plain toolbars (DESIGN.md rule 8)

extension ToolbarContent {
    /// iOS 26 draws toolbar items on a round glass background. MyBinder's
    /// toolbar buttons are plain glyphs and text, so hide it.
    @ToolbarContentBuilder
    func plainToolbarItem() -> some ToolbarContent {
        // CI builds with the iOS 18 SDK (Swift 6.1), which lacks this API;
        // Xcode 26+ (Swift 6.2+) compiles it in.
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

extension View {
    /// A pushed screen's back button as a plain chevron (no glass circle),
    /// 44pt target, spoken "Back". Swipe-from-edge still goes back.
    func plainBackButton() -> some View {
        modifier(PlainBackButton())
    }
}

private struct PlainBackButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        HeaderIcon(systemImage: "chevron.backward")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("nav.back")
                }
                .plainToolbarItem()
            }
    }
}

/// Hiding the system back button also turns off swipe-to-go-back; this
/// turns it back on for every navigation stack in the app.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

/// A quiet underlined text action, for inline links such as "Start a master set".
struct InlineLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BindleFont.meta(.semibold))
            .foregroundStyle(BindleColor.ink)
            .underline()
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
    }
}
