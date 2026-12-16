import ActCore
import SwiftUI

struct ShotMarkdownReader: View {
    let list: ShotListDocument
    let scenes: [FountainScene]
    @Binding var selection: String
    @State private var pages: [String: Page] = [:]
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Page {
        let heading: String
        let shots: [Entry]
    }

    private struct Entry: Identifiable {
        let id: Int
        let type: String
        var title: String
        var paragraph: String
    }

    private var navigation: [SceneAnchor] {
        let current = scenes.map { SceneAnchor(id: $0.id, heading: $0.heading, text: "") }
        return current + list.anchors.filter { anchor in !current.contains { $0.id == anchor.id } && pages[anchor.id] != nil }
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
                                selection = scene.id
                                reader.scrollTo("scene", anchor: .top)
                            } label: {
                                Text(page.map { inline($0.heading) } ?? AttributedString(scene.heading))
                                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(selection == scene.id ? Color.accentColor : Color.primary)
                                    .padding(.horizontal, 10).padding(.vertical, 8)
                                    .background(selection == scene.id ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(selection == scene.id ? .isSelected : [])

                            if selection == scene.id, let page {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(page.shots) { shot in
                                        Button {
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
                                .overlay(alignment: .leading) { Divider() }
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
                    VStack(alignment: .leading, spacing: 0) {
                        if let heading = pages[selection]?.heading ?? navigation.first(where: { $0.id == selection })?.heading {
                            Text(pages[selection] == nil ? AttributedString(heading) : inline(heading))
                                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityHeading(.h1)
                                .padding(.bottom, 22)
                        }
                        if let page = pages[selection] {
                            ForEach(page.shots) { shot in
                                VStack(alignment: .leading, spacing: 10) {
                                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1).padding(.bottom, 8)
                                    Text(inline(shot.type))
                                        .font(.system(.caption, design: .monospaced, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityHeading(.h2)
                                    Text(inline(shot.title))
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .accessibilityHeading(.h3)
                                    if !shot.paragraph.isEmpty {
                                        Text(inline(shot.paragraph))
                                            .font(.system(size: 17, design: .serif))
                                            .lineSpacing(6)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.bottom, 30)
                                .id(shot.id)
                            }
                        } else {
                            Text(failed ? "Could not render the shot list." : navigation.isEmpty ? L10n.string("Add a scene to your screenplay.", table: "Shots") : L10n.string("No shots yet.", table: "Shots"))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .top) { Color.clear.frame(height: 1).id("scene") }
                }
                .onChange(of: selection) { _, _ in reader.scrollTo("scene", anchor: .top) }
            }
        }
        .task(id: list) { refresh() }
    }

    private func inline(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
    }

    private func refresh() {
        do {
            let markdown = String(decoding: try ShotMarkdown.data(for: list), as: UTF8.self)
            let shotScenes = Set(list.shots.map(\.sceneID))
            let sceneIDs = list.anchors.map(\.id).filter { shotScenes.contains($0) }
            // The renderer escapes content so only structural headings start with a Markdown marker.
            let sections = ("\n" + markdown).components(separatedBy: "\n# ").dropFirst()
            pages = Dictionary(uniqueKeysWithValues: zip(sceneIDs, sections).map { id, section in
                let blocks = section.components(separatedBy: "\n\n")
                var entries: [Entry] = []
                for block in blocks.dropFirst() {
                    let text = block.trimmingCharacters(in: .newlines)
                    if text.hasPrefix("## ") {
                        entries.append(Entry(id: entries.count, type: String(text.dropFirst(3)), title: "", paragraph: ""))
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
