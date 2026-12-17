import Foundation
import JavaScriptCore

public enum ShotMarkdown {
    public static let contentTypeExtension = "shots.md"

    public static func data(for list: ShotListDocument) throws -> Data {
        guard let script = ActResources.bundle.url(forResource: "render", withExtension: "ts"),
              let context = JSContext() else { throw CocoaError(.fileReadUnknown) }
        let source = try String(contentsOf: script, encoding: .utf8)
        let json = String(decoding: try ShotListStore.data(for: list), as: UTF8.self)
        context.evaluateScript(source)
        guard let result = context.objectForKeyedSubscript("renderShotMarkdown")?.call(withArguments: [json]),
              context.exception == nil, result.isString, let markdown = result.toString() else {
            throw CocoaError(.fileWriteUnknown)
        }
        return Data(markdown.utf8)
    }
}
