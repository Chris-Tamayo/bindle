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
            .font(.system(size: 19, weight: .regular))
            .foregroundStyle(BindleColor.ink)
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
    }
}

/// A text button for headers, such as Edit and Done.
struct HeaderTextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(BindleFont.body(.medium))
            .foregroundStyle(BindleColor.ink)
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(BindleColor.ink)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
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

// MARK: - Search field

/// The app's search field: square, 1pt outline that meets 3:1, magnifier and
/// clear button. A real `UISearchTextField` underneath, so VoiceOver, the
/// keyboard's Search key and UI tests (`app.searchFields`) treat it as one.
struct BindleSearchField: View {
    @Binding var text: String
    let prompt: String
    var isFocused: Binding<Bool>?
    var onSubmit: () -> Void = {}

    init(text: Binding<String>, prompt: String, isFocused: Binding<Bool>? = nil, onSubmit: @escaping () -> Void = {}) {
        _text = text
        self.prompt = prompt
        self.isFocused = isFocused
        self.onSubmit = onSubmit
    }

    var body: some View {
        SearchTextFieldRepresentable(text: $text, prompt: prompt, isFocused: isFocused, onSubmit: onSubmit)
            .frame(minHeight: BindleMetrics.fieldHeight)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SearchTextFieldRepresentable: UIViewRepresentable {
    @Binding var text: String
    let prompt: String
    var isFocused: Binding<Bool>?
    var onSubmit: () -> Void

    func makeUIView(context: Context) -> BorderedSearchTextField {
        let field = BorderedSearchTextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: BorderedSearchTextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        if field.placeholderText != prompt {
            field.placeholderText = prompt
            // Spoken as "Find a set, search field", and how UI tests find it.
            field.accessibilityLabel = prompt
        }
        if let isFocused {
            if isFocused.wrappedValue, !field.isFirstResponder {
                DispatchQueue.main.async { field.becomeFirstResponder() }
            } else if !isFocused.wrappedValue, field.isFirstResponder {
                DispatchQueue.main.async { field.resignFirstResponder() }
            }
        }
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BorderedSearchTextField, context: Context) -> CGSize? {
        let font = uiView.font ?? .preferredFont(forTextStyle: .body)
        let height = max(BindleMetrics.fieldHeight, ceil(font.lineHeight) + 24)
        return CGSize(width: proposal.width ?? 320, height: height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SearchTextFieldRepresentable

        init(parent: SearchTextFieldRepresentable) { self.parent = parent }

        @objc func changed(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if parent.isFocused?.wrappedValue == false { parent.isFocused?.wrappedValue = true }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if parent.isFocused?.wrappedValue == true { parent.isFocused?.wrappedValue = false }
        }

        func textFieldShouldClear(_ textField: UITextField) -> Bool {
            parent.text = ""
            return true
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            textField.resignFirstResponder()
            return true
        }
    }
}

/// Square, outlined, Inter. Re-resolves its border color when light/dark changes.
final class BorderedSearchTextField: UISearchTextField {
    var placeholderText: String = "" {
        didSet { applyPlaceholder() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        borderStyle = .none
        backgroundColor = UIColor(BindleHex.surface)
        textColor = UIColor(BindleHex.ink)
        tintColor = UIColor(BindleHex.ink)
        font = InterFace.uiFont(.body, size: 16, weight: .regular)
        adjustsFontForContentSizeCategory = true
        layer.cornerRadius = 0
        layer.borderWidth = BindleMetrics.hairlineWidth
        leftView?.tintColor = UIColor(BindleHex.secondaryInk)
        clearButtonMode = .whileEditing
        applyBorder()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        applyBorder()
        applyPlaceholder()
    }

    // Room for the magnifier and the text, like a 48pt Squarespace field.
    override func textRect(forBounds bounds: CGRect) -> CGRect {
        super.textRect(forBounds: bounds).insetBy(dx: 4, dy: 0)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        super.editingRect(forBounds: bounds).insetBy(dx: 4, dy: 0)
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        super.placeholderRect(forBounds: bounds).insetBy(dx: 4, dy: 0)
    }

    override func leftViewRect(forBounds bounds: CGRect) -> CGRect {
        super.leftViewRect(forBounds: bounds).offsetBy(dx: 6, dy: 0)
    }

    private func applyBorder() {
        layer.borderColor = UIColor(BindleHex.fieldBorder).resolvedColor(with: traitCollection).cgColor
    }

    private func applyPlaceholder() {
        attributedPlaceholder = NSAttributedString(
            string: placeholderText,
            attributes: [.foregroundColor: UIColor(BindleHex.secondaryInk), .font: font as Any]
        )
    }
}

/// A tappable stand-in that looks like `BindleSearchField` (Discover opens a
/// search screen rather than searching in place).
struct SearchFieldLook: View {
    let prompt: String

    var body: some View {
        HStack(spacing: BindleSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(BindleColor.secondaryInk)
            Text(prompt)
                .foregroundStyle(BindleColor.secondaryInk)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .font(.inter(.callout))
        .padding(.horizontal, 12)
        .frame(minHeight: BindleMetrics.fieldHeight)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
        .contentShape(Rectangle())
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
