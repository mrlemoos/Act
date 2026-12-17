import ActCore
import SwiftUI

struct ShotMarkdownReader: View {
    @ObservedObject var document: FountainDocument
    @ObservedObject var model: ShotWorkspaceModel
    let scenes: [FountainScene]
    let openBlocking: (Shot) -> Void
    @State private var pages: [String: Page] = [:]
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var list: ShotListDocument { model.list }
    private var selection: String { model.selectedSceneID }

    private struct Page {
        let heading: String
        let notes: String?
        let shots: [Entry]
    }

    private struct Entry: Identifiable {
        let id: UUID
        let type: String
        var title: String
        var paragraph: String
    }

    private var navigation: [SceneAnchor] {
        let planned = Set(list.shots.map(\.sceneID))
        return list.anchors.filter { pages[$0.id] != nil && (planned.contains($0.id) || $0.markdownNotes != nil) }
    }

    private var unplannedScenes: [FountainScene] {
        let planned = Set(list.shots.map(\.sceneID)).union(list.anchors.filter { $0.markdownNotes != nil }.map(\.id))
        return scenes.filter { !planned.contains($0.id) }
    }

    @State private var showingUnplannedScenes = false

    var body: some View {
        ScrollViewReader { reader in
            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        Text("Contents")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 8)
                        ForEach(navigation) { scene in
                            let page = pages[scene.id]
                            sceneButton(id: scene.id, heading: page.map { inline($0.heading) } ?? AttributedString(scene.heading)) {
                                reader.scrollTo(scene.id, anchor: .top)
                            }

                            if let page {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(page.shots) { shot in
                                        Button {
                                            model.selectedSceneID = scene.id
                                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                                reader.scrollTo(shot.id, anchor: .top)
                                            }
                                        } label: {
                                            Text(inline(shot.title))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(.horizontal, 10).padding(.vertical, 6)
                                                .contentShape(Rectangle())
                                        }.buttonStyle(.plain)
                                    }
                                }
                                .overlay(alignment: .leading) {
                                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                                .padding(.leading, 14)
                                .padding(.bottom, 6)
                            }
                        }
                        if !unplannedScenes.isEmpty {
                            DisclosureGroup("Scenes without shots", isExpanded: $showingUnplannedScenes) {
                                ForEach(unplannedScenes, id: \.id) { scene in
                                    sceneButton(id: scene.id, heading: AttributedString(scene.numberedHeading)) {
                                        reader.scrollTo("unplanned-scene", anchor: .top)
                                    }
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(10)
                        }
                    }.padding(12)
                }
                .frame(minWidth: 160, idealWidth: 220, maxWidth: 240)
                .background(.regularMaterial)
                .accessibilityLabel("Shot list contents")

                Divider()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        ForEach(navigation) { scene in
                            let page = pages[scene.id]
                            Text(page.map { inline($0.heading) } ?? AttributedString(scene.heading))
                                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityHeading(.h1)
                                .id(scene.id)

                            if let page {
                                if let notes = page.notes {
                                    Text(inline(notes))
                                        .font(.system(size: 17, design: .serif))
                                        .lineSpacing(6)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                ForEach(page.shots) { entry in
                                    shotView(entry, sceneID: scene.id)
                                        .id(entry.id)
                                }
                            }
                        }
                        if let current = unplannedScenes.first(where: { $0.id == selection }) {
                            Text(current.heading)
                                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                                .accessibilityHeading(.h1)
                                .id("unplanned-scene")
                            Text(L10n.string("No shots yet.", table: "Shots"))
                                .foregroundStyle(.secondary)
                        }
                        if failed {
                            Text("Could not render the shot list.").foregroundStyle(.secondary)
                        } else if navigation.isEmpty && scenes.isEmpty {
                            Text(L10n.string(scenes.isEmpty ? "Add a scene to your screenplay." : "No shots yet.", table: "Shots"))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: selection) { _, selected in
                    if pages[selected] == nil { reader.scrollTo("unplanned-scene", anchor: .top) }
                }
            }
        }
        .onAppear {
            showingUnplannedScenes = list.shots.isEmpty || unplannedScenes.contains { $0.id == selection }
        }
        .task(id: list) { refresh() }
    }

    private func sceneButton(id: String, heading: AttributedString, scroll: @escaping () -> Void) -> some View {
        Button {
            model.selectedSceneID = id
            scroll()
        } label: {
            Text(heading)
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(selection == id ? Color.accentColor : Color.primary)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(selection == id ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }

    private func shotView(_ entry: Entry, sceneID: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(inline(entry.type))
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHeading(.h2)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(inline(entry.title)).accessibilityHeading(.h3)
                Button {
                    if let shot = list.shots.first(where: { $0.id == entry.id }) { openBlocking(shot) }
                } label: {
                    Image(systemName: "viewfinder").font(.body)
                }
                .buttonStyle(.borderless)
                .help("Open blocking plan for this shot")
                .accessibilityLabel("Open blocking plan for this shot")
                .disabled(model.isGenerating || !scenes.contains { $0.id == sceneID })
            }
            .font(.system(size: 26, weight: .semibold, design: .serif))

            if !entry.paragraph.isEmpty {
                Text(inline(entry.paragraph))
                    .font(.system(size: 17, design: .serif))
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if scenes.contains(where: { $0.id == sceneID }) {
                StoryboardImageStrip(document: document, shotID: entry.id)
            }
        }
        .padding(.bottom, 8)
    }

    private func inline(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
    }

    private func refresh() {
        do {
            let markdown = String(decoding: try ShotMarkdown.data(for: list), as: UTF8.self)
            let shotsByScene = Dictionary(grouping: list.shots, by: \.sceneID)
            let sceneIDs = list.anchors.map(\.id)
            // The renderer escapes content so only structural headings start with a Markdown marker.
            let sections = ("\n" + markdown).components(separatedBy: "\n# ").dropFirst()
            pages = Dictionary(uniqueKeysWithValues: zip(sceneIDs, sections).map { id, section in
                let blocks = section.components(separatedBy: "\n\n")
                let shots = shotsByScene[id, default: []]
                var entries: [Entry] = []
                for block in blocks.dropFirst() {
                    let text = block.trimmingCharacters(in: .newlines)
                    if text.hasPrefix("## "), entries.count < shots.count {
                        entries.append(Entry(id: shots[entries.count].id, type: String(text.dropFirst(3)), title: "", paragraph: ""))
                    } else if !entries.isEmpty, text.hasPrefix("### ") {
                        entries[entries.count - 1].title = String(text.dropFirst(4))
                    } else if !entries.isEmpty {
                        if !entries[entries.count - 1].paragraph.isEmpty {
                            entries[entries.count - 1].paragraph += "\n\n"
                        }
                        entries[entries.count - 1].paragraph += text
                    }
                }
                return (id, Page(heading: blocks.first ?? "", notes: list.anchors.first { $0.id == id }?.markdownNotes, shots: entries))
            })
            failed = false
        } catch {
            pages = [:]
            failed = true
        }
    }
}
