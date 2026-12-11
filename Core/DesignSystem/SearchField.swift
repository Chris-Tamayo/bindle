import SwiftUI
import UIKit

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

    // A search field to VoiceOver and to UI tests, not a plain text field.
    override var accessibilityTraits: UIAccessibilityTraits {
        get { super.accessibilityTraits.union(.searchField) }
        set { super.accessibilityTraits = newValue }
    }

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

    // UISearchTextField sizes the placeholder to its text measured in the
    // system font; Inter is wider, so that cut "Search binders by card" short.
    // Give the placeholder the same full-width rect the typed text gets.
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        textRect(forBounds: bounds)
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
            // Wraps rather than truncates at the largest text sizes.
            Text(prompt)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.inter(.callout))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: BindleMetrics.fieldHeight)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
        .contentShape(Rectangle())
    }
}
