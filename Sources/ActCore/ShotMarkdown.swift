import Foundation
import JavaScriptCore

public enum ShotMarkdown {
    public static let contentTypeExtension = "shots.md"

    public static func data(for list: ShotListDocument) throws -> Data {
        Data(try render(list, editing: false).utf8)
    }

    public static func editingSource(for list: ShotListDocument, scenes: [SceneAnchor] = []) throws -> String {
        var document = list
        let saved = Dictionary(uniqueKeysWithValues: list.anchors.map { ($0.id, $0) })
        let currentIDs = Set(scenes.map(\.id))
        document.anchors = scenes.map { saved[$0.id] ?? $0 } + list.anchors.filter { !currentIDs.contains($0.id) }
        return try render(document, editing: true)
    }

    public struct SceneSection {
        public let sceneID: String
        public let heading: Range<String.Index>
        public let body: Range<String.Index>
    }

    public static func sceneSection(in source: String, selection: Range<String.Index>, scenes: [SceneAnchor]) -> SceneSection? {
        let pattern = #"(?m)^#[ \t]+([^\r\n]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let headings = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
            .compactMap { Range($0.range, in: source) }
        guard let index = headings.lastIndex(where: { $0.lowerBound <= selection.lowerBound }) else { return nil }
        let heading = headings[index]
        let end = headings.dropFirst(index + 1).first?.lowerBound ?? source.endIndex
        guard selection.upperBound <= end else { return nil }
        let text = source[heading].dropFirst().trimmingCharacters(in: .whitespaces)
        let sceneID: String?
        if let marker = text.range(of: " <!-- act-scene:", options: .backwards), text.hasSuffix(" -->") {
            sceneID = text[marker.upperBound...].dropLast(4).removingPercentEncoding
        } else {
            let matching = scenes.filter { $0.heading == text }
            sceneID = matching.count == 1 ? matching.first?.id : nil
        }
        guard let sceneID, scenes.contains(where: { $0.id == sceneID }) else { return nil }
        return SceneSection(sceneID: sceneID, heading: heading, body: heading.upperBound..<end)
    }

    public static func replacingSceneBody(in source: String, section: SceneSection, with list: ShotListDocument) throws -> String {
        var isolated = list
        isolated.anchors.removeAll { $0.id != section.sceneID }
        isolated.shots.removeAll { $0.sceneID != section.sceneID }
        let generated = try editingSource(for: isolated)
        let body = generated.drop(while: { !$0.isNewline }).trimmingCharacters(in: .newlines)
        var updated = source
        let suffix = section.body.upperBound == source.endIndex ? "\n" : "\n\n"
        updated.replaceSubrange(section.body, with: "\n\n" + body + suffix)
        return updated
    }

    public static func applying(_ source: String, to list: ShotListDocument, scenes: [SceneAnchor]) throws -> ShotListDocument {
        struct Result: Decodable {
            let document: ShotListDocument?
            let error: String?
        }
        let count = source.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("## ") }.count
        let encoder = JSONEncoder()
        let result = try evaluate("applyShotMarkdown", arguments: [
            source,
            String(decoding: try ShotListStore.data(for: list), as: UTF8.self),
            String(decoding: try encoder.encode(scenes), as: UTF8.self),
            String(decoding: try encoder.encode((0..<count).map { _ in UUID() }), as: UTF8.self)
        ])
        let parsed = try JSONDecoder().decode(Result.self, from: Data(result.utf8))
        guard let document = parsed.document else { throw EditorError(message: parsed.error ?? "Could not read the shot list.") }
        _ = try ShotListStore.data(for: document)
        return document
    }

    private struct EditorError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func render(_ list: ShotListDocument, editing: Bool) throws -> String {
        let json = String(decoding: try ShotListStore.data(for: list), as: UTF8.self)
        return try evaluate("renderShotMarkdown", arguments: [json, editing])
    }

    private static func evaluate(_ function: String, arguments: [Any]) throws -> String {
        guard let script = ActResources.bundle.url(forResource: "render", withExtension: "ts"),
              let context = JSContext() else { throw CocoaError(.fileReadUnknown) }
        let source = try String(contentsOf: script, encoding: .utf8)
        context.evaluateScript(source)
        guard let result = context.objectForKeyedSubscript(function)?.call(withArguments: arguments),
              context.exception == nil, result.isString, let markdown = result.toString() else {
            throw CocoaError(.fileWriteUnknown)
        }
        return markdown
    }
}
