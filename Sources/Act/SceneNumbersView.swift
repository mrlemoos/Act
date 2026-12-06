import ActCore
import SwiftUI

struct SceneNumbersView: View {
    @ObservedObject var document: FountainDocument
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRenumber = false
    @State private var error: String?
    @State private var unresolvedID = ""
    @State private var destinationID = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Scene numbers").font(.title2).bold()
            Text("Numbers stay fixed when scenes move or disappear. New scenes receive insertion labels. Click a number beside its heading to edit it.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Number scenes") { perform { try document.numberScenes() } }
                Button("Renumber all…") { confirmsRenumber = true }
                Spacer()
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(document.screenplay.scenes) { scene in
                        SceneNumberRow(scene: scene) { value in perform { try document.setSceneNumber(id: scene.id, number: value) } }
                    }
                }
            }.frame(minHeight: 180)
            if !document.sceneIdentities.unresolved.isEmpty {
                Divider()
                Text("Relink a missing scene").font(.headline)
                Text("Use this only when an external edit changed a scene’s identity. Existing shots stay linked to the missing identity until you choose its replacement.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Missing scene", selection: $unresolvedID) {
                    Text("Choose missing scene").tag("")
                    ForEach(document.sceneIdentities.unresolved) { record in Text(record.heading).tag(record.id) }
                }
                Picker("Current scene", selection: $destinationID) {
                    Text("Choose replacement").tag("")
                    ForEach(document.screenplay.scenes) { scene in Text(scene.numberedHeading).tag(scene.id) }
                }
                Button("Relink scene") {
                    perform { try document.relinkScene(id: unresolvedID, to: destinationID); unresolvedID = ""; destinationID = "" }
                }.disabled(unresolvedID.isEmpty || destinationID.isEmpty)
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 650, height: document.sceneIdentities.unresolved.isEmpty ? 520 : 730)
        .onAppear { perform { try document.prepareSceneNumberingReview() } }
        .confirmationDialog("Renumber every scene from 1?", isPresented: $confirmsRenumber) {
            Button("Renumber all", role: .destructive) { perform { try document.numberScenes(renumber: true) } }
        } message: { Text("Existing numbers and insertion labels will change. Planning links are preserved. You can undo this action.") }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); error = nil; document.sceneNumberingError = nil }
        catch { self.error = error.localizedDescription; document.sceneNumberingError = nil }
    }
}

private struct SceneNumberRow: View {
    let scene: FountainScene
    let apply: (String) -> Void
    @State private var draft: String

    init(scene: FountainScene, apply: @escaping (String) -> Void) {
        self.scene = scene; self.apply = apply
        _draft = State(initialValue: scene.number ?? "")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            TextField("Number", text: $draft).frame(width: 70).onSubmit { apply(draft) }
                .accessibilityLabel("Scene number for \(scene.heading)")
            Text(scene.heading).frame(maxWidth: .infinity, alignment: .leading)
            Button("Apply") { apply(draft) }.disabled(draft == scene.number)
        }.onChange(of: scene.number) { _, value in draft = value ?? "" }
    }
}
