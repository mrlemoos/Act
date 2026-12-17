import AppKit
import SwiftUI

struct ShotMarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var selection: TextSelection?
    var editable: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.drawsBackground = false
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.textContainerInset = NSSize(width: 8, height: 24)
        editor.setAccessibilityLabel("Shot list Markdown editor")
        editor.string = text
        context.coordinator.style(editor)
        editor.delegate = context.coordinator
        DispatchQueue.main.async { [weak editor] in
            guard let editor, editor.window?.firstResponder !== editor else { return }
            editor.window?.makeFirstResponder(editor)
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let editor = scroll.documentView as? NSTextView else { return }
        editor.isEditable = editable
        coordinator.update(editor)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ShotMarkdownTextEditor
        private var updating = false
        private var editedRange: NSRange?

        private static let bodyFont = NSFont(name: "Georgia", size: 17) ?? .systemFont(ofSize: 17)
        private static let emphasis = try! NSRegularExpression(pattern: #"(?<![\\*])(\*{1,3})([^*\n]+)\1(?!\*)"#)

        init(_ parent: ShotMarkdownTextEditor) { self.parent = parent }

        func update(_ editor: NSTextView) {
            guard !updating else { return }
            updating = true
            defer { updating = false }
            if editor.string != parent.text, !editor.hasMarkedText() {
                editor.string = parent.text
                style(editor)
            }
            if let selection = parent.selection, case .selection(let range) = selection.indices {
                let current = editor.string
                guard range.lowerBound.samePosition(in: current.utf16) != nil,
                      range.upperBound.samePosition(in: current.utf16) != nil,
                      range.upperBound <= current.endIndex else { return }
                let requested = NSRange(range, in: current)
                if requested != editor.selectedRange() {
                    editor.setSelectedRange(requested)
                    editor.scrollRangeToVisible(requested)
                }
            }
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            editedRange = NSRange(location: affectedCharRange.location,
                                  length: (replacementString as NSString?)?.length ?? 0)
            return true
        }

        func textDidChange(_ notification: Notification) {
            guard !updating, let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
            if !editor.hasMarkedText() { style(editor, edited: editedRange) }
            editedRange = nil
            publishSelection(editor)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let editor = notification.object as? NSTextView else { return }
            publishSelection(editor)
        }

        private func publishSelection(_ editor: NSTextView) {
            guard let range = Range(editor.selectedRange(), in: editor.string) else { return }
            let selection = TextSelection(range: range)
            if parent.selection != selection { parent.selection = selection }
        }

        func style(_ editor: NSTextView, edited: NSRange? = nil) {
            guard let storage = editor.textStorage else { return }
            let source = editor.string as NSString
            let length = source.length
            let whole = NSRange(location: 0, length: length)
            let region = edited.flatMap { NSMaxRange($0) <= length ? source.lineRange(for: $0) : nil } ?? whole
            let base = NSMutableParagraphStyle()
            base.lineSpacing = 5
            let defaults: [NSAttributedString.Key: Any] = [
                .font: Self.bodyFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: base
            ]
            editor.typingAttributes = defaults
            guard region.length > 0 else { return }
            storage.beginEditing()
            defer { storage.endEditing() }
            source.enumerateSubstrings(in: region, options: [.byLines, .substringNotRequired]) { _, line, fullLine, _ in
                let value = source.substring(with: line)
                let markers = value.prefix(while: { $0 == "#" }).count
                let isHeading = (1...3).contains(markers) && value.dropFirst(markers).first?.isWhitespace == true
                var attributes = defaults
                if isHeading {
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.lineSpacing = 3
                    paragraph.paragraphSpacingBefore = markers == 1 ? 12 : 4
                    attributes[.paragraphStyle] = paragraph
                    let font: NSFont = switch markers {
                    case 1: .monospacedSystemFont(ofSize: 24, weight: .semibold)
                    case 2: .monospacedSystemFont(ofSize: 13, weight: .semibold)
                    default: .systemFont(ofSize: 21, weight: .semibold)
                    }
                    attributes[.font] = font
                    if markers == 2 { attributes[.foregroundColor] = NSColor.controlAccentColor }
                }
                storage.setAttributes(attributes, range: fullLine)
                if isHeading {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor,
                                         range: NSRange(location: line.location, length: markers))
                }
                Self.emphasis.enumerateMatches(in: storage.string, range: line) { match, _, _ in
                    guard let match, let font = attributes[.font] as? NSFont else { return }
                    let count = match.range(at: 1).length
                    var traits: NSFontTraitMask = []
                    if count >= 2 { traits.insert(.boldFontMask) }
                    if count != 2 { traits.insert(.italicFontMask) }
                    storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: traits), range: match.range(at: 2))
                }
                let comment = (value as NSString).range(of: "<!-- act-")
                if comment.location != NSNotFound, value.hasSuffix("-->") {
                    let range = NSRange(location: line.location + comment.location, length: line.length - comment.location)
                    storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular),
                                           .foregroundColor: NSColor.tertiaryLabelColor], range: range)
                }
            }
        }
    }
}
