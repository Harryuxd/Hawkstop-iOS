import SwiftUI
import UIKit

// MARK: - Document model

/// Paragraph styles the editor offers. Each maps to one Markdown line prefix.
enum RichBlock: String, CaseIterable {
    case body, heading1, heading2, bullet, numbered, quote

    var isList: Bool { self == .bullet || self == .numbered }

    func marker(number: Int = 1) -> String {
        switch self {
        case .bullet: "• "
        case .numbered: "\(number). "
        default: ""
        }
    }
}

extension NSAttributedString.Key {
    static let richBlock = NSAttributedString.Key("HawkstopRichBlock")
    static let richBold = NSAttributedString.Key("HawkstopRichBold")
    static let richItalic = NSAttributedString.Key("HawkstopRichItalic")
}

/// Descriptions are stored as Markdown so drafts stay portable and the detail sheet can render them; the editor
/// works on semantic attributes (block, bold, italic, link) and draws them with `RichTextStyle`.
enum RichMarkdown {
    struct Line {
        var block: RichBlock
        var number: Int
        var content: String
    }

    static func lines(_ markdown: String) -> [Line] {
        markdown.components(separatedBy: "\n").map { raw in
            if raw.hasPrefix("## ") { return Line(block: .heading2, number: 0, content: String(raw.dropFirst(3))) }
            if raw.hasPrefix("# ") { return Line(block: .heading1, number: 0, content: String(raw.dropFirst(2))) }
            if raw.hasPrefix("> ") { return Line(block: .quote, number: 0, content: String(raw.dropFirst(2))) }
            if raw == ">" { return Line(block: .quote, number: 0, content: "") }
            if raw.hasPrefix("- ") || raw.hasPrefix("* ") || raw.hasPrefix("+ ") { return Line(block: .bullet, number: 0, content: String(raw.dropFirst(2))) }
            if let match = raw.firstMatch(of: #/^(\d{1,3})\. /#) {
                return Line(block: .numbered, number: Int(match.1) ?? 1, content: String(raw[match.range.upperBound...]))
            }
            return Line(block: .body, number: 0, content: raw)
        }
    }

    static func inline(_ content: String) -> AttributedString {
        (try? AttributedString(markdown: content, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(content)
    }

    static func attributed(from markdown: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        guard !markdown.isEmpty else { return result }
        let all = lines(markdown)
        var number = 0
        for (index, line) in all.enumerated() {
            number = line.block == .numbered ? number + 1 : 0
            let start = result.length
            result.append(NSAttributedString(string: line.block.marker(number: number)))
            let parsed = inline(line.content)
            for run in parsed.runs {
                var attributes: [NSAttributedString.Key: Any] = [:]
                if let intent = run.inlinePresentationIntent {
                    if intent.contains(.stronglyEmphasized) { attributes[.richBold] = true }
                    if intent.contains(.emphasized) { attributes[.richItalic] = true }
                }
                if let link = run.link { attributes[.link] = link }
                result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes))
            }
            if index < all.count - 1 { result.append(NSAttributedString(string: "\n")) }
            if result.length > start {
                result.addAttribute(.richBlock, value: line.block.rawValue, range: NSRange(location: start, length: result.length - start))
            }
        }
        return result
    }

    /// Plain words for one-line previews, such as the composer's Description row.
    static func plainText(_ markdown: String) -> String {
        lines(markdown).map { String(inline($0.content).characters) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined(separator: " ")
    }

    /// Line-preserving plain text with list markers, for places that can't show formatting, like Calendar notes.
    static func readableText(_ markdown: String) -> String {
        var number = 0
        return lines(markdown).map { line in
            number = line.block == .numbered ? number + 1 : 0
            let text = String(inline(line.content).characters)
            switch line.block {
            case .bullet: return "• " + text
            case .numbered: return "\(number). " + text
            default: return text
            }
        }.joined(separator: "\n")
    }

    static func markdown(from text: NSAttributedString) -> String {
        let string = text.string as NSString
        var output: [String] = []
        var number = 0
        RichTextStyle.paragraphs(in: string).forEach { range in
            let block = RichTextStyle.block(in: text, paragraph: range)
            let marker = RichTextStyle.markerLength(of: string.substring(with: range), block: block)
            var contentRange = NSRange(location: range.location + marker, length: range.length - marker)
            if contentRange.length > 0, string.substring(with: NSRange(location: NSMaxRange(contentRange) - 1, length: 1)) == "\n" {
                contentRange.length -= 1
            }
            number = block == .numbered ? number + 1 : 0
            let inline = inlineMarkdown(text, range: contentRange, headingBold: block == .heading1 || block == .heading2, lineStart: block == .body)
            switch block {
            case .heading1: output.append("# " + inline)
            case .heading2: output.append("## " + inline)
            case .bullet: output.append("- " + inline)
            case .numbered: output.append("\(number). " + inline)
            case .quote: output.append("> " + inline)
            case .body: output.append(inline)
            }
        }
        if string.hasSuffix("\n") { output.append("") }
        return output.joined(separator: "\n")
    }

    private static func inlineMarkdown(_ text: NSAttributedString, range: NSRange, headingBold: Bool, lineStart: Bool) -> String {
        guard range.length > 0 else { return "" }
        var result = ""
        text.enumerateAttribute(.link, in: range) { link, linkRange, _ in
            var segment = ""
            text.enumerateAttributes(in: linkRange) { attributes, runRange, _ in
                let raw = (text.string as NSString).substring(with: runRange)
                let bold = !headingBold && attributes[.richBold] as? Bool == true
                let italic = attributes[.richItalic] as? Bool == true
                segment += emphasize(escape(raw), bold: bold, italic: italic)
            }
            if let url = (link as? URL)?.absoluteString ?? (link as? String) {
                result += "[\(segment)](\(url))"
            } else {
                result += segment
            }
        }
        if lineStart, result.first.map({ "#>-+".contains($0) }) == true || result.firstMatch(of: #/^\d+\. /#) != nil {
            result = "\\" + result
        }
        return result
    }

    private static func escape(_ text: String) -> String {
        var escaped = ""
        for character in text {
            if "\\*_[]`".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return escaped
    }

    /// Markdown emphasis can't open or close on whitespace, so surrounding spaces stay outside the markers.
    private static func emphasize(_ text: String, bold: Bool, italic: Bool) -> String {
        guard bold || italic else { return text }
        let core = text.trimmingCharacters(in: .whitespaces)
        guard !core.isEmpty else { return text }
        let leading = String(text.prefix { $0 == " " })
        let trailing = String(text.reversed().prefix { $0 == " " })
        let marker = bold && italic ? "***" : bold ? "**" : "*"
        return leading + marker + core + marker + trailing
    }
}

// MARK: - Styling

enum RichTextStyle {
    /// Open Sans ships without an italic cut and TextKit 2 ignores `.obliqueness`, so italics are a sheared font.
    static func font(for block: RichBlock, bold: Bool, italic: Bool = false) -> UIFont {
        let (size, style): (CGFloat, UIFont.TextStyle) = switch block {
        case .heading1: (26, .title1)
        case .heading2: (21, .title3)
        default: (17, .body)
        }
        let heading = block == .heading1 || block == .heading2
        let name = BrandFont.name(for: heading || bold ? .bold : .regular)
        let base = UIFont(name: name, size: BrandFont.size(size)) ?? .systemFont(ofSize: size, weight: heading || bold ? .bold : .regular)
        let scaled = UIFontMetrics(forTextStyle: style).scaledFont(for: base)
        guard italic else { return scaled }
        let shear = CGAffineTransform(a: 1, b: 0, c: 0.2, d: 1, tx: 0, ty: 0)
        return UIFont(descriptor: scaled.fontDescriptor.withMatrix(shear), size: scaled.pointSize)
    }

    static func paragraphStyle(for block: RichBlock, markerWidth: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        switch block {
        case .heading1: style.paragraphSpacingBefore = 10; style.paragraphSpacing = 4
        case .heading2: style.paragraphSpacingBefore = 8; style.paragraphSpacing = 2
        case .bullet, .numbered: style.headIndent = markerWidth; style.paragraphSpacing = 2
        case .quote: style.firstLineHeadIndent = 14; style.headIndent = 14
        case .body: style.paragraphSpacing = 6
        }
        return style
    }

    static func attributes(block: RichBlock, bold: Bool, italic: Bool) -> [NSAttributedString.Key: Any] {
        [
            .richBlock: block.rawValue,
            .richBold: bold,
            .richItalic: italic,
            .font: font(for: block, bold: bold, italic: italic || block == .quote),
            .foregroundColor: block == .quote ? UIColor.white.withAlphaComponent(0.72) : UIColor.white,
            .paragraphStyle: paragraphStyle(for: block, markerWidth: 0),
        ]
    }

    /// Paragraph ranges including their newline, plus the empty paragraph after a trailing newline.
    static func paragraphs(in string: NSString) -> [NSRange] {
        var ranges: [NSRange] = []
        var location = 0
        repeat {
            let range = string.paragraphRange(for: NSRange(location: location, length: 0))
            ranges.append(range)
            location = NSMaxRange(range)
        } while location < string.length
        if string.length > 0, string.hasSuffix("\n") { ranges.append(NSRange(location: string.length, length: 0)) }
        return ranges
    }

    static func block(in text: NSAttributedString, paragraph: NSRange) -> RichBlock {
        guard paragraph.length > 0 else { return .body }
        let raw = text.attribute(.richBlock, at: paragraph.location, effectiveRange: nil) as? String
        return raw.flatMap(RichBlock.init(rawValue:)) ?? .body
    }

    static func markerLength(of paragraph: String, block: RichBlock) -> Int {
        switch block {
        case .bullet: paragraph.hasPrefix("• ") ? 2 : 0
        case .numbered: paragraph.firstMatch(of: #/^\d{1,3}\. /#).map { paragraph.distance(from: paragraph.startIndex, to: $0.range.upperBound) } ?? 0
        default: 0
        }
    }

    /// Redraws every run from its semantic attributes. Descriptions are short, so a full pass per edit is cheap.
    static func restyle(_ storage: NSTextStorage) {
        let string = storage.string as NSString
        storage.beginEditing()
        for paragraph in paragraphs(in: string) where paragraph.length > 0 {
            var block = block(in: storage, paragraph: paragraph)
            let text = string.substring(with: paragraph)
            let marker = markerLength(of: text, block: block)
            if block.isList, marker == 0 { block = .body }
            let markerWidth = marker > 0 ? (string.substring(with: NSRange(location: paragraph.location, length: marker)) as NSString)
                .size(withAttributes: [.font: font(for: block, bold: false)]).width : 0
            storage.addAttribute(.richBlock, value: block.rawValue, range: paragraph)
            storage.enumerateAttributes(in: paragraph) { attributes, range, _ in
                let isMarker = range.location < paragraph.location + marker
                let bold = !isMarker && attributes[.richBold] as? Bool == true
                let italic = !isMarker && attributes[.richItalic] as? Bool == true
                storage.addAttributes([
                    .font: font(for: block, bold: bold, italic: !isMarker && (italic || block == .quote)),
                    .foregroundColor: block == .quote ? UIColor.white.withAlphaComponent(0.72) : UIColor.white,
                    .paragraphStyle: paragraphStyle(for: block, markerWidth: markerWidth),
                ], range: range)
            }
        }
        storage.endEditing()
    }
}

// MARK: - Controller

/// Owns the text view and applies toolbar commands, so the SwiftUI toolbar never touches UIKit directly.
@MainActor @Observable
final class RichTextController {
    fileprivate weak var textView: UITextView?
    var isEditing = false
    private(set) var activeBlock: RichBlock = .body
    private(set) var isBold = false
    private(set) var isItalic = false
    private(set) var hasLink = false
    var linkPrompt: LinkPrompt?
    fileprivate var onChange: (() -> Void)?

    struct LinkPrompt: Identifiable {
        let id = UUID()
        var text: String
        var url: String
        let range: NSRange
        let editingExisting: Bool
    }

    func toggle(_ block: RichBlock) {
        guard let view = textView else { return }
        let storage = view.textStorage
        let string = storage.string as NSString
        let selection = view.selectedRange
        let covered = string.paragraphRange(for: selection)
        var targets: [NSRange] = []
        var location = covered.location
        repeat {
            let paragraph = string.paragraphRange(for: NSRange(location: location, length: 0))
            targets.append(paragraph)
            location = NSMaxRange(paragraph)
        } while location < NSMaxRange(covered)
        let allSet = targets.allSatisfy { $0.length > 0 ? RichTextStyle.block(in: storage, paragraph: $0) == block : activeBlock == block }
        let newBlock: RichBlock = allSet ? .body : block
        var start = selection.location
        var end = NSMaxRange(selection)

        storage.beginEditing()
        for range in targets.reversed() {
            let text = string.substring(with: range)
            let oldMarker = RichTextStyle.markerLength(of: text, block: RichTextStyle.block(in: storage, paragraph: range))
            let marker = newBlock.marker()
            let attributes = RichTextStyle.attributes(block: newBlock, bold: false, italic: false)
            storage.replaceCharacters(in: NSRange(location: range.location, length: oldMarker), with: NSAttributedString(string: marker, attributes: attributes))
            let newLength = range.length - oldMarker + marker.utf16.count
            if newLength > 0 { storage.addAttribute(.richBlock, value: newBlock.rawValue, range: NSRange(location: range.location, length: newLength)) }
            let delta = marker.utf16.count - oldMarker
            let contentStart = range.location + marker.utf16.count
            if end >= range.location { end = max(end + delta, contentStart) }
            if start >= range.location { start = max(start + delta, contentStart) }
        }
        storage.endEditing()
        view.selectedRange = NSRange(location: min(start, storage.length), length: max(0, min(end, storage.length) - min(start, storage.length)))
        renumber()
        RichTextStyle.restyle(storage)
        view.typingAttributes = RichTextStyle.attributes(block: newBlock, bold: false, italic: false)
        changed()
    }

    func toggleBold() { toggleInline(.richBold) }
    func toggleItalic() { toggleInline(.richItalic) }

    private func toggleInline(_ key: NSAttributedString.Key) {
        guard let view = textView else { return }
        let selection = view.selectedRange
        if selection.length == 0 {
            if key == .richBold { typingBold.toggle() } else { typingItalic.toggle() }
            applyTypingStyle(to: view)
            refreshState()
            return
        }
        let storage = view.textStorage
        var allOn = true
        storage.enumerateAttribute(key, in: selection) { value, _, stop in
            if value as? Bool != true { allOn = false; stop.pointee = true }
        }
        storage.addAttribute(key, value: !allOn, range: selection)
        RichTextStyle.restyle(storage)
        view.selectedRange = selection
        changed()
    }

    func beginLink() {
        guard let view = textView else { return }
        var range = view.selectedRange
        var existing: URL?
        if range.location < view.textStorage.length {
            var effective = NSRange()
            let probe = range.length > 0 ? range.location : max(0, range.location - 1)
            if let value = view.textStorage.attribute(.link, at: probe, effectiveRange: &effective) {
                existing = value as? URL ?? (value as? String).flatMap(URL.init(string:))
                if range.length == 0 { range = effective }
            }
        }
        let text = (view.textStorage.string as NSString).substring(with: range)
        linkPrompt = LinkPrompt(text: text, url: existing?.absoluteString ?? "", range: range, editingExisting: existing != nil)
    }

    func applyLink(_ prompt: LinkPrompt, remove: Bool = false) {
        guard let view = textView else { return }
        let storage = view.textStorage
        var range = NSIntersectionRange(prompt.range, NSRange(location: 0, length: storage.length))
        if prompt.range.location == storage.length { range = NSRange(location: storage.length, length: 0) }
        if remove {
            storage.removeAttribute(.link, range: range)
        } else {
            let trimmed = prompt.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let url = URL(string: trimmed.contains("://") || trimmed.hasPrefix("mailto:") ? trimmed : "https://" + trimmed)
            guard let url else { return }
            let label = prompt.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if range.length == 0 || label != (storage.string as NSString).substring(with: range) {
                var attributes = view.typingAttributes
                attributes[.link] = url
                let inserted = NSAttributedString(string: label.isEmpty ? trimmed : label, attributes: attributes)
                storage.replaceCharacters(in: range, with: inserted)
                range = NSRange(location: range.location, length: inserted.length)
            } else {
                storage.addAttribute(.link, value: url, range: range)
            }
        }
        RichTextStyle.restyle(storage)
        view.selectedRange = NSRange(location: NSMaxRange(range), length: 0)
        var typing = view.typingAttributes
        typing.removeValue(forKey: .link)
        view.typingAttributes = typing
        changed()
    }

    func dismissKeyboard() { textView?.resignFirstResponder() }

    @available(iOS 18.2, *)
    func showWritingTools() {
        guard let view = textView else { return }
        if !view.isFirstResponder { view.becomeFirstResponder() }
        if view.selectedRange.length == 0 { view.selectedRange = NSRange(location: 0, length: view.textStorage.length) }
        view.showWritingTools(view)
    }

    /// Return continues a list, leaves a heading, and ends a list or quote on an empty item.
    fileprivate func handleReturn(in view: UITextView, range: NSRange) -> Bool {
        let storage = view.textStorage
        let string = storage.string as NSString
        let paragraph = string.paragraphRange(for: NSRange(location: range.location, length: 0))
        let block = paragraph.length > 0 ? RichTextStyle.block(in: storage, paragraph: paragraph) : activeBlock
        guard block != .body else { return true }
        let text = string.substring(with: paragraph)
        let marker = RichTextStyle.markerLength(of: text, block: block)
        let content = text.dropFirst(marker).trimmingCharacters(in: .newlines)

        if (block.isList || block == .quote) && content.isEmpty {
            storage.replaceCharacters(in: NSRange(location: paragraph.location, length: marker), with: "")
            let newLength = paragraph.length - marker
            if newLength > 0 { storage.addAttribute(.richBlock, value: RichBlock.body.rawValue, range: NSRange(location: paragraph.location, length: newLength)) }
            RichTextStyle.restyle(storage)
            view.selectedRange = NSRange(location: paragraph.location, length: 0)
            view.typingAttributes = RichTextStyle.attributes(block: .body, bold: false, italic: false)
            changed()
            return false
        }

        let nextBlock: RichBlock = block.isList || block == .quote ? block : .body
        let number = block == .numbered ? (Int(text.prefix(marker).trimmingCharacters(in: CharacterSet(charactersIn: ". "))) ?? 0) + 1 : 1
        let current = RichTextStyle.attributes(block: block, bold: false, italic: false)
        let next = RichTextStyle.attributes(block: nextBlock, bold: false, italic: false)
        let insertion = NSMutableAttributedString(string: "\n", attributes: current)
        insertion.append(NSAttributedString(string: nextBlock.marker(number: number), attributes: next))
        storage.replaceCharacters(in: range, with: insertion)
        let cursor = range.location + insertion.length
        if nextBlock.isList || nextBlock == .quote {
            let after = (storage.string as NSString).paragraphRange(for: NSRange(location: cursor, length: 0))
            if after.length > 0 { storage.addAttribute(.richBlock, value: nextBlock.rawValue, range: after) }
        }
        renumber()
        RichTextStyle.restyle(storage)
        view.selectedRange = NSRange(location: min(cursor, storage.length), length: 0)
        view.typingAttributes = next
        changed()
        return false
    }

    /// Backspace at the start of a list item removes its marker instead of joining it to the line above.
    fileprivate func handleBackspace(in view: UITextView, range: NSRange) -> Bool {
        let storage = view.textStorage
        let string = storage.string as NSString
        let paragraph = string.paragraphRange(for: NSRange(location: range.location, length: 0))
        guard paragraph.length > 0 else { return true }
        let block = RichTextStyle.block(in: storage, paragraph: paragraph)
        let marker = RichTextStyle.markerLength(of: string.substring(with: paragraph), block: block)
        let atContentStart = view.selectedRange.length == 0 && view.selectedRange.location == paragraph.location + marker
        guard atContentStart, block != .body else { return true }
        storage.replaceCharacters(in: NSRange(location: paragraph.location, length: marker), with: "")
        let newLength = paragraph.length - marker
        if newLength > 0 { storage.addAttribute(.richBlock, value: RichBlock.body.rawValue, range: NSRange(location: paragraph.location, length: newLength)) }
        renumber()
        RichTextStyle.restyle(storage)
        view.selectedRange = NSRange(location: paragraph.location, length: 0)
        view.typingAttributes = RichTextStyle.attributes(block: .body, bold: false, italic: false)
        changed()
        return false
    }

    /// Keeps each run of numbered items counting 1, 2, 3 after inserts, deletes and toggles.
    private func renumber() {
        guard let view = textView else { return }
        let storage = view.textStorage
        var number = 0
        var start = view.selectedRange.location
        var end = NSMaxRange(view.selectedRange)
        var location = 0
        while location < storage.length {
            let string = storage.string as NSString
            let paragraph = string.paragraphRange(for: NSRange(location: location, length: 0))
            let block = RichTextStyle.block(in: storage, paragraph: paragraph)
            let text = string.substring(with: paragraph)
            let marker = RichTextStyle.markerLength(of: text, block: .numbered)
            guard block == .numbered, marker > 0 else { number = 0; location = NSMaxRange(paragraph); continue }
            number += 1
            let wanted = "\(number). "
            var length = paragraph.length
            if String(text.prefix(marker)) != wanted {
                let attributes = storage.attributes(at: paragraph.location, effectiveRange: nil)
                storage.replaceCharacters(in: NSRange(location: paragraph.location, length: marker), with: NSAttributedString(string: wanted, attributes: attributes))
                let delta = wanted.utf16.count - marker
                length += delta
                if start > paragraph.location { start += delta }
                if end > paragraph.location { end += delta }
            }
            location = paragraph.location + length
        }
        start = min(max(start, 0), storage.length)
        view.selectedRange = NSRange(location: start, length: max(0, min(end, storage.length) - start))
    }

    fileprivate func changed() {
        onChange?()
        refreshState()
    }

    /// UITextView rebuilds typing attributes after every keystroke and drops custom keys, so the bold and italic
    /// the next characters should get live here and are applied to each insertion in `finishInsertion`.
    private var typingBold = false
    private var typingItalic = false
    fileprivate var pendingInsertion: NSRange?

    fileprivate func applyTypingStyle(to view: UITextView) {
        let block = activeBlock
        var typing = view.typingAttributes
        RichTextStyle.attributes(block: block, bold: typingBold, italic: typingItalic).forEach { typing[$0.key] = $0.value }
        typing.removeValue(forKey: .link)
        view.typingAttributes = typing
    }

    fileprivate func finishInsertion(in view: UITextView) {
        guard let inserted = pendingInsertion else { return }
        pendingInsertion = nil
        let range = NSIntersectionRange(inserted, NSRange(location: 0, length: view.textStorage.length))
        guard range.length > 0 else { return }
        view.textStorage.addAttributes([.richBold: typingBold, .richItalic: typingItalic], range: range)
    }

    /// Moving the cursor picks up the style of the character before it, as in Notes and Pages.
    fileprivate func syncTypingStyle(from view: UITextView) {
        guard pendingInsertion == nil else { return }
        let selection = view.selectedRange
        let storage = view.textStorage
        guard selection.length == 0 else { return }
        let string = storage.string as NSString
        let paragraph = string.paragraphRange(for: NSRange(location: min(selection.location, string.length), length: 0))
        if selection.location > paragraph.location, selection.location <= storage.length {
            let attributes = storage.attributes(at: selection.location - 1, effectiveRange: nil)
            typingBold = attributes[.richBold] as? Bool == true
            typingItalic = attributes[.richItalic] as? Bool == true
        } else if selection.location == paragraph.location, paragraph.length > 1 || (paragraph.length == 1 && string.substring(with: paragraph) != "\n") {
            let attributes = storage.attributes(at: selection.location, effectiveRange: nil)
            typingBold = attributes[.richBold] as? Bool == true
            typingItalic = attributes[.richItalic] as? Bool == true
        }
    }

    fileprivate func refreshState() {
        guard let view = textView else { return }
        let storage = view.textStorage
        let selection = view.selectedRange
        let string = storage.string as NSString
        let paragraph = string.paragraphRange(for: NSRange(location: min(selection.location, string.length), length: 0))
        let atEmptyEnd = selection.location == string.length && (string.length == 0 || string.hasSuffix("\n"))
        activeBlock = atEmptyEnd || paragraph.length == 0
            ? (view.typingAttributes[.richBlock] as? String).flatMap(RichBlock.init(rawValue:)) ?? .body
            : RichTextStyle.block(in: storage, paragraph: paragraph)
        if selection.length == 0 {
            isBold = typingBold
            isItalic = typingItalic
            hasLink = selection.location > 0 && storage.attribute(.link, at: selection.location - 1, effectiveRange: nil) != nil
        } else {
            var bold = true, italic = true, link = false
            storage.enumerateAttributes(in: selection) { attributes, _, _ in
                if attributes[.richBold] as? Bool != true { bold = false }
                if attributes[.richItalic] as? Bool != true { italic = false }
                if attributes[.link] != nil { link = true }
            }
            isBold = bold; isItalic = italic; hasLink = link
        }
    }
}

// MARK: - Text view

private final class RichUITextView: UITextView {
    /// Pasted text keeps only its words; formatting comes from this editor's own styles.
    override func paste(_ sender: Any?) {
        guard let string = UIPasteboard.general.string else { return super.paste(sender) }
        let inserted = NSAttributedString(string: string, attributes: typingAttributes)
        let range = selectedRange
        textStorage.replaceCharacters(in: range, with: inserted)
        selectedRange = NSRange(location: range.location + inserted.length, length: 0)
        delegate?.textViewDidChange?(self)
    }
}

struct RichTextView: UIViewRepresentable {
    @Binding var markdown: String
    let controller: RichTextController
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator(markdown: $markdown, controller: controller) }

    func makeUIView(context: Context) -> UITextView {
        let view = RichUITextView()
        view.backgroundColor = .clear
        view.textColor = .white
        view.tintColor = .white
        view.keyboardAppearance = .dark
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 120, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.linkTextAttributes = [.underlineStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: UIColor.white]
        view.accessibilityLabel = accessibilityLabel
        view.allowsEditingTextAttributes = false
        if #available(iOS 18, *) { view.writingToolsBehavior = .complete }
        view.delegate = context.coordinator
        view.attributedText = RichMarkdown.attributed(from: markdown)
        RichTextStyle.restyle(view.textStorage)
        view.typingAttributes = RichTextStyle.attributes(block: .body, bold: false, italic: false)
        context.coordinator.lastMarkdown = markdown
        controller.textView = view
        controller.onChange = { [weak coordinator = context.coordinator, weak view] in
            guard let coordinator, let view else { return }
            coordinator.publish(view)
        }
        DispatchQueue.main.async {
            view.becomeFirstResponder()
            view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        guard markdown != context.coordinator.lastMarkdown else { return }
        context.coordinator.lastMarkdown = markdown
        view.attributedText = RichMarkdown.attributed(from: markdown)
        RichTextStyle.restyle(view.textStorage)
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        let markdown: Binding<String>
        let controller: RichTextController
        var lastMarkdown = ""
        init(markdown: Binding<String>, controller: RichTextController) {
            self.markdown = markdown
            self.controller = controller
        }

        func publish(_ view: UITextView) {
            let value = RichMarkdown.markdown(from: view.textStorage)
            lastMarkdown = value
            if markdown.wrappedValue != value { markdown.wrappedValue = value }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n" { return controller.handleReturn(in: textView, range: range) }
            if text.isEmpty, range.length == 1 { return controller.handleBackspace(in: textView, range: range) }
            if !text.isEmpty { controller.pendingInsertion = NSRange(location: range.location, length: text.utf16.count) }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            let selection = textView.selectedRange
            controller.finishInsertion(in: textView)
            RichTextStyle.restyle(textView.textStorage)
            textView.selectedRange = selection
            controller.refreshState()
            controller.applyTypingStyle(to: textView)
            publish(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            controller.syncTypingStyle(from: textView)
            controller.refreshState()
            controller.applyTypingStyle(to: textView)
        }
        func textViewDidBeginEditing(_ textView: UITextView) { controller.isEditing = true; controller.refreshState() }
        func textViewDidEndEditing(_ textView: UITextView) { controller.isEditing = false }
    }
}

// MARK: - Screen

/// Full-screen description editor: formatted text, a floating format bar above the keyboard, and Writing Tools.
struct RichDescriptionEditor: View {
    let title: String
    @Binding var text: String
    @State private var controller = RichTextController()
    @State private var linkText = ""
    @State private var linkURL = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        RichTextView(markdown: $text, controller: controller, accessibilityLabel: title)
            .padding(.horizontal, 20)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Start typing…")
                        .font(.brand(.body))
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.horizontal, 20).padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if controller.isEditing {
                    formatBar.padding(.horizontal, 12).padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: controller.isEditing)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if #available(iOS 18.2, *) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { controller.showWritingTools() } label: { Image(systemName: "apple.writing.tools") }
                            .accessibilityLabel("Writing Tools")
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .alert(controller.linkPrompt?.editingExisting == true ? "Edit Link" : "Add Link",
                   isPresented: Binding(get: { controller.linkPrompt != nil }, set: { if !$0 { controller.linkPrompt = nil } })) {
                TextField("Text", text: $linkText)
                TextField("https://", text: $linkURL)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Cancel", role: .cancel) { controller.linkPrompt = nil }
                if controller.linkPrompt?.editingExisting == true {
                    Button("Remove Link", role: .destructive) {
                        if let prompt = controller.linkPrompt { controller.applyLink(prompt, remove: true) }
                        controller.linkPrompt = nil
                    }
                }
                Button("Save") {
                    if var prompt = controller.linkPrompt {
                        prompt.text = linkText; prompt.url = linkURL
                        controller.applyLink(prompt)
                    }
                    controller.linkPrompt = nil
                }
            }
            .onChange(of: controller.linkPrompt?.id) {
                linkText = controller.linkPrompt?.text ?? ""
                linkURL = controller.linkPrompt?.url ?? ""
            }
            .sensoryFeedback(.selection, trigger: controller.activeBlock)
    }

    private var formatBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                heading("H", level: "1", block: .heading1, label: "Heading")
                heading("H", level: "2", block: .heading2, label: "Subheading")
                symbol("bold", active: controller.isBold, label: "Bold") { controller.toggleBold() }
                symbol("italic", active: controller.isItalic, label: "Italic") { controller.toggleItalic() }
                symbol("link", active: controller.hasLink, label: "Link") { controller.beginLink() }
                symbol("list.bullet", active: controller.activeBlock == .bullet, label: "Bulleted list") { controller.toggle(.bullet) }
                symbol("list.number", active: controller.activeBlock == .numbered, label: "Numbered list") { controller.toggle(.numbered) }
                symbol("text.quote", active: controller.activeBlock == .quote, label: "Quote") { controller.toggle(.quote) }
            }
            .padding(.horizontal, 4)
            .frame(height: 48)
            .glassSurface(in: Capsule())

            Button { controller.dismissKeyboard() } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassSurface(in: Circle())
            .accessibilityLabel("Hide keyboard")
        }
        .foregroundStyle(.white)
    }

    private func heading(_ letter: String, level: String, block: RichBlock, label: String) -> some View {
        button(active: controller.activeBlock == block, label: label) { controller.toggle(block) } content: {
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                Text(letter).font(.brand(size: 18, weight: .semibold))
                Text(level).font(.brand(size: 11, weight: .bold))
            }
        }
    }

    private func symbol(_ name: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        button(active: active, label: label, action: action) {
            Image(systemName: name).font(.system(size: 16, weight: .medium))
        }
    }

    private func button(active: Bool, label: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            content()
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    Circle()
                        .fill(active ? .white.opacity(0.22) : .clear)
                        .frame(width: 38, height: 38)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private extension View {
    @ViewBuilder func glassSurface(in shape: some Shape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.15)))
        }
    }
}

// MARK: - Display

/// Renders an authored Markdown description on the event detail sheet.
struct AuthoredDescription: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let lines = RichMarkdown.lines(text)
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let content = Text(RichMarkdown.inline(line.content))
                switch line.block {
                case .heading1: content.font(.openSans(.title3, weight: .bold)).padding(.top, index == 0 ? 0 : 6).accessibilityAddTraits(.isHeader)
                case .heading2: content.font(.openSans(.headline)).padding(.top, index == 0 ? 0 : 4).accessibilityAddTraits(.isHeader)
                case .bullet: listRow("•", content)
                case .numbered: listRow("\(line.number).", content)
                case .quote:
                    content.font(.openSans(.body)).opacity(0.75)
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Capsule().fill(.white.opacity(0.35)).frame(width: 3) }
                case .body:
                    if line.content.trimmingCharacters(in: .whitespaces).isEmpty { Color.clear.frame(height: 4) }
                    else { content.font(.openSans(.body)) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    private func listRow(_ marker: String, _ content: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(marker).font(.openSans(.body, weight: .semibold)).frame(minWidth: 14, alignment: .leading)
            content.font(.openSans(.body))
        }
    }
}
