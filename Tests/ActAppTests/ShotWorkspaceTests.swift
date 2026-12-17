import Foundation
import Testing
import ActCore
@testable import Act

@Suite(.serialized)
@MainActor
struct ShotWorkspaceTests {
    @Test("An in-flight generation cannot lose newly added or removed manual shots")
    func generationLocksShotMutations() {
        let anchor = SceneAnchor(id: "kitchen", heading: "INT. KITCHEN - DAWN", text: "Mara waits.")
        let existing = Shot(sceneID: anchor.id, framing: "Close-up", action: "Mara listens.")
        let original = ShotListDocument(source: "Original Fountain", anchors: [anchor], shots: [existing])
        let model = ShotWorkspaceModel()
        model.list = original
        model.isDirty = false
        model.isGenerating = true

        model.addShot(anchor: SceneAnchor(id: "hall", heading: "INT. HALL - DAWN", text: "Footsteps."))
        model.removeShot(existing.id)

        #expect(model.list == original)
        #expect(!model.isDirty)

        model.isGenerating = false
        model.addShot(anchor: anchor)

        #expect(model.list.shots.count == 2)
        #expect(model.list.shots.first == existing)
        #expect(model.isDirty)
    }

    @Test("Adding a manual shot to a changed scene keeps the stale-scene warning")
    func manualAdditionDoesNotAcknowledgeChangedScreenplay() {
        let oldAnchor = SceneAnchor(id: "kitchen", heading: "INT. KITCHEN - DAWN", text: "Mara waits.")
        let changedAnchor = SceneAnchor(id: oldAnchor.id, heading: oldAnchor.heading, text: "Mara hides a letter.")
        let existing = Shot(sceneID: oldAnchor.id, framing: "Wide", action: "Mara waits.")
        let original = ShotListDocument(source: "Previous screenplay revision", anchors: [oldAnchor], shots: [existing])
        let model = ShotWorkspaceModel()
        model.list = original
        model.isDirty = false

        model.addShot(anchor: changedAnchor)

        #expect(model.list.shots.count == 2)
        #expect(model.list.shots.first == existing)
        #expect(model.list.shots.last?.sceneID == oldAnchor.id)
        #expect(model.list.anchors == [oldAnchor])
        #expect(model.list.linkState(for: oldAnchor.id, currentScenes: [changedAnchor]) == .changed)
        #expect(model.list.sourceFingerprint == original.sourceFingerprint)
        #expect(model.isDirty)
    }

    @Test("Deleting a shot preserves other scenes and marks the separate document dirty")
    func deletionOnlyRemovesRequestedShot() {
        let kitchen = SceneAnchor(id: "kitchen", heading: "INT. KITCHEN - DAWN", text: "Mara waits.")
        let hall = SceneAnchor(id: "hall", heading: "INT. HALL - DAWN", text: "Footsteps.")
        let first = Shot(sceneID: kitchen.id, action: "Mara waits.")
        let second = Shot(sceneID: hall.id, action: "Footsteps approach.")
        let original = ShotListDocument(source: "Screenplay remains authoritative", anchors: [kitchen, hall], shots: [first, second])
        let model = ShotWorkspaceModel()
        model.list = original
        model.isDirty = false

        model.removeShot(first.id)

        #expect(model.list.shots == [second])
        #expect(model.list.anchors == original.anchors)
        #expect(model.list.sourceFingerprint == original.sourceFingerprint)
        #expect(model.isDirty)
    }

    @Test("Missing AI setup preserves existing shots before offering replacement")
    func unavailableGenerationPreservesManualWork() throws {
        let source = "INT. KITCHEN - DAWN\n\nMara waits.\n"
        let scene = try #require(FountainParser.parse(source).scenes.first)
        let anchor = SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text)
        let original = ShotListDocument(source: source, anchors: [anchor], shots: [Shot(sceneID: scene.id, action: "Keep this manually planned shot.")])
        let model = ShotWorkspaceModel()
        model.list = original
        model.isDirty = false
        model.executableURL = nil
        model.modelURL = nil

        model.generate(scene: scene, source: source)

        #expect(model.list == original)
        #expect(!model.isDirty)
        #expect(!model.isGenerating)
        #expect(model.error != nil)
    }

    @Test("A runtime failure ends generation without changing another scene's manual shots")
    func asynchronousRuntimeFailurePreservesDocument() async throws {
        let source = "INT. KITCHEN - DAWN\n\nMara waits.\n"
        let scene = try #require(FountainParser.parse(source).scenes.first)
        let otherScene = SceneAnchor(id: "hall", heading: "INT. HALL - DAWN", text: "Footsteps approach.")
        let original = ShotListDocument(source: source, anchors: [otherScene], shots: [Shot(sceneID: otherScene.id, action: "Keep the carefully planned hallway shot.")])
        let model = ShotWorkspaceModel()
        model.list = original
        model.isDirty = false
        model.executableURL = URL(fileURLWithPath: "/nonexistent-act-test-runtime/llama-completion")
        model.modelURL = URL(fileURLWithPath: "/nonexistent-act-test-model/model.gguf")

        model.generate(scene: scene, source: source)
        #expect(model.isGenerating)
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while model.isGenerating, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }

        #expect(!model.isGenerating, "Generation should finish after its missing-runtime error")
        #expect(!model.isDownloading)
        #expect(model.error != nil)
        #expect(model.status.contains("Existing shots preserved"))
        #expect(model.list == original)
        #expect(!model.isDirty)
    }

    @Test("Generate writes a Markdown shot list beside the screenplay")
    func generateWritesMarkdown() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let source = "INT. KITCHEN - DAWN\n\nMara waits.\n"
        let scene = try #require(FountainParser.parse(source).scenes.first)
        let screenplay = folder.appendingPathComponent("Kitchen.fountain")
        try source.write(to: screenplay, atomically: true, encoding: .utf8)
        let runtime = folder.appendingPathComponent("llama-completion")
        let fixture = """
        #!/bin/sh
        printf '%s' '{"shots":[{"title":"Mara at the table","framing":"Mid shot","action":"Mara waits at the table as the *kitchen* comes into view.","camera_movement":"Pull-out","rationale":"The widening frame makes her feel isolated."}]}'
        """
        try fixture.write(to: runtime, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: runtime.path)
        let modelFile = folder.appendingPathComponent("model.gguf")
        try Data("GGUF".utf8).write(to: modelFile)

        let model = ShotWorkspaceModel()
        model.automationRecoveryDirectory = folder.appendingPathComponent("Recovery")
        model.prepare(source: source, name: "Kitchen", identity: screenplay.path)
        model.executableURL = runtime
        model.modelURL = modelFile
        model.generate(scene: scene, source: source, screenplayURL: screenplay)

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while model.isGenerating, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(model.error == nil, "\(model.error ?? "")")
        let markdown = try String(contentsOf: folder.appendingPathComponent("Kitchen.shots.md"), encoding: .utf8)
        #expect(markdown == """
        # INT. KITCHEN - DAWN

        ## Mid shot Pull-out

        ### Mara at the table

        Mara waits at the table as the *kitchen* comes into view. The widening frame makes her feel isolated.

        """)
        #expect(try String(contentsOf: screenplay, encoding: .utf8) == source)
    }

    @Test("Editing Markdown preserves shot links and exports the edited prose")
    func editingMarkdownPreservesLinks() throws {
        let anchor = SceneAnchor(id: "pier", heading: "EXT. PIER - NIGHT", text: "Mara waits.")
        let shot = Shot(sceneID: anchor.id, framing: "Mid shot", action: "Mara waits.", cameraMovement: "Pull-out", rationale: "Hold the tension.", title: "At the pier")
        let original = ShotListDocument(source: "Mara waits.", anchors: [anchor], shots: [shot])
        let source = try ShotMarkdown.editingSource(for: original)
        #expect(try ShotMarkdown.applying(source, to: original, scenes: [anchor]) == original)

        let edited = source.replacingOccurrences(of: "### At the pier", with: "### The folded ticket")
            .replacingOccurrences(of: "Mara waits. Hold the tension.", with: "Mara studies the ***ticket***.\n\nKeep the frame quiet.")
            + "\n## Wide shot\n\n### The empty pier\n\nThe pier stretches into darkness.\n"
        let updated = try ShotMarkdown.applying(edited, to: original, scenes: [anchor])
        let first = try #require(updated.shots.first)
        #expect(first.id == shot.id)
        #expect(first.cameraMovement == "Pull-out")
        #expect(first.title == "The folded ticket")
        #expect(updated.shots.count == 2)
        #expect(updated.shots.last?.id != shot.id)
        let exported = String(decoding: try ShotMarkdown.data(for: updated), as: UTF8.self)
        #expect(exported.contains("### The folded ticket\n\nMara studies the ***ticket***.\n\nKeep the frame quiet."))
        #expect(!exported.contains("<!-- act-"))
    }

    @Test("Markdown emphasis can replace existing styles or return to normal text")
    func markdownEmphasisChangesSelection() throws {
        var source = "The folded ticket"
        var selection = try #require(source.range(of: "folded"))
        selection = MarkdownEmphasis.apply("**", to: &source, selection: selection)
        #expect(source == "The **folded** ticket")
        selection = MarkdownEmphasis.apply("*", to: &source, selection: selection)
        #expect(source == "The *folded* ticket")
        selection = MarkdownEmphasis.apply("***", to: &source, selection: selection)
        #expect(source == "The ***folded*** ticket")
        #expect(source[selection] == "folded")
        _ = MarkdownEmphasis.apply("", to: &source, selection: source.startIndex..<source.endIndex)
        #expect(source == "The folded ticket")
    }

    @Test("Cursor generation replaces only the selected scene body")
    func cursorGenerationIsScoped() throws {
        let first = SceneAnchor(id: "pier", heading: "EXT. PIER - NIGHT", text: "Mara waits.")
        let second = SceneAnchor(id: "cabin", heading: "INT. CABIN - NIGHT", text: "A seat sits empty.")
        let third = SceneAnchor(id: "shore", heading: "EXT. SHORE - NIGHT", text: "The ferry sails.")
        let shot = Shot(sceneID: second.id, framing: "Wide shot", action: "Empty seat.", title: "Inside")
        var list = ShotListDocument(source: "", anchors: [second], shots: [shot])
        let original = try ShotMarkdown.editingSource(for: list, scenes: [first, second, third])
        let source = original.replacingOccurrences(of: "\n\n## Wide shot", with: "\n\nKeep the cabin *quiet*.\n\n## Wide shot")
        list = try ShotMarkdown.applying(source, to: list, scenes: [first, second, third])
        #expect(list.anchors.first { $0.id == second.id }?.markdownNotes == "Keep the cabin *quiet*.")
        let selection = try #require(source.range(of: "Keep the cabin *quiet*."))
        let section = try #require(ShotMarkdown.sceneSection(in: source, selection: selection, scenes: [first, second, third]))
        let heading = try #require(source.range(of: "INT. CABIN - NIGHT"))
        #expect(ShotMarkdown.sceneSection(in: source, selection: heading, scenes: [first, second, third])?.sceneID == second.id)
        #expect(section.sceneID == second.id)
        try list.replaceShots(for: second, with: [Shot(sceneID: second.id, framing: "Close-up", action: "The window reflects the seat.", title: "Reflection")])
        let generated = try ShotMarkdown.replacingSceneBody(in: source, section: section, with: list)
        #expect(generated.hasPrefix(String(source[..<section.body.lowerBound])))
        #expect(generated.hasSuffix(String(source[section.body.upperBound...])))
        #expect(generated.contains("Keep the cabin *quiet*.\n\n## Close-up"))
        #expect(generated.contains("### Reflection"))
        #expect(!generated.contains("Empty seat."))
    }

    @Test("Generation cannot start another operation while downloading or generating")
    func generationDoesNotReenterBusyWorkspace() throws {
        let source = "INT. KITCHEN - DAWN\n\nMara waits.\n"
        let scene = try #require(FountainParser.parse(source).scenes.first)
        for downloading in [false, true] {
            let model = ShotWorkspaceModel()
            model.isDownloading = downloading
            model.isGenerating = !downloading
            model.executableURL = nil
            model.modelURL = nil
            let original = model.list

            model.generate(scene: scene, source: source)

            #expect(model.list == original)
            #expect(!model.isDirty)
            #expect(model.error == nil)
            #expect(model.isDownloading == downloading)
            #expect(model.isGenerating == !downloading)
        }
    }
}
