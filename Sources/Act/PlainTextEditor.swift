import AppKit
import SwiftUI

/// AppKit prepares typing undo before notifying a text view's delegate. Document
/// transactions disable automatic grouping, so native input must supply a group.
@MainActor
class ExplicitUndoTextView: NSTextView {
    private var nativeEditUndoManager: UndoManager?

    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        let manager = undoManager
        let ownsGroup = nativeEditUndoManager == nil && manager?.groupingLevel == 0
        if ownsGroup {
            manager?.beginUndoGrouping()
            nativeEditUndoManager = manager
        }
        let accepted = super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
        if !accepted && ownsGroup { finishNativeEdit() }
        return accepted
    }

    override func didChangeText() {
        super.didChangeText()
        finishNativeEdit()
    }

    func finishNativeEdit() {
        guard let manager = nativeEditUndoManager else { return }
        nativeEditUndoManager = nil
        manager.endUndoGrouping()
    }
}

/// A plain-text input that participates in the document's explicit undo groups.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    var font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let editor = ExplicitUndoTextView(frame: .zero)
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainerInset = NSSize(width: 0, height: 4)
        editor.drawsBackground = false
        editor.font = font
        editor.string = text
        editor.setAccessibilityLabel(accessibilityLabel)
        editor.delegate = context.coordinator
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? ExplicitUndoTextView else { return }
        if editor.string != text {
            let selection = editor.selectedRange()
            editor.string = text
            let start = min(selection.location, (text as NSString).length)
            editor.setSelectedRange(NSRange(location: start, length: min(selection.length, (text as NSString).length - start)))
        }
        editor.font = font
        editor.setAccessibilityLabel(accessibilityLabel)
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        guard let editor = scroll.documentView as? ExplicitUndoTextView else { return }
        editor.finishNativeEdit()
        editor.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainTextEditor
        init(_ parent: PlainTextEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            updateText(editor.string, undoManager: editor.undoManager)
        }

        private func updateText(_ text: String, undoManager: UndoManager?) {
            guard parent.text != text else { return }
            let previous = parent.text
            // AppKit restores its text storage during undo. Restore the bound draft
            // in the same group so a later SwiftUI refresh cannot resurrect it.
            undoManager?.registerUndo(withTarget: self) { target in
                MainActor.assumeIsolated { target.updateText(previous, undoManager: undoManager) }
            }
            parent.text = text
        }
    }
}
