import SwiftUI
import UIKit

/// The keyboard accessory applies formatting to the selection. Markdown keeps drafts portable.
struct MarkdownDraftEditor: UIViewRepresentable {
    @Binding var text: String
    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.textColor = .label
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.delegate = context.coordinator
        view.text = text
        view.accessibilityLabel = "Event description"
        context.coordinator.view = view
        let toolbar = UIToolbar()
        toolbar.sizeToFit()
        let items: [(String, String)] = [("H₁", "# "), ("H₂", "## "), ("B", "**"), ("I", "*"), ("Link", "link"), ("•", "- "), ("1.", "1. "), ("❞", "> ")]
        toolbar.items = items.map { title, marker in
            let item = UIBarButtonItem(title: title, primaryAction: UIAction { [weak coordinator = context.coordinator] _ in coordinator?.format(marker) })
            item.accessibilityLabel = ["# ": "Heading", "## ": "Subheading", "**": "Bold", "*": "Italic", "link": "Insert link", "- ": "Bulleted list", "1. ": "Numbered list", "> ": "Quote"][marker]
            return item
        } + [UIBarButtonItem(systemItem: .flexibleSpace), UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak view] _ in view?.resignFirstResponder() })]
        view.inputAccessoryView = toolbar
        DispatchQueue.main.async { view.becomeFirstResponder() }
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.text = $text
        if view.text != text { view.text = text }
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        weak var view: UITextView?
        init(text: Binding<String>) { self.text = text }
        func textViewDidChange(_ textView: UITextView) { text.wrappedValue = textView.text }
        func format(_ marker: String) {
            guard let view, let range = view.selectedTextRange else { return }
            let selection = view.text(in: range) ?? ""
            let value: String
            if marker == "**" || marker == "*" { value = marker + (selection.isEmpty ? "text" : selection) + marker }
            else if marker == "link" { value = "[" + (selection.isEmpty ? "link text" : selection) + "](https://)" }
            else { value = "\n" + marker + selection }
            view.replace(range, withText: value)
            text.wrappedValue = view.text
        }
    }
}

struct AuthoredDescription: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                let heading = line.hasPrefix("# ") || line.hasPrefix("## ")
                let value = line.hasPrefix("## ") ? String(line.dropFirst(3)) : line.hasPrefix("# ") ? String(line.dropFirst(2)) : line
                Text((try? AttributedString(markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(value))
                    .font(.koho(heading ? .headline : .body))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }.textSelection(.enabled)
    }
}
