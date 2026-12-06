import ActCore
import AppKit

extension FountainDocument {
    func prepareSceneIdentities(at url: URL, reload: Bool = false) {
        let destination = SceneIdentityDocument.url(for: url)
        guard reload || sceneIdentityURL != destination else { return }
        // Save As carries the live identity map; it never replaces it with a destination's identities.
        if !reload, sceneIdentityURL != nil, sceneIdentities.numberingEnabled || sceneIdentityBaseline != nil { return }
        sceneIdentityURL = destination
        do {
            let disk = FileManager.default.fileExists(atPath: destination.path) ? try Data(contentsOf: destination) : nil
            if let disk {
                guard disk.count <= 16_777_216 else { throw SceneNumberingError.invalidIdentityFile }
                sceneIdentities = try SceneIdentityDocument.decode(disk)
            } else if reload { sceneIdentities = SceneIdentityDocument() }
            sceneIdentityBaseline = disk
            sceneIdentityLoadFailed = false
            identityScreenplay = sceneIdentities.resolve(FountainParser.parse(source))
            characterWorkspace.useScreenplay(identityScreenplay!)
            configureSceneIdentityReconciliation()
        } catch { sceneIdentityLoadFailed = true; sceneNumberingError = error.localizedDescription }
    }

    func checkSceneIdentityFile(at url: URL) throws {
        guard sceneIdentities.numberingEnabled || sceneIdentityBaseline != nil else { return }
        guard !sceneIdentityLoadFailed else { throw SceneNumberingError.invalidIdentityFile }
        let destination = SceneIdentityDocument.url(for: url)
        guard destination.standardizedFileURL == destination.resolvingSymlinksInPath().standardizedFileURL else { throw DocumentError.externalChange }
        let disk = FileManager.default.fileExists(atPath: destination.path) ? try Data(contentsOf: destination) : nil
        let expected = destination == sceneIdentityURL ? sceneIdentityBaseline : nil
        guard disk == expected else { throw DocumentError.externalChange }
    }

    func persistSceneIdentities(at url: URL) throws {
        guard sceneIdentities.numberingEnabled || sceneIdentityBaseline != nil else { return }
        _ = screenplay
        try checkSceneIdentityFile(at: url)
        let data = try sceneIdentities.data()
        let destination = SceneIdentityDocument.url(for: url)
        try data.write(to: destination, options: .atomic)
        sceneIdentityURL = destination; sceneIdentityBaseline = data
    }

    func numberScenes(renumber: Bool = false) throws {
        try applySceneNumbering(try SceneNumbering.number(source, renumber: renumber), action: renumber ? "Renumber all scenes" : "Number scenes")
    }

    func setSceneNumber(id: String, number: String) throws {
        guard let index = screenplay.scenes.firstIndex(where: { $0.id == id }) else { throw SceneNumberingError.missingScene }
        try applySceneNumbering(try SceneNumbering.edit(source, sceneIndex: index, number: number), action: "Edit scene number")
    }

    func completeSceneNumbers() {
        guard sceneNumberingNeedsCompletion, sceneIdentities.numberingEnabled, !applyingSceneNumbers, !applyingAutomation,
              undoManager?.isUndoing != true, undoManager?.isRedoing != true,
              screenplay.scenes.contains(where: { $0.number == nil }) else { return }
        sceneNumberingNeedsCompletion = false
        do { try numberScenes() } catch { sceneNumberingError = error.localizedDescription }
    }

    func configureSceneIdentityReconciliation() {
        shotWorkspace.reconcileIdentities = { [weak self] list in
            guard let self, self.sceneIdentities.numberingEnabled else { return list }
            return self.sceneIdentities.reconciling(list, screenplay: self.screenplay)
        }
    }

    func prepareSceneNumberingReview() throws {
        try prepareNumberingAssets(allowMissingIdentities: true)
        objectWillChange.send()
    }

    private func prepareNumberingAssets(allowMissingIdentities: Bool = false) throws {
        guard !sceneIdentityLoadFailed else { throw SceneNumberingError.invalidIdentityFile }
        if let fileURL { try checkSceneIdentityFile(at: fileURL) }
        guard !shotWorkspace.isGenerating, !characterWorkspace.isBusy,
              screenplayEditorView?.hasMarkedText() != true else { throw AutomationFailure("busy", "Finish the current operation before numbering scenes.") }
        shotWorkspace.prepare(source: source, name: fileURL?.deletingPathExtension().lastPathComponent,
                              identity: fileURL?.path ?? "untitled:" + automationID)
        if let linked = fileURL?.deletingPathExtension().appendingPathExtension("shots.json"),
           shotWorkspace.fileURL == nil, !shotWorkspace.isDirty, FileManager.default.fileExists(atPath: linked.path) {
            try shotWorkspace.openLinked(linked)
        }
        characterWorkspace.prepare(screenplayURL: fileURL, source: source)
        _ = screenplay
        let missing = shotWorkspace.list.anchors.filter { anchor in !sceneIdentities.records.contains { $0.id == anchor.id } }
        _ = sceneIdentities.registerMissingAnchors(missing)
        let unrecovered = shotWorkspace.list.anchors.contains { anchor in
            sceneIdentities.records.contains { $0.id == anchor.id && $0.fingerprint.isEmpty }
        }
        if unrecovered && !allowMissingIdentities {
            throw AutomationFailure("scene_identity_recovery", "Some planning identities are missing. Open Scene numbers and relink them before numbering.")
        }
    }

    private func applySceneNumbering(_ plan: SceneNumberingPlan, action: String) throws {
        try prepareNumberingAssets()
        var next = sceneIdentities
        next.numberingEnabled = true
        guard source != plan.source || sceneIdentities != next else { return }
        restoreNumbering(source: plan.source, identities: next, action: action)
    }

    /// One native undo action changes source and identity state together. Shot IDs never change.
    /// Each heading replacement reconciles character/review offsets separately, preserving marks between headings.
    private func restoreNumbering(source nextSource: String, identities next: SceneIdentityDocument, action: String) {
        let previousSource = source, previousIdentities = sceneIdentities
        let before = screenplay
        let rawAfter = FountainParser.parse(nextSource)
        let after = next.applying(to: rawAfter)
        let ownsGroup = undoManager?.groupingLevel == 0 && undoManager?.isUndoing != true && undoManager?.isRedoing != true
        if ownsGroup { undoManager?.beginUndoGrouping() }
        undoManager?.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated { target.restoreNumbering(source: previousSource, identities: previousIdentities, action: action) }
        }
        undoManager?.setActionName(action)
        applyingSceneNumbers = true
        defer { applyingSceneNumbers = false; if ownsGroup { undoManager?.endUndoGrouping() } }
        var intermediate = source
        let oldHeadings = before.elements.filter { $0.kind == .sceneHeading }
        let newHeadings = after.elements.filter { $0.kind == .sceneHeading }
        for (old, new) in zip(oldHeadings, newHeadings).reversed() where old.text != new.text {
            let updated = (intermediate as NSString).replacingCharacters(in: old.range, with: new.text)
            characterWorkspace.updateSource(updated)
            aiReview.reconcile(from: intermediate, to: updated)
            intermediate = updated
        }
        var list = shotWorkspace.list
        for (old, new) in zip(before.scenes, after.scenes) where old.id == new.id {
            guard let index = list.anchors.firstIndex(where: { $0.id == old.id }) else { continue }
            // A number-only edit can refresh a current anchor, never an already stale one.
            if list.anchors[index].fingerprint == SceneAnchor.digest(old.text) {
                list.anchors[index] = SceneAnchor(id: new.id, heading: new.heading, text: new.text)
            }
        }
        if list != shotWorkspace.list { shotWorkspace.list = list }
        var restored = next
        for index in restored.records.indices {
            if let current = sceneIdentities.records.first(where: { $0.id == restored.records[index].id && $0.fingerprint == restored.records[index].fingerprint }) {
                restored.records[index].numberingFingerprints = Array(Set(restored.records[index].numberingFingerprints + current.numberingFingerprints)).sorted()
            }
        }
        sceneIdentities = restored
        identityScreenplay = sceneIdentities.observeNumbering(rawAfter)
        characterWorkspace.useScreenplay(identityScreenplay!)
        let previousSuppression = suppressSourceUndo, previousAutomation = applyingAutomation
        suppressSourceUndo = true; applyingAutomation = true
        replaceSource(nextSource)
        suppressSourceUndo = previousSuppression; applyingAutomation = previousAutomation
        if previousSource == nextSource {
            updateChangeCount(undoManager?.isUndoing == true ? .changeUndone : undoManager?.isRedoing == true ? .changeRedone : .changeDone)
            objectWillChange.send()
        }
        sceneNumberingError = nil
    }

    func relinkScene(id: String, to sceneID: String) throws {
        guard let index = screenplay.scenes.firstIndex(where: { $0.id == sceneID }) else { throw SceneNumberingError.missingScene }
        try prepareNumberingAssets(allowMissingIdentities: true)
        guard !shotWorkspace.list.shots.contains(where: { $0.sceneID == sceneID }) else {
            throw AutomationFailure("scene_has_planning", "The replacement scene already has shots. Choose an unlinked replacement to preserve both sets of planning.")
        }
        var next = sceneIdentities
        try next.relink(id: id, sceneIndex: index, screenplay: screenplay)
        next.numberingEnabled = true
        restoreNumbering(source: source, identities: next, action: "Relink scene")
    }

    func editSceneNumber(id: String) {
        guard let scene = screenplay.scenes.first(where: { $0.id == id }) else { return }
        let alert = NSAlert()
        alert.messageText = "Edit scene number"
        alert.informativeText = scene.heading
        let field = NSTextField(string: scene.number ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        field.placeholderString = "12A"
        alert.accessoryView = field
        alert.addButton(withTitle: "Apply"); alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            do { try setSceneNumber(id: id, number: field.stringValue) }
            catch { sceneNumberingError = error.localizedDescription }
        }
    }
}
