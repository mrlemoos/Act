import ActCore
import AppKit
import Foundation
import Testing
@testable import Act

@Suite(.serialized) @MainActor
struct SceneNumberingDocumentTests {
    private let source = "Title: Numbering proof\n\nINT. CAFÉ - DAY\n\nUNO holds a red book.\n\nEXT. STREET - NIGHT\n\nNAOMI waits in the rain.\n"

    @Test func numberingAndUndoPreserveMarksShotsAndStaleWarnings() throws {
        let host = try TestEditorHost(source: source)
        defer { host.document.updateChangeCount(.changeCleared); host.document.close(); host.close() }
        let doc = host.document
        let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        doc.shotWorkspace.automationRecoveryDirectory = recovery
        doc.shotWorkspace.prepare(source: source, name: "Proof", identity: "proof-" + UUID().uuidString)
        let originalScenes = doc.screenplay.scenes
        var library = CharacterLibrary()
        _ = try library.mark(source: source, selection: (source as NSString).range(of: "UNO"), screenplay: doc.screenplay)
        _ = try library.mark(source: source, selection: (source as NSString).range(of: "NAOMI"), screenplay: doc.screenplay)
        doc.characterWorkspace.library = library
        let first = originalScenes[0], second = originalScenes[1]
        let shots = [Shot(sceneID: first.id, action: "Keep the first storyboard."), Shot(sceneID: second.id, action: "Keep the second storyboard.")]
        let anchors = [SceneAnchor(id: first.id, heading: first.heading, text: first.text), SceneAnchor(id: second.id, heading: second.heading, text: "An already stale version.")]
        doc.shotWorkspace.list = ShotListDocument(source: source, anchors: anchors, shots: shots)
        try doc.numberScenes()
        TestEditorHost.pump()
        #expect(doc.screenplay.scenes.map(\.id) == originalScenes.map(\.id))
        #expect(doc.screenplay.scenes.map(\.number) == ["1", "2"])
        #expect(doc.shotWorkspace.list.shots == shots)
        #expect(doc.shotWorkspace.list.anchors[0].fingerprint == SceneAnchor.digest(doc.screenplay.scenes[0].text))
        #expect(doc.shotWorkspace.list.anchors[1] == anchors[1])
        #expect(doc.characterWorkspace.library.characters.flatMap(\.marks).allSatisfy { !$0.isDetached && (doc.source as NSString).substring(with: $0.nameRange) == $0.name })
        let numberedSource = doc.source
        let numberedMarks = doc.characterWorkspace.library.characters.flatMap(\.marks)
        host.undo()
        #expect(doc.source == source)
        #expect(!doc.sceneIdentities.numberingEnabled)
        #expect(doc.shotWorkspace.list.anchors == anchors)
        #expect(doc.characterWorkspace.library.characters.flatMap(\.marks) == library.characters.flatMap(\.marks))
        host.redo()
        #expect(doc.source == numberedSource)
        #expect(doc.characterWorkspace.library.characters.flatMap(\.marks) == numberedMarks)
        #expect(doc.shotWorkspace.list.shots == shots)
        doc.characterWorkspace.cancel()
        try? FileManager.default.removeItem(at: recovery)
    }

    @Test func insertedAndMovedScenesKeepExistingNumbersAndIDs() throws {
        let doc = FountainDocument()
        try doc.read(from: Data(source.utf8), ofType: "dev.act.fountain")
        let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        doc.shotWorkspace.automationRecoveryDirectory = recovery
        defer { doc.updateChangeCount(.changeCleared); doc.close(); doc.undoManager?.removeAllActions(); doc.characterWorkspace.cancel(); try? FileManager.default.removeItem(at: recovery) }
        try doc.numberScenes()
        let original = doc.screenplay.scenes
        let inserted = doc.source.replacingOccurrences(of: "EXT. STREET", with: "INT. HALL - DAY\n\nA door closes.\n\nEXT. STREET")
        doc.replaceSource(inserted)
        #expect(doc.screenplay.scenes.map(\.number) == ["1", "1A", "2"])
        #expect(doc.screenplay.scenes[0].id == original[0].id)
        #expect(doc.screenplay.scenes[2].id == original[1].id)
        let titleEnd = (doc.source as NSString).range(of: "INT. CAFÉ").location
        let prefix = (doc.source as NSString).substring(to: titleEnd)
        let reversed = prefix + doc.screenplay.scenes.reversed().map { $0.text.trimmingCharacters(in: .newlines) + "\n\n" }.joined()
        doc.replaceSource(reversed)
        #expect(doc.screenplay.scenes.map(\.number) == ["2", "1A", "1"])
        #expect(doc.screenplay.scenes.first?.id == original[1].id)
        let beforeInvalid = doc.source
        #expect(throws: (any Error).self) { try doc.setSceneNumber(id: original[1].id, number: "1") }
        #expect(doc.source == beforeInvalid)
    }

    @Test func saveReopenAndClosedShotFilePreserveIdentityAndDetectConflicts() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Numbering-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("Proof.fountain")
        try Data(source.utf8).write(to: url)
        let doc = FountainDocument()
        doc.shotWorkspace.automationRecoveryDirectory = root.appendingPathComponent("Recovery")
        try doc.read(from: Data(source.utf8), ofType: "dev.act.fountain")
        doc.fileURL = url
        let original = doc.screenplay.scenes
        let scene = original[0]
        let oldList = ShotListDocument(source: source, anchors: [SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text)], shots: [Shot(sceneID: scene.id, action: "An existing shot.")])
        // A separate closed planning file need not be open when numbering changes the source.
        let closedURL = root.appendingPathComponent("Separate.shots.json")
        try ShotListStore.data(for: oldList).write(to: closedURL)
        try doc.numberScenes()
        try doc.setSceneNumber(id: scene.id, number: "12a")
        try doc.writeSafely(to: url, ofType: "dev.act.fountain", for: .saveOperation)
        let saved = try Data(contentsOf: url)
        let reopened = FountainDocument()
        defer {
            doc.updateChangeCount(.changeCleared); reopened.updateChangeCount(.changeCleared)
            doc.close(); reopened.close()
        }
        reopened.shotWorkspace.automationRecoveryDirectory = root.appendingPathComponent("Recovery2")
        try reopened.read(from: saved, ofType: "dev.act.fountain")
        reopened.fileURL = url
        #expect(reopened.screenplay.scenes.map(\.id) == original.map(\.id))
        #expect(reopened.screenplay.scenes[0].number == "12A")
        try reopened.shotWorkspace.openLinked(closedURL)
        #expect(reopened.shotWorkspace.list.shots == oldList.shots)
        let current = reopened.screenplay.scenes.map { SceneAnchor(id: $0.id, heading: $0.heading, text: $0.text) }
        #expect(reopened.shotWorkspace.list.linkState(for: scene.id, currentScenes: current) == .current)
        try Data("external change".utf8).write(to: SceneIdentityDocument.url(for: url))
        #expect(throws: (any Error).self) { try reopened.numberScenes(renumber: true) }
        #expect(try Data(contentsOf: url) == saved)
        doc.undoManager?.removeAllActions(); reopened.undoManager?.removeAllActions()
        doc.characterWorkspace.cancel(); reopened.characterWorkspace.cancel()
    }

    @Test func formattedEditorExposesEditableMarginNumbersAndCanProduceReviewArtifacts() throws {
        let host = try TestEditorHost(source: source)
        defer { host.document.updateChangeCount(.changeCleared); host.document.close(); host.close() }
        let doc = host.document
        let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        doc.shotWorkspace.automationRecoveryDirectory = recovery
        defer { try? FileManager.default.removeItem(at: recovery) }
        try doc.numberScenes()
        TestEditorHost.pump()
        host.coordinator.applyExternalSource(doc.source)
        host.coordinator.format()
        host.textView.layoutSubtreeIfNeeded()
        host.textView.displayIfNeeded()
        let buttons = host.textView.subviews.compactMap { $0 as? NSButton }.filter { $0.toolTip == "Edit scene number" }
        #expect(buttons.map(\.title).sorted() == ["1", "2"])
        #expect(buttons.allSatisfy { $0.target === host.textView && !$0.frame.isEmpty })
        let marker = (doc.source as NSString).range(of: "#1#")
        let font = host.textView.textStorage?.attribute(.font, at: marker.location, effectiveRange: nil) as? NSFont
        #expect(font?.pointSize == 0.01)
        if let directory = ProcessInfo.processInfo.environment["ACT_NUMBERING_PROOF_DIRECTORY"] {
            let url = URL(fileURLWithPath: directory)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            let view = host.view
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("editor.png"))
            }
            try ScreenplayPDF.export(source: doc.source, to: url.appendingPathComponent("numbered-screenplay.pdf"))
        }
    }

    @Test func missingIdentitySidecarRequiresExplicitPlanningRelink() throws {
        let doc = FountainDocument()
        try doc.read(from: Data(source.utf8), ofType: "dev.act.fountain")
        let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        doc.shotWorkspace.automationRecoveryDirectory = recovery
        defer { doc.updateChangeCount(.changeCleared); doc.close(); doc.undoManager?.removeAllActions(); try? FileManager.default.removeItem(at: recovery) }
        doc.shotWorkspace.prepare(source: source, name: "Missing sidecar", identity: "proof-" + UUID().uuidString)
        let scene = doc.screenplay.scenes[0]
        let orphan = SceneAnchor(id: "lost-persistent-id", heading: scene.heading, text: "An older scene version.")
        doc.shotWorkspace.list = ShotListDocument(source: source, anchors: [orphan], shots: [Shot(sceneID: orphan.id, action: "Keep this shot.")])
        #expect(throws: (any Error).self) { try doc.numberScenes() }
        #expect(doc.source == source)
        #expect(doc.sceneIdentities.unresolved.contains { $0.id == orphan.id })
        try doc.relinkScene(id: orphan.id, to: scene.id)
        #expect(doc.screenplay.scenes[0].id == orphan.id)
        try doc.numberScenes()
        let current = doc.screenplay.scenes.map { SceneAnchor(id: $0.id, heading: $0.heading, text: $0.text) }
        #expect(doc.shotWorkspace.list.linkState(for: orphan.id, currentScenes: current) == .changed)
        #expect(doc.shotWorkspace.list.shots.first?.sceneID == orphan.id)
    }
}
