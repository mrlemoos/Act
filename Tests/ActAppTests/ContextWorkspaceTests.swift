import ActCore
import AppKit
import SwiftUI
import Testing
@testable import Act

@Suite(.serialized) @MainActor
struct ContextWorkspaceTests {
    @Test func typingIntoContextInADocumentWindowUpdatesTheDraft() throws {
        _ = NSApplication.shared
        let document = FountainDocument()
        let source = "INT. ROOM - DAY\n\nA quiet room.\n"
        try document.read(from: Data(source.utf8), ofType: "dev.act.fountain")
        let host = NSHostingView(rootView: ContextWorkspace(document: document))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let controller = ActWindowController(window: window)
        document.addWindowController(controller)
        window.delegate = controller
        window.contentView = host
        defer {
            window.contentView = nil
            window.delegate = nil
            document.removeWindowController(controller)
            window.close()
        }
        host.layoutSubtreeIfNeeded(); TestEditorHost.pump()
        let editor = try #require(TestEditorHost.findText(in: host))
        #expect(editor.isEditable)
        #expect(editor.undoManager === document.undoManager)
        #expect(document.undoManager?.groupingLevel == 0)
        window.makeFirstResponder(editor)

        editor.insertText("Western animation with strong lines.", replacementRange: NSRange(location: 0, length: 0))
        TestEditorHost.pump()

        #expect(editor.string == "Western animation with strong lines.")
        #expect(document.contextDraft == "Western animation with strong lines.")
        #expect(document.source == source)
        #expect(document.undoManager?.groupingLevel == 0)

        document.undoManager?.undo()
        TestEditorHost.pump()
        #expect(editor.string == "")
        #expect(document.contextDraft == "")
        #expect(document.source == source)
        document.undoManager?.redo()
        TestEditorHost.pump()
        #expect(editor.string == "Western animation with strong lines.")
        #expect(document.contextDraft == "Western animation with strong lines.")
        #expect(document.source == source)
    }

    @Test func contextChangesUseNativeUndoAndRoundTripThroughDocumentData() throws {
        let document = FountainDocument()
        let original = "Title: Frontier\r\n\r\nINT. SALOON - DAY\r\n\r\nMARA waits.\r\n"
        try document.read(from: Data(original.utf8), ofType: "dev.act.fountain")
        document.undoManager?.removeAllActions()
        try document.setSharedContext("## Visual direction\nWestern animation with strong lines.")
        let updated = document.source
        #expect(updated.hasSuffix(original))
        #expect(try FountainContext(source: updated).markdown.contains("Western animation"))
        #expect(document.undoManager?.canUndo == true)
        document.undoManager?.undo()
        #expect(document.source == original)
        document.undoManager?.redo()
        #expect(document.source == updated)
        let reopened = FountainDocument()
        try reopened.read(from: document.data(ofType: "dev.act.fountain"), ofType: "dev.act.fountain")
        #expect(reopened.source == updated)
        #expect(try FountainContext(source: reopened.source).markdown.contains("strong lines"))
    }

    @Test func sourceEditsAreAuthoritativeAndConflictingDraftCannotOverwriteThem() throws {
        let document = FountainDocument()
        try document.setSharedContext("Original")
        document.replaceSource(document.source.replacingOccurrences(of: "Original", with: "Source edit"))
        #expect(try FountainContext(source: document.source).markdown == "Source edit")
        #expect(throws: FountainContextError.self) { try document.setSharedContext("Panel draft", expected: "Original") }
        #expect(try FountainContext(source: document.source).markdown == "Source edit")
        let source = document.source
        #expect(throws: FountainContextError.self) { try document.setSharedContext("Bad */ comment") }
        #expect(document.source == source)
    }

    @Test func renderContextPanelWhenRequested() throws {
        guard let path = ProcessInfo.processInfo.environment["ACT_TEST_CONTEXT_PREVIEW_DIRECTORY"] else { return }
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        for (name, width, appearance) in [("context-light", 1100.0, NSAppearance.Name.aqua), ("context-narrow-dark", 820.0, .darkAqua)] {
            let document = FountainDocument()
            try document.setSharedContext("## Visual direction\nWestern animation with strong lines.\n\n## World\nA dusty frontier at the turn of the century.\n\n## Shared constraints\nKeep character silhouettes distinct.")
            let view = NSHostingView(rootView: WorkspaceView(document: document, initialWorkspace: .context))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.contentView = view
            window.orderFront(nil)
            view.layoutSubtreeIfNeeded(); TestEditorHost.pump()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
            window.contentView = nil; window.close()
        }
    }
}
