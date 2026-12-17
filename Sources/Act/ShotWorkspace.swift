import SwiftUI
import AppKit
import ActCore
import UniformTypeIdentifiers

@MainActor
final class ShotWorkspaceModel: ObservableObject {
    @Published var list = ShotListDocument(source: "") {
        didSet {
            automationRevision = UUID().uuidString
            guard !restoring else { return }
            isDirty = true
            persistRecovery()
        }
    }
    @Published private(set) var automationRevision = UUID().uuidString
    @Published var markdownDraft: String?
    private var markdownRevision: String?
    @Published var selectedSceneID = ""
    @Published var isDirty = false
    @Published var fileURL: URL?
    @Published var error: String?
    @Published var status = ""
    @Published var isGenerating = false
    @Published var isDownloading = false
    @Published var modelURL: URL?
    @Published var executableURL = LocalGenerationConfiguration.discoveredExecutableURL
    private var baseline: Data?
    private var restoring = false
    private var task: Task<Void, Never>?
    private var recoveryIdentity: String?
    private var screenplayFingerprint = ""
    var automationRecoveryDirectory: URL?
    var reconcileIdentities: ((ShotListDocument) -> ShotListDocument)?
    private var recoveryStore: ShotRecoveryStore {
        let isolated = ProcessInfo.processInfo.environment["ACT_AUTOMATION_DIRECTORY"].map { URL(fileURLWithPath: $0).appendingPathComponent("ShotRecovery") }
        return ShotRecoveryStore(directory: automationRecoveryDirectory ?? isolated ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Act/ShotRecovery", isDirectory: true))
    }
    private var recoveryRecord: ShotRecoveryRecord {
        ShotRecoveryRecord(document: list, path: fileURL?.path, baseline: baseline, isDirty: isDirty, screenplayFingerprint: screenplayFingerprint, screenplayIdentity: recoveryIdentity ?? "")
    }
    private var modelStore: LocalModelStore {
        LocalModelStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Act/Models", isDirectory: true))
    }

    init() {
        let defaults = UserDefaults.standard
        if let path = defaults.string(forKey: "Act.localModelPath"), FileManager.default.fileExists(atPath: path) { modelURL = URL(fileURLWithPath: path) }
        if let path = defaults.string(forKey: "Act.localRuntimePath"), FileManager.default.isExecutableFile(atPath: path) { executableURL = URL(fileURLWithPath: path) }
        if modelURL == nil && modelStore.isDownloaded { modelURL = modelStore.modelURL }
    }

    func prepare(source: String, name: String?, identity: String) {
        guard recoveryIdentity == nil else { return }
        recoveryIdentity = identity
        screenplayFingerprint = SceneAnchor.digest(source)
        restoring = true
        defer { restoring = false }
        if let recovered = recoveryStore.load(identity: identity, source: source) {
            list = recovered.document
            fileURL = recovered.path.map { URL(fileURLWithPath: $0) }
            baseline = recovered.baseline
            isDirty = recovered.isDirty
            status = recovered.isDirty ? L10n.string("Recovered unsaved shot-list edits. Save to keep them.", table: "Shots") : L10n.string("Reopened your shot list.", table: "Shots")
            if recovered.screenplayIdentity != identity {
                do { try recoveryStore.relocate(from: recovered.screenplayIdentity, to: identity, record: recoveryRecord) }
                catch { self.error = L10n.format("Could not move recovered shot-list edits: %@", error.localizedDescription, table: "Shots") }
            }
        } else {
            list = ShotListDocument(title: "\(name ?? "Untitled") shots", screenplayName: name, source: source)
        }
        let reconciled = reconcileIdentities?(list) ?? list
        if reconciled != list { list = reconciled; isDirty = true }
    }

    func updateScreenplaySource(_ source: String) {
        screenplayFingerprint = SceneAnchor.digest(source)
        if recoveryIdentity != nil { persistRecovery() }
    }

    func relocateRecovery(identity: String) {
        guard let oldIdentity = recoveryIdentity, oldIdentity != identity else { return }
        do {
            try recoveryStore.relocate(from: oldIdentity, to: identity, record: recoveryRecord)
            recoveryIdentity = identity
        } catch { self.error = L10n.format("Could not move shot-list recovery after saving your screenplay: %@", error.localizedDescription, table: "Shots") }
    }

    func addShot(anchor: SceneAnchor) {
        guard !isGenerating else { return }
        if !list.anchors.contains(where: { $0.id == anchor.id }) { list.acknowledge(anchor) }
        list.shots.append(Shot(sceneID: anchor.id, framing: "Wide", action: "", cameraMovement: "Static", rationale: ""))
    }

    func removeShot(_ id: UUID) {
        guard !isGenerating else { return }
        list.shots.removeAll { $0.id == id }
    }

    func editMarkdown(scenes: [SceneAnchor] = []) {
        guard !isGenerating, markdownDraft == nil else { return }
        do {
            markdownDraft = try ShotMarkdown.editingSource(for: list, scenes: scenes)
            markdownRevision = automationRevision
        } catch { self.error = error.localizedDescription }
    }

    func applyMarkdown(scenes: [SceneAnchor]) {
        guard let markdownDraft else { return }
        do {
            guard markdownRevision == automationRevision else { throw DocumentError.externalChange }
            let updated = try ShotMarkdown.applying(markdownDraft, to: list, scenes: scenes)
            if updated != list { list = updated }
            self.markdownDraft = nil
        } catch { self.error = error.localizedDescription }
    }

    func save(asCopy: Bool = false) {
        do {
            if !asCopy, let fileURL {
                let onDisk = try Data(contentsOf: fileURL)
                guard onDisk == baseline else {
                    error = L10n.string("The shot-list file changed outside Act. Open it again to reload, or use Save Copy to preserve your edits separately.", table: "Shots")
                    return
                }
                try write(to: fileURL)
                return
            }
            let panel = NSSavePanel()
            panel.title = L10n.string("Save shot list", table: "Shots")
            panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "\(list.screenplayName ?? "Untitled").shots.json"
            panel.allowedContentTypes = [.json]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try write(to: url)
        } catch { self.error = error.localizedDescription }
    }

    func open() {
        guard !isGenerating, !isDownloading else { error = L10n.string("Cancel the current operation before opening another shot list.", table: "Shots"); return }
        guard discardConfirmed() else { return }
        let panel = NSOpenPanel()
        panel.title = L10n.string("Open shot list", table: "Shots")
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let loaded = try ShotListStore.decode(data)
            restoring = true
            list = loaded
            restoring = false
            fileURL = url
            baseline = data
            isDirty = false
            if let reconciled = reconcileIdentities?(list), reconciled != list { list = reconciled }
            status = L10n.format("Opened %@", url.lastPathComponent, table: "Shots")
            persistRecovery()
        } catch { self.error = error.localizedDescription }
    }

    func openLinked(_ url: URL) throws {
        guard !isGenerating, !isDownloading, !isDirty else {
            throw DocumentError.externalChange
        }
        let data = try Data(contentsOf: url)
        let loaded = try ShotListStore.decode(data)
        restoring = true
        list = loaded
        restoring = false
        fileURL = url; baseline = data; isDirty = false
        if let reconciled = reconcileIdentities?(list), reconciled != list { list = reconciled }
        status = L10n.format("Opened %@", url.lastPathComponent, table: "Shots")
        persistRecovery()
    }

    func chooseModel() {
        let panel = NSOpenPanel()
        panel.title = L10n.string("Choose a GGUF model", table: "Shots")
        panel.message = L10n.string("Choose a local instruct model supported by llama.cpp. No screenplay text leaves your Mac.", table: "Shots")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.pathExtension.lowercased() == "gguf" else { error = L10n.string("Choose a GGUF model file.", table: "Shots"); return }
        modelURL = url
        UserDefaults.standard.set(url.path, forKey: "Act.localModelPath")
    }

    func chooseRuntime() {
        let panel = NSOpenPanel()
        panel.title = L10n.string("Choose llama.cpp runtime", table: "Shots")
        panel.message = L10n.string("Select the llama.cpp llama-completion or llama-cli executable. It runs locally using your Mac's GPU.", table: "Shots")
        panel.showsHiddenFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard FileManager.default.isExecutableFile(atPath: url.path) else { error = L10n.string("Choose an executable llama-cli binary.", table: "Shots"); return }
        executableURL = url
        UserDefaults.standard.set(url.path, forKey: "Act.localRuntimePath")
    }

    func downloadModel() {
        guard !isDownloading else { return }
        isDownloading = true
        status = L10n.string("Downloading and verifying the model. Screenplay text stays on this Mac.", table: "Shots")
        task = Task {
            defer { isDownloading = false; task = nil }
            do {
                let url = try await modelStore.download()
                modelURL = url
                UserDefaults.standard.set(url.path, forKey: "Act.localModelPath")
                status = L10n.string("Model ready. Generation works offline.", table: "Shots")
            } catch is CancellationError { status = L10n.string("Download cancelled.", table: "Shots") }
            catch where Task.isCancelled { status = L10n.string("Download cancelled.", table: "Shots") }
            catch { self.error = error.localizedDescription; status = L10n.string("Model download failed. You can retry.", table: "Shots") }
        }
    }

    func generateFromMarkdown(scene: FountainScene, section: ShotMarkdown.SceneSection, scenes: [SceneAnchor], source: String, screenplayURL: URL?) {
        guard let draft = markdownDraft, !isGenerating, !isDownloading else { return }
        do {
            guard markdownRevision == automationRevision else { throw DocumentError.externalChange }
            let edited = try ShotMarkdown.applying(draft, to: list, scenes: scenes)
            generate(scene: scene, source: source, screenplayURL: screenplayURL, markdown: (draft, section, edited))
        } catch { self.error = error.localizedDescription }
    }

    func generate(scene: FountainScene, source: String, screenplayURL: URL? = nil,
                  markdown: (source: String, section: ShotMarkdown.SceneSection, list: ShotListDocument)? = nil) {
        guard !isGenerating, !isDownloading else { return }
        guard let executableURL, let modelURL else { error = L10n.string("Choose a local runtime and model first.", table: "Shots"); return }
        let anchor = SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text)
        let startingList = markdown?.list ?? list
        let startingRevision = automationRevision
        if startingList.shots.contains(where: { $0.sceneID == scene.id }) {
            let alert = NSAlert()
            alert.messageText = L10n.string("Replace this scene's shots?", table: "Shots")
            alert.informativeText = L10n.string("Generation will replace existing shots for this scene only after it succeeds. Save a copy first to keep the current version.", table: "Shots")
            alert.addButton(withTitle: L10n.string("Generate and Replace", table: "Shots"))
            alert.addButton(withTitle: L10n.string("Cancel", table: "Shots"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        isGenerating = true
        status = L10n.string("Planning shots on your Mac…", table: "Shots")
        task = Task {
            defer { isGenerating = false; task = nil }
            do {
                let shots = try await LocalShotGenerator().generate(sceneID: scene.id, heading: scene.heading, source: scene.text, configuration: .init(executableURL: executableURL, modelURL: modelURL), context: FountainContext(source: source))
                try Task.checkCancellation()
                guard screenplayFingerprint == SceneAnchor.digest(source) else { throw FountainContextError.conflict }
                let previous = list
                guard automationRevision == startingRevision else { throw DocumentError.externalChange }
                var generated = startingList
                let existingHeading = generated.anchors.first { $0.id == scene.id }?.heading
                var refreshed = anchor
                refreshed.heading = existingHeading ?? anchor.heading
                try generated.replaceShots(for: refreshed, with: shots)
                let order = Dictionary(uniqueKeysWithValues: startingList.anchors.enumerated().map { ($0.element.id, $0.offset) })
                generated.anchors.sort { order[$0.id, default: Int.max] < order[$1.id, default: Int.max] }
                let updatedSource = try markdown.map {
                    try ShotMarkdown.replacingSceneBody(in: $0.source, section: $0.section, with: generated)
                }
                generated.sourceFingerprint = SceneAnchor.digest(source)
                list = generated
                if let updatedSource {
                    markdownDraft = updatedSource
                    markdownRevision = automationRevision
                }
                status = L10n.format(shots.count == 1 ? "Generated %d shot. Review and edit before saving." : "Generated %d shots. Review and edit before saving.", shots.count, table: "Shots")
                do {
                    if let url = try saveGeneratedMarkdown(generated, previous: previous, screenplayURL: screenplayURL) {
                        status = L10n.format("Saved %@", url.lastPathComponent, table: "Shots")
                    }
                } catch { self.error = error.localizedDescription }
            } catch is CancellationError { status = L10n.string("Generation cancelled. Existing shots preserved.", table: "Shots") }
            catch { self.error = error.localizedDescription; status = L10n.string("Generation failed. Existing shots preserved. Retry when ready.", table: "Shots") }
        }
    }

    private func saveGeneratedMarkdown(_ generated: ShotListDocument, previous: ShotListDocument, screenplayURL: URL?) throws -> URL? {
        let data = try ShotMarkdown.data(for: generated)
        let destination = screenplayURL?.deletingPathExtension().appendingPathExtension(ShotMarkdown.contentTypeExtension)
        if let destination {
            if !FileManager.default.fileExists(atPath: destination.path) {
                try data.write(to: destination, options: [.withoutOverwriting])
                return destination
            }
            if try Data(contentsOf: destination) == ShotMarkdown.data(for: previous) {
                try data.write(to: destination, options: .atomic)
                return destination
            }
        }

        return try saveMarkdown(data, suggestedURL: destination)
    }

    func exportMarkdown(screenplayURL: URL?) {
        do {
            let destination = screenplayURL?.deletingPathExtension().appendingPathExtension(ShotMarkdown.contentTypeExtension)
            if let url = try saveMarkdown(ShotMarkdown.data(for: list), suggestedURL: destination) {
                status = L10n.format("Saved %@", url.lastPathComponent, table: "Shots")
            }
        } catch { self.error = error.localizedDescription }
    }

    private func saveMarkdown(_ data: Data, suggestedURL destination: URL?) throws -> URL? {
        let panel = NSSavePanel()
        panel.title = L10n.string("Save shot list", table: "Shots")
        panel.directoryURL = destination?.deletingLastPathComponent()
        panel.nameFieldStringValue = destination?.lastPathComponent ?? "\(list.screenplayName ?? "Untitled").shots.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        try data.write(to: url, options: .atomic)
        return url
    }

    func cancel() { task?.cancel() }

    func applyAutomationList(_ updated: ShotListDocument, to url: URL) throws {
        guard !isGenerating, !isDownloading else { throw AutomationFailure("busy", "Shot workspace is busy.") }
        let disk = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
        guard disk == baseline else { throw DocumentError.externalChange }
        let data = try ShotListStore.data(for: updated)
        try data.write(to: url, options: .atomic)
        list = updated; fileURL = url; baseline = data; isDirty = false
        persistRecovery()
    }

    private func write(to url: URL) throws {
        let data = try ShotListStore.data(for: list)
        try data.write(to: url, options: .atomic)
        fileURL = url
        baseline = data
        isDirty = false
        status = L10n.format("Saved %@", url.lastPathComponent, table: "Shots")
        persistRecovery()
    }

    private func persistRecovery() {
        guard let recoveryIdentity else { return }
        do { try recoveryStore.save(record: recoveryRecord, identity: recoveryIdentity) }
        catch { self.error = L10n.format("Could not save shot-list recovery: %@", error.localizedDescription, table: "Shots") }
    }

    func discardRecovery() {
        guard let recoveryIdentity else { return }
        do {
            try recoveryStore.discard(identity: recoveryIdentity)
            isDirty = false
        } catch { self.error = L10n.format("Could not discard shot-list recovery: %@", error.localizedDescription, table: "Shots") }
    }

    private func discardConfirmed() -> Bool {
        guard isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = L10n.string("Open another shot list?", table: "Shots")
        alert.informativeText = L10n.string("Current unsaved edits will be replaced. Save a copy first to keep them.", table: "Shots")
        alert.addButton(withTitle: L10n.string("Cancel", table: "Shots"))
        alert.addButton(withTitle: L10n.string("Discard and Open", table: "Shots"))
        return alert.runModal() == .alertSecondButtonReturn
    }
}

struct ShotWorkspace: View {
    @ObservedObject var document: FountainDocument
    @ObservedObject private var model: ShotWorkspaceModel
    @State private var showingSetup = false
    @State private var markdownSelection: TextSelection?
    @State private var openedMarkdown = false
    private struct BlockingTarget: Identifiable {
        let sceneID: String
        let shotID: UUID
        var id: UUID { shotID }
    }

    @State private var blockingTarget: BlockingTarget?
    @State private var untitledIdentity = UUID().uuidString
    init(document: FountainDocument) {
        self.document = document
        self.model = document.shotWorkspace
    }

    private var screenplay: FountainScreenplay { document.screenplay }
    private var scenes: [FountainScene] { screenplay.scenes }
    private var scene: FountainScene? { model.selectedSceneID.isEmpty ? scenes.first : scenes.first { $0.id == model.selectedSceneID } }
    private var anchors: [SceneAnchor] { scenes.map { SceneAnchor(id: $0.id, heading: $0.heading, text: $0.text) } }

    var body: some View {
        Group {
            if model.markdownDraft != nil {
                markdownEditor
            } else {
                readerWorkspace
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear {
            model.prepare(source: document.source, name: document.fileURL?.deletingPathExtension().lastPathComponent, identity: document.fileURL?.path ?? "untitled:" + untitledIdentity)
            if model.selectedSceneID.isEmpty { model.selectedSceneID = scenes.first?.id ?? model.list.anchors.first?.id ?? "" }
            if !openedMarkdown, !scenes.isEmpty || !model.list.shots.isEmpty {
                openedMarkdown = true
                model.editMarkdown(scenes: anchors)
            }
        }
        .onChange(of: scenes.map(\.id)) { _, ids in
            if !ids.contains(model.selectedSceneID), !model.list.anchors.contains(where: { $0.id == model.selectedSceneID }) {
                model.selectedSceneID = ids.first ?? ""
            }
        }
        .alert(L10n.string("Shot list", table: "Shots"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button(L10n.string("OK", table: "Shots")) { model.error = nil } } message: { Text(model.error ?? "") }
        .sheet(isPresented: $showingSetup) { setupView }
        .sheet(item: $blockingTarget) { target in
            BlockingPlanWorkspace(document: document, shots: model, sceneID: target.sceneID, shotID: target.shotID)
        }
    }

    private var markdownEditor: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Shot list Markdown", systemImage: "doc.plaintext")
                    .font(.headline)
                Spacer()
                ControlGroup {
                    formatButton("Bold", icon: "bold", marker: "**")
                        .keyboardShortcut("b", modifiers: .command)
                    formatButton("Italic", icon: "italic", marker: "*")
                        .keyboardShortcut("i", modifiers: .command)
                    formatButton("Bold italic", icon: "bold", marker: "***")
                        .keyboardShortcut("b", modifiers: [.command, .option])
                    formatButton("Normal text", icon: "textformat", marker: "")
                        .keyboardShortcut("0", modifiers: [.command, .option])
                }
                .disabled(model.isGenerating)
                if model.isGenerating || model.isDownloading {
                    ProgressView().controlSize(.small)
                    Button("Stop") { model.cancel() }
                } else {
                    Button("Generate") { generateAtCursor() }
                        .disabled(sectionAtCursor == nil)
                        .help("Generate shots under the scene heading above the cursor")
                }
                Button("Cancel") { model.markdownDraft = nil }.disabled(model.isGenerating)
                Button("Apply") { model.applyMarkdown(scenes: anchors) }
                    .disabled(model.isGenerating)
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 28).padding(.vertical, 16)
            .background(.bar)
            Divider()
            ShotMarkdownTextEditor(
                text: Binding(get: { model.markdownDraft ?? "" }, set: { model.markdownDraft = $0 }),
                selection: $markdownSelection,
                editable: !model.isGenerating
            )
            .frame(maxWidth: 820)
            .padding(.horizontal, 24)
            Divider()
            Text("Generate uses the scene heading above the cursor. Keep Act comments to retain existing links.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.vertical, 10)
        }
    }

    private var sectionAtCursor: ShotMarkdown.SceneSection? {
        guard let source = model.markdownDraft else { return nil }
        let range: Range<String.Index>
        if let indices = markdownSelection?.indices {
            guard case .selection(let selection) = indices else { return nil }
            range = selection
        } else {
            range = source.startIndex..<source.startIndex
        }
        return ShotMarkdown.sceneSection(in: source, selection: range, scenes: anchors)
    }

    private func generateAtCursor() {
        guard let section = sectionAtCursor, let target = scenes.first(where: { $0.id == section.sceneID }) else { return }
        if model.modelURL == nil || model.executableURL == nil {
            showingSetup = true
            return
        }
        // Keep a valid selection above the body that will be replaced.
        let position = section.heading.lowerBound
        markdownSelection = TextSelection(range: position..<position)
        model.generateFromMarkdown(scene: target, section: section, scenes: anchors,
                                   source: document.source, screenplayURL: document.fileURL)
    }

    private func formatButton(_ title: String, icon: String, marker: String) -> some View {
        Button {
            guard var source = model.markdownDraft else { return }
            let selection: Range<String.Index>
            if let indices = markdownSelection?.indices {
                guard case .selection(let range) = indices else { return }
                selection = range
            } else {
                selection = source.endIndex..<source.endIndex
            }
            let applied = MarkdownEmphasis.apply(marker, to: &source, selection: selection)
            model.markdownDraft = source
            markdownSelection = TextSelection(range: applied)
        } label: {
            if marker == "***" {
                Text("BI").bold().italic()
            } else {
                Label(title, systemImage: icon).labelStyle(.iconOnly)
            }
        }
        .help(title)
        .accessibilityLabel(title)
    }

    private var readerWorkspace: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Edit Markdown", systemImage: "pencil") { model.editMarkdown(scenes: anchors) }
                    .disabled(model.isGenerating || (scenes.isEmpty && model.list.shots.isEmpty))
                if model.isDirty {
                    Circle().fill(.secondary).frame(width: 5, height: 5)
                        .help(L10n.string("Unsaved shot-list changes", table: "Shots")).accessibilityLabel(L10n.string("Unsaved shot-list changes", table: "Shots"))
                }
                Spacer()
                Button {
                    if let scene {
                        model.addShot(anchor: SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text))
                        model.editMarkdown(scenes: anchors)
                    }
                } label: { Image(systemName: "plus") }
                .disabled(scene == nil || model.isGenerating).help(L10n.string("Add shot", table: "Shots")).accessibilityLabel(L10n.string("Add shot", table: "Shots"))
                Menu {
                    Button(L10n.string("Open shot list…", table: "Shots")) { model.open() }
                    Button(L10n.string("Save shot list", table: "Shots")) { model.save() }
                    Button(L10n.string("Save copy…", table: "Shots")) { model.save(asCopy: true) }
                    Button("Save Markdown…") { model.exportMarkdown(screenplayURL: document.fileURL) }
                        .disabled(model.list.shots.isEmpty)
                    Divider()
                    Button(L10n.string("Local AI…", table: "Shots")) { showingSetup = true }
                } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(L10n.string("Shot list actions", table: "Shots"))
            }.padding(.horizontal, 28).padding(.vertical, 16)
                .background(.bar)
            Divider()
            if let scene, model.list.shots.contains(where: { $0.sceneID == scene.id }), model.list.linkState(for: scene.id, currentScenes: anchors) == .changed {
                Label(L10n.string("Scene changed. Review these shots.", table: "Shots"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).padding(.horizontal, 28).padding(.bottom, 12)
            }
            ShotMarkdownReader(document: document, model: model, scenes: scenes) { shot in
                blockingTarget = BlockingTarget(sceneID: shot.sceneID, shotID: shot.id)
            }
        }
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L10n.string("Local AI", table: "Shots")).font(.title2).fontWeight(.semibold)
            Text(L10n.string("Runs offline after model download.", table: "Shots")).foregroundStyle(.secondary)
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.string("Runtime", table: "Shots")).font(.caption).foregroundStyle(.secondary)
                    Text(model.executableURL?.lastPathComponent ?? L10n.string("Not installed", table: "Shots"))
                        .help(model.executableURL?.path ?? L10n.string("Install llama.cpp to generate shots locally.", table: "Shots"))
                }
                Spacer()
                Button(L10n.string("Choose…", table: "Shots")) { model.chooseRuntime() }
            }
            if model.executableURL == nil {
                Text("brew install llama.cpp").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.string("Model", table: "Shots")).font(.caption).foregroundStyle(.secondary)
                Text(model.modelURL?.lastPathComponent ?? LocalModelStore.recommendedName).lineLimit(2)
                HStack {
                    Button(L10n.string("Choose model…", table: "Shots")) { model.chooseModel() }
                    if model.isDownloading {
                        ProgressView().controlSize(.small)
                        Button(L10n.string("Cancel", table: "Shots")) { model.cancel() }
                    } else {
                        Button(L10n.string("Download · 4.7 GB", table: "Shots")) { model.downloadModel() }.disabled(model.isGenerating)
                    }
                }
            }
            if model.isDownloading { Text(L10n.string("Downloading and verifying…", table: "Shots")).font(.caption).foregroundStyle(.secondary) }
            HStack { Spacer(); Button(L10n.string("Done", table: "Shots")) { showingSetup = false }.keyboardShortcut(.defaultAction) }
        }.padding(28).frame(width: 460)
    }
}
