import ActCore
import SwiftUI

struct ShotMarkdownReader: View {
    @ObservedObject var document: FountainDocument
    @ObservedObject var model: ShotWorkspaceModel
    let scenes: [FountainScene]
    let editing: Bool
    let openBlocking: (Shot) -> Void
    @State private var pages: [String: Page] = [:]
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var list: ShotListDocument { model.list }
    private var selection: String { model.selectedSceneID }

    private struct Page {
        let heading: String
        let shots: [Entry]
    }

    private struct Entry: Identifiable {
        let id: UUID
        let type: String
        var title: String
        var paragraph: String
    }

    private var navigation: [SceneAnchor] {
        list.anchors.filter { pages[$0.id] != nil }
    }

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
                            Button {
                                model.selectedSceneID = scene.id
                                reader.scrollTo(scene.id, anchor: .top)
                            } label: {
                                Text(page.map { inline($0.heading) } ?? AttributedString(scene.heading))
                                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(selection == scene.id ? Color.accentColor : Color.primary)
                                    .padding(.horizontal, 10).padding(.vertical, 8)
                                    .background(selection == scene.id ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(selection == scene.id ? .isSelected : [])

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
                                ForEach(page.shots) { entry in
                                    shotView(entry, sceneID: scene.id)
                                        .id(entry.id)
                                }
                            }
                        }
                        if failed {
                            Text("Could not render the shot list.").foregroundStyle(.secondary)
                        } else if navigation.isEmpty {
                            Text(L10n.string(scenes.isEmpty ? "Add a scene to your screenplay." : "No shots yet.", table: "Shots"))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .task(id: list) { refresh() }
    }

    private func binding<Value>(_ id: UUID, _ keyPath: WritableKeyPath<Shot, Value>, fallback: Value) -> Binding<Value> {
        Binding {
            model.list.shots.first { $0.id == id }?[keyPath: keyPath] ?? fallback
        } set: { value in
            guard !model.isGenerating, let index = model.list.shots.firstIndex(where: { $0.id == id }) else { return }
            model.list.shots[index][keyPath: keyPath] = value
        }
    }

    private func shotView(_ entry: Entry, sceneID: String) -> some View {
        let title = binding(entry.id, \.title, fallback: nil)
        let titleText = Binding(get: { title.wrappedValue ?? "" }, set: { title.wrappedValue = $0.isEmpty ? nil : $0 })

        return VStack(alignment: .leading, spacing: 10) {
            Divider()
            if editing {
                HStack {
                    TextField("Framing", text: binding(entry.id, \.framing, fallback: ""))
                    TextField("Camera movement", text: binding(entry.id, \.cameraMovement, fallback: ""))
                }.font(.system(.caption, design: .monospaced))
            } else {
                Text(inline(entry.type))
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHeading(.h2)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if editing {
                    TextField("Shot title", text: titleText)
                } else {
                    Text(inline(entry.title)).accessibilityHeading(.h3)
                }
                Button {
                    if let shot = list.shots.first(where: { $0.id == entry.id }) { openBlocking(shot) }
                } label: {
                    Image(systemName: "viewfinder")
                        .font(.body)
                }
                .buttonStyle(.borderless)
                .help("Open blocking plan for this shot")
                .accessibilityLabel("Open blocking plan for this shot")
                .disabled(model.isGenerating || !scenes.contains { $0.id == sceneID })
            }
            .font(.system(size: 26, weight: .semibold, design: .serif))

            if editing {
                TextField("What the shot shows", text: binding(entry.id, \.action, fallback: ""), axis: .vertical)
                    .lineLimit(3...12)
                TextField("What the shot should make the viewer feel", text: binding(entry.id, \.rationale, fallback: ""), axis: .vertical)
                    .lineLimit(2...8)
                if scenes.contains(where: { $0.id == sceneID }) {
                    StoryboardImageStrip(document: document, shotID: entry.id)
                }
            } else if !entry.paragraph.isEmpty {
                Text(inline(entry.paragraph))
                    .font(.system(size: 17, design: .serif))
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 8)
        .contextMenu {
            if editing {
                Button(L10n.string("Delete shot", table: "Shots"), role: .destructive) { model.removeShot(entry.id) }
            }
        }
    }

    private func inline(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
    }

    private func refresh() {
        do {
            let markdown = String(decoding: try ShotMarkdown.data(for: list), as: UTF8.self)
            let shotsByScene = Dictionary(grouping: list.shots, by: \.sceneID)
            let sceneIDs = list.anchors.map(\.id).filter { shotsByScene[$0] != nil }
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
                        entries[entries.count - 1].paragraph = text
                    }
                }
                return (id, Page(heading: blocks.first ?? "", shots: entries))
            })
            failed = false
        } catch {
            pages = [:]
            failed = true
        }
    }
}
