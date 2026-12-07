import ActCore
import AppKit
import SwiftUI

enum CharacterColours {
    static func colour(_ index: Int) -> NSColor {
        let hue = (0.07 + Double(index) * 0.618033988749895).truncatingRemainder(dividingBy: 1)
        return NSColor(name: NSColor.Name("ActCharacter\(index)")) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(calibratedHue: hue, saturation: dark ? 0.56 : 0.75, brightness: dark ? 0.95 : 0.66, alpha: 1)
        }
    }
}

struct CharacterWorkspace: View {
    @ObservedObject var document: FountainDocument
    @ObservedObject private var model: CharacterWorkspaceModel
    @ObservedObject private var runtimeSetup = MLXRuntimeSetup.shared
    @State private var showingTools = false
    init(document: FountainDocument) { self.document = document; model = document.characterWorkspace }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(L10n.string("Characters", table: "Characters")).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button { showingTools = true } label: { Image(systemName: "slider.horizontal.3") }
                        .buttonStyle(.plain).help(L10n.string("Character tools", table: "Characters")).accessibilityLabel(L10n.string("Character tools", table: "Characters"))
                }.padding(20)
                if model.library.characters.isEmpty {
                    Text(L10n.string("Select a name in an action paragraph. Right-click to mark a character.", table: "Characters"))
                        .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 20)
                }
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(model.library.characters) { character in
                            Button { model.selectedID = character.id } label: {
                                HStack(spacing: 10) {
                                    Circle().fill(Color(nsColor: CharacterColours.colour(character.colourIndex))).frame(width: 8, height: 8)
                                    Text(character.name).font(.system(size: 13, weight: .medium)).lineLimit(2)
                                    Spacer()
                                    if character.needsReview { Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).help(L10n.string("Action text changed", table: "Characters")) }
                                }.padding(.horizontal, 12).padding(.vertical, 12)
                                    .background(model.selectedID == character.id ? Color.primary.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 5))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 8)
                }
            }.frame(width: 220).background(Color(nsColor: .windowBackgroundColor))
            Divider()
            if let character = model.selectedCharacter { detail(character) }
            else {
                VStack(spacing: 12) {
                    Text(L10n.string("A face for the character.", table: "Characters")).font(.system(size: 22, weight: .medium, design: .serif))
                    Text(L10n.string("Mark a name in your screenplay to start a reference sheet.", table: "Characters")).foregroundStyle(.secondary)
                    Button(L10n.string("Character tools…", table: "Characters")) { showingTools = true }.padding(.top, 8)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .sheet(isPresented: $showingTools) { tools }
        .alert(L10n.string("Character sheets", table: "Characters"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button(L10n.string("OK", table: "Characters")) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .onReceive(runtimeSetup.$executable) { executable in
            if let executable, model.mlxExecutable.map({ !FileManager.default.isExecutableFile(atPath: $0.path) }) ?? true {
                model.mlxExecutable = executable
            }
        }
        .onAppear { model.prepare(screenplayURL: document.fileURL, source: document.source) }
    }

    private func detail(_ character: CharacterReference) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(character.name).font(.system(size: 26, weight: .medium, design: .serif))
                        .foregroundStyle(Color(nsColor: CharacterColours.colour(character.colourIndex)))
                    Text(L10n.string("Character sheets", table: "Characters"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }.padding(24)
            GeometryReader { geometry in
                if geometry.size.width >= 900 {
                    HStack(alignment: .top, spacing: 0) {
                        ScrollView { sheetPreview(character).padding(24) }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        ScrollView { promptControls(character).padding(24) }
                            .frame(width: 350)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 28) {
                            sheetPreview(character)
                            promptControls(character)
                        }.padding(24)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                runtimeStatus
                if model.isBusy {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(model.status).font(.callout)
                        Spacer()
                        Button(L10n.string("Cancel", table: "Characters")) { model.cancel() }
                    }.accessibilityElement(children: .contain)
                } else if !model.status.isEmpty {
                    Text(model.status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                agentPicker
                Spacer(minLength: 12)
                generationButtons(character)
            }
            VStack(alignment: .leading, spacing: 12) {
                agentPicker
                generationButtons(character)
            }
        }
            }.padding(20).background(.bar)
        }
    }

    private func promptControls(_ character: CharacterReference) -> some View {
        VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L10n.string("Model sheet prompt", table: "Characters")).font(.callout).fontWeight(.medium)
                        Spacer()
                        Button(L10n.string("Use extracted details", table: "Characters")) { model.useExtractedDetails(id: character.id) }.font(.caption).disabled(model.isBusy)
                    }
                    PlainTextEditor(text: Binding(get: { model.library.characters.first { $0.id == character.id }?.prompt ?? "" },
                                                  set: { model.updatePrompt($0, id: character.id) }),
                                    font: .systemFont(ofSize: 14),
                                    accessibilityLabel: L10n.string("Model sheet prompt", table: "Characters"))
                        .padding(10).frame(minHeight: 200)
                        .background(.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.primary.opacity(0.12)))
                        .accessibilityLabel(L10n.string("Model sheet prompt", table: "Characters"))
                    Text(L10n.string("Edit appearance or describe a change. Generation starts only when you choose it.", table: "Characters"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            HStack {
                Button(L10n.string("Extract physical details", table: "Characters")) { model.extract(id: character.id) }
                    .disabled(model.isBusy || character.marks.contains(where: \.isDetached))
                Spacer()
                Button { showingTools = true } label: { Image(systemName: "slider.horizontal.3") }
                    .help(L10n.string("Character tools", table: "Characters"))
                    .accessibilityLabel(L10n.string("Character tools", table: "Characters"))
            }
                if character.needsReview {
                    Label(L10n.string("Action text changed. Review the marked paragraphs and re-extract when ready.", table: "Characters"), systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange)
                }
                if !character.contradictions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.string("Conflicting physical details", table: "Characters")).font(.callout).fontWeight(.medium)
                        ForEach(character.displayedContradictions(), id: \.self) { Text($0).font(.callout) }
                        Text(L10n.string("Resolve these choices in your prompt before generating.", table: "Characters")).font(.caption)
                    }.foregroundStyle(.orange)
                }
                DisclosureGroup(L10n.format("Marked action paragraphs · %d", character.marks.count, table: "Characters")) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(character.marks) { mark in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(mark.paragraph).font(.custom("Courier", size: 13)).textSelection(.enabled)
                                if mark.isDetached { Text(L10n.string("Name no longer linked. Mark it again in the screenplay, then remove this occurrence.", table: "Characters")).foregroundStyle(.orange) }
                                ForEach(Array(mark.traits.enumerated()), id: \.offset) { _, trait in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(PhysicalTrait.attributeTitle(trait.attribute)): \(trait.value)").font(.callout)
                                        Text(L10n.format("Source: %@", trait.evidence, table: "Characters")).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if mark.extractedParagraph != nil && mark.traits.isEmpty {
                                    Text(L10n.string("No explicit physical details found.", table: "Characters")).font(.caption).foregroundStyle(.secondary)
                                }
                                Button(L10n.string("Remove occurrence", table: "Characters")) { removeMark(mark.id, character: character.id) }
                                    .font(.caption).disabled(model.isBusy)
                            }
                        }
                    }.padding(.top, 12)
                }.font(.callout)
        }
    }

    private func sheetPreview(_ character: CharacterReference) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let version = character.activeVersion, let data = try? model.imageData(for: version), let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 520)
                    .accessibilityLabel(L10n.format("Active reference sheet for %@", character.name, table: "Characters"))
                HStack {
                    Text(version.agent.capitalized).font(.callout).fontWeight(.medium)
                    Spacer()
                    Button(L10n.string("Reveal image", table: "Characters")) {
                        if let directory = model.directory { NSWorkspace.shared.activateFileViewerSelecting([directory.appendingPathComponent(version.imageFile)]) }
                    }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(Array(character.versions.enumerated()), id: \.element.id) { index, version in
                            versionThumbnail(version, number: index + 1, character: character)
                        }
                    }.padding(3)
                }
                DisclosureGroup(L10n.string("Prompt used for this version", table: "Characters")) {
                    Text(version.prompt).font(.callout).textSelection(.enabled).padding(.top, 8)
                }.font(.caption).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "person.crop.rectangle.stack").font(.system(size: 40, weight: .ultraLight)).foregroundStyle(.secondary)
                    Text(L10n.string("A face for the character.", table: "Characters")).font(.title2).fontWeight(.medium)
                    Text(L10n.string("Edit appearance or describe a change. Generation starts only when you choose it.", table: "Characters"))
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(32).frame(maxWidth: .infinity, minHeight: 260)
                    .background(.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func versionThumbnail(_ version: CharacterSheetVersion, number: Int, character: CharacterReference) -> some View {
        Button {
            if let index = model.library.characters.firstIndex(where: { $0.id == character.id }) {
                model.library.characters[index].activeVersionID = version.id
            }
        } label: {
            VStack(spacing: 6) {
                Group {
                    if let data = try? model.imageData(for: version), let image = NSImage(data: data) {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else { Image(systemName: "photo").foregroundStyle(.secondary) }
                }.frame(width: 88, height: 64)
                Text("\(L10n.string("Version", table: "Characters")) \(number)").font(.caption)
            }.padding(8)
                .background(character.activeVersionID == version.id ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(character.activeVersionID == version.id ? Color.accentColor : .clear, lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
            .accessibilityLabel("\(L10n.string("Version", table: "Characters")) \(number), \(version.agent.capitalized)")
            .accessibilityAddTraits(character.activeVersionID == version.id ? .isSelected : [])
            .help(version.createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Locale(identifier: L10n.language))))
    }

    private var agentPicker: some View {
        Group {
            if model.availableAgents.isEmpty {
                Button(L10n.string("Connect an image agent…", table: "Characters")) { showingTools = true }
            } else {
                Picker(L10n.string("Agent", table: "Characters"), selection: $model.selectedAgent) {
                    ForEach(model.availableAgents, id: \.agent) { Text($0.agent.title).tag(Optional($0.agent)) }
                }.frame(maxWidth: 220).disabled(model.isBusy)
            }
        }
    }

    private func generationButtons(_ character: CharacterReference) -> some View {
        HStack(spacing: 12) {
            if character.activeVersion != nil {
                Button(L10n.string("Generate new sheet", table: "Characters")) { model.generate(id: character.id, iterate: false) }
                Button(L10n.string("Iterate on active sheet", table: "Characters")) { model.generate(id: character.id, iterate: true) }
                    .buttonStyle(.borderedProminent)
                    .help(L10n.string("Send the active image with this prompt", table: "Characters"))
            } else {
                Button(L10n.string("Generate new sheet", table: "Characters")) { model.generate(id: character.id, iterate: false) }
                    .buttonStyle(.borderedProminent)
            }
        }.fixedSize(horizontal: true, vertical: false)
            .disabled(model.isBusy || model.selectedConnection == nil || character.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func removeMark(_ id: UUID, character: UUID) {
        guard let index = model.library.characters.firstIndex(where: { $0.id == character }) else { return }
        model.library.characters[index].marks.removeAll { $0.id == id }
        model.save()
    }

    @ViewBuilder private var runtimeStatus: some View {
        if runtimeSetup.isInstalling {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(L10n.string("Installing local extraction runtime…", table: "Characters")).font(.callout)
                Spacer()
                Button(L10n.string("Cancel", table: "Characters")) { runtimeSetup.cancel() }
            }
        } else if let failure = runtimeSetup.failure {
            VStack(alignment: .leading, spacing: 8) {
                Text(failure).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                Button(L10n.string("Retry MLX setup", table: "Characters")) { runtimeSetup.install() }
            }
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L10n.string("Character tools", table: "Characters")).font(.title2).fontWeight(.semibold)
            Text(L10n.string("Physical details stay on your Mac. Image agents receive only prompts and reference images you approve.", table: "Characters"))
                .font(.callout).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.string("Local MLX extraction", table: "Characters")).font(.headline)
                HStack { Text(model.mlxExecutable?.lastPathComponent ?? L10n.string("MLX runtime not configured", table: "Characters")).lineLimit(1); Spacer(); Button(L10n.string("Choose runtime…", table: "Characters")) { model.chooseMLX(model: false) } }
                HStack { Text(model.mlxModel?.lastPathComponent ?? L10n.string("Downloaded MLX model not selected", table: "Characters")).lineLimit(1); Spacer(); Button(L10n.string("Choose model…", table: "Characters")) { model.chooseMLX(model: true) } }
                Text(L10n.string("Act installs the local runtime on first launch. Choose an existing MLX model folder to extract physical details.", table: "Characters"))
                    .font(.caption).foregroundStyle(.secondary)
                runtimeStatus
            }
            Divider()
            Text(L10n.string("Image agents", table: "Characters")).font(.headline)
            Text(L10n.string("Installed image agents are available immediately. Choose an agent and generate from the character prompt.", table: "Characters"))
                .font(.caption).foregroundStyle(.secondary)
            ForEach(CharacterImageAgent.allCases) { agent in
                HStack {
                    Text(agent.title).fontWeight(.medium)
                    Spacer()
                    Text(L10n.string(model.availableAgents.contains { $0.agent == agent } ? "Installed" : "Not installed", table: "Characters"))
                        .foregroundStyle(.secondary)
                }
            }
            if model.isBusy { HStack { ProgressView().controlSize(.small); Text(model.status).font(.caption); Spacer(); Button(L10n.string("Cancel", table: "Characters")) { model.cancel() } } }
            if let error = model.error { Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            HStack { Spacer(); Button(L10n.string("Done", table: "Characters")) { showingTools = false }.keyboardShortcut(.defaultAction) }
        }.padding(28).frame(width: 640)
    }
}
