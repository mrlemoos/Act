import ActCore
import SwiftUI

struct ContextWorkspace: View {
    @ObservedObject var document: FountainDocument
    @State private var error: String?

    private var hasChanges: Bool { document.contextDraft != nil && document.contextDraft != document.contextDraftBaseline }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.string("Shared context", table: "Writing")).font(.title2).fontWeight(.semibold)
            Text(L10n.string("Creative direction for character images, storyboards, shot planning and blocking.", table: "Writing"))
                .foregroundStyle(.secondary)
            TextEditor(text: Binding(get: { document.contextDraft ?? "" }, set: { document.contextDraft = $0 }))
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.primary.opacity(0.12)))
                .accessibilityLabel(L10n.string("Shared context", table: "Writing"))
                .frame(minHeight: 220)
            Text(L10n.string("Write Markdown. Applied changes are saved in the screenplay and support Undo.", table: "Writing"))
                .font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Button(L10n.string("Reload context", table: "Writing")) { reload() }
                Spacer()
                Button(L10n.string("Apply context", table: "Writing")) {
                    do {
                        try document.setSharedContext(document.contextDraft ?? "", expected: document.contextDraftBaseline)
                        reload()
                    } catch { self.error = error.localizedDescription }
                }.disabled(!hasChanges)
            }
        }
        .padding(32).frame(maxWidth: 880).frame(maxWidth: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { if !hasChanges { reload() } }
        .onChange(of: document.source) { _, _ in if !hasChanges { reload() } }
    }

    private func reload() {
        do {
            let context = try FountainContext(source: document.source)
            document.contextDraft = context.markdown
            document.contextDraftBaseline = context.markdown
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}
