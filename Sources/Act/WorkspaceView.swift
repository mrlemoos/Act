import ActCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum WorkspaceSection: String { case screenplay, shots, characters, board, context }

struct WorkspaceView: View {
    @ObservedObject var document: FountainDocument
    @State private var sourceMode = false
    @StateObject private var zoom = ScreenplayZoom()
    @State private var workspace: WorkspaceSection = .screenplay
    @ObservedObject private var preferences: WritingPreferences
    @State private var selectedOutlineEntry: String?
    @State private var selection = NSRange(location: 0, length: 0)
    @State private var selectionRequest = UUID()
    @State private var showOutline = false
    @State private var errorMessage: String?
    @State private var showsSceneNumbers = false

    init(document: FountainDocument, initiallyShowsOutline: Bool = false, preferences: WritingPreferences = .shared, initialWorkspace: WorkspaceSection = .screenplay) {
        self.document = document
        self.preferences = preferences
        _showOutline = State(initialValue: initiallyShowsOutline)
        _workspace = State(initialValue: initialWorkspace)
    }

    private var screenplay: FountainScreenplay { document.screenplay }
    private var outlineEntries: [FountainOutlineEntry] { document.outline }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                Button { showOutline.toggle() } label: { Image(systemName: "sidebar.left") }
                    .keyboardShortcut("1", modifiers: [.command, .option])
                    .help(L10n.string("Toggle scene outline", table: "Writing"))
                    .accessibilityLabel(L10n.string("Toggle scene outline", table: "Writing"))
                Spacer()
                Picker(L10n.string("Workspace", table: "Writing"), selection: $workspace) {
                    Text(L10n.string("Screenplay", table: "Writing")).tag(WorkspaceSection.screenplay)
                    Text(L10n.string("Board", table: "Writing")).tag(WorkspaceSection.board)
                    Text(L10n.string("Shot list", table: "Writing")).tag(WorkspaceSection.shots)
                    Text(L10n.string("Characters", table: "Writing")).tag(WorkspaceSection.characters)
                    Text(L10n.string("Context", table: "Writing")).tag(WorkspaceSection.context)
                }.pickerStyle(.segmented).labelsHidden().frame(minWidth: 380, idealWidth: 470, maxWidth: 520)
                Spacer()
                if !document.aiReview.changes.isEmpty {
                    Button { document.showAIReviewPopup() } label: {
                        Label("\(document.aiReview.changes.filter { !$0.dismissed && !$0.reverted }.count)", systemImage: "text.badge.checkmark")
                    }.accessibilityLabel(automationText("Review AI changes")).help(automationText("Review AI changes"))
                }
                Menu {
                    Button(automationText("Automation…")) { AutomationService.shared.showWindow() }
                    Toggle(L10n.string("Scene outline", table: "Writing"), isOn: $showOutline)
                    if workspace == .screenplay {
                        Button("Scene numbers…") { showsSceneNumbers = true }
                        Button("Number scenes") {
                            do { try document.numberScenes() } catch { document.sceneNumberingError = error.localizedDescription }
                        }
                        Toggle(L10n.string("Fountain source", table: "Writing"), isOn: $sourceMode)
                            .keyboardShortcut("m", modifiers: [.command, .shift])
                        Divider()
                        Button(L10n.string("PDF Preview…", table: "Writing")) { document.showPDFPreview() }
                        Button(L10n.string("Export PDF…", table: "Writing"), action: exportPDF)
                            .keyboardShortcut("e", modifiers: [.command, .shift])
                    }
                    Divider()
                    Button(L10n.string("Settings…", table: "Writing")) { (NSApp.delegate as? ActApplicationDelegate)?.openSettings(nil) }
                } label: { Image(systemName: "ellipsis").frame(width: 20) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help(L10n.string("View and export", table: "Writing")).accessibilityLabel(L10n.string("View and export", table: "Writing"))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24).frame(height: 42)
            .background(Color(nsColor: .windowBackgroundColor))
            Divider()
            HStack(spacing: 0) {
                if showOutline && workspace != .board && workspace != .context {
                    outline.frame(width: 228)
                    Divider()
                }
                if workspace == .board {
                    if let board = document.projectBoard { ProjectBoardView(document: board) }
                } else if workspace == .shots {
                    ShotWorkspace(document: document)
                } else if workspace == .context {
                    ContextWorkspace(document: document)
                } else if workspace == .characters {
                    CharacterWorkspace(document: document)
                } else {
                    screenplayEditor
                }
                if document.showsSettings {
                    Divider()
                    SettingsView(preferences: preferences) { document.showsSettings = false }
                        .frame(width: 320)
                }
            }

        }
        .frame(minWidth: 820, minHeight: 540)
        .onChange(of: document.requestedWorkspace) { _, value in if let value { workspace = value } }
        .onChange(of: document.requestedSceneID) { _, value in
            if let scene = screenplay.scenes.first(where: { $0.id == value }) {
                workspace = .screenplay; selection = NSRange(location: scene.range.location, length: 0); selectionRequest = UUID()
            }
        }
        .onChange(of: document.automationSelectionRequest) { _, _ in
            if let range = document.automationSelection {
                workspace = .screenplay; selection = range; selectionRequest = UUID()
            }
        }
        .onChange(of: workspace) { _, value in
            document.requestedWorkspace = value
            if value == .board { document.ensureProjectBoard() }
            document.isShotWorkspaceActive = value == .shots
            document.isCharacterWorkspaceActive = value == .characters
        }
        .onChange(of: document.showsSettings) { _, value in if value { showOutline = false } }
        .onChange(of: showOutline) { _, value in if value { document.showsSettings = false } }
        .onAppear {
            if let requested = document.requestedWorkspace { workspace = requested }
            if workspace == .board { document.ensureProjectBoard() }
            if document.showsSettings { showOutline = false }
            document.isShotWorkspaceActive = workspace == .shots
            document.isCharacterWorkspaceActive = workspace == .characters
        }
        .alert(L10n.string("Unable to export PDF", table: "Writing"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L10n.string("OK", table: "Writing")) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
        .sheet(isPresented: $showsSceneNumbers) { SceneNumbersView(document: document) }
        .alert("Scene numbering", isPresented: Binding(get: { document.sceneNumberingError != nil }, set: { if !$0 { document.sceneNumberingError = nil } })) {
            Button("OK") { document.sceneNumberingError = nil }
        } message: { Text(document.sceneNumberingError ?? "") }
    }

    private var outline: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.string("Outline", table: "Writing")).font(.system(size: 11, weight: .medium))
                Spacer()
            }.foregroundStyle(.secondary).padding(.horizontal, 22).padding(.top, 25).padding(.bottom, 18)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if outlineEntries.isEmpty {
                        Text(L10n.string("No outline", table: "Writing"))
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .padding(.horizontal, 12).padding(.top, 4)
                    }
                    ForEach(outlineEntries) { entry in
                        Button {
                            selectedOutlineEntry = entry.id
                            selection = NSRange(location: entry.range.location, length: 0)
                            selectionRequest = UUID()
                            workspace = .screenplay
                        } label: {
                            Text(entry.text.isEmpty ? (entry.kind == .section ? L10n.string("Untitled section", table: "Writing") : L10n.string("Synopsis", table: "Writing")) : entry.text)
                                .font(.system(size: entry.kind == .section ? 12 : 11, weight: entry.kind == .section ? .semibold : entry.kind == .synopsis ? .regular : .medium))
                                .foregroundStyle(entry.kind == .section ? Color(nsColor: SectionColours.forLevel(entry.depth + 1)) : entry.kind == .synopsis ? Color.secondary : Color.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 12 + CGFloat(min(entry.depth, 5)) * 10)
                                .padding(.trailing, 12)
                                .padding(.vertical, entry.kind == .synopsis ? 5 : 10)
                                .background(selectedOutlineEntry == entry.id ? Color.primary.opacity(0.055) : .clear, in: RoundedRectangle(cornerRadius: 5))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(entry.kind == .synopsis ? L10n.format("Synopsis: %@", entry.text, table: "Writing") : entry.text)
                    }
                }.padding(.horizontal, 10)
            }
            Spacer(minLength: 0)
        }.background(Color(nsColor: .windowBackgroundColor))
    }

    private var screenplayEditor: some View {
        ZStack(alignment: .top) {
            Color(nsColor: .textBackgroundColor)
            ScreenplayEditor(document: document, sourceMode: sourceMode, selection: selection, selectionRequest: selectionRequest, settings: preferences.settings, zoom: zoom)
        }
        .overlay(alignment: .bottomTrailing) {
            ScreenplayZoomControl(zoom: zoom).padding(.trailing, 22).padding(.bottom, 16)
        }
    }

    private func exportPDF() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = (document.fileURL?.deletingPathExtension().lastPathComponent ?? L10n.string("Screenplay", table: "Writing")) + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ScreenplayPDF.export(source: document.source, to: url, settings: preferences.settings) }
        catch { errorMessage = error.localizedDescription }
    }
}
