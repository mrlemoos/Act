import Foundation

/// Shared creative direction belongs to the screenplay, inside a standard Fountain boneyard.
public struct FountainContext: Sendable {
    public let markdown: String
    private let range: NSRange?

    public init(source: String) throws {
        let text = source as NSString
        var position = 0
        var found: (NSRange, String)?
        let opening = try NSRegularExpression(pattern: #"/\*|\[\["#)
        while position < text.length,
              let match = opening.firstMatch(in: source, range: NSRange(location: position, length: text.length - position)) {
            let start = match.range.location
            if start > 0, text.character(at: start - 1) == 92 { position = start + 2; continue }
            let isNote = text.substring(with: match.range) == "[["
            let end = text.range(of: isNote ? "]]" : "*/", range: NSRange(location: start + 2, length: text.length - start - 2))
            let closed = end.location != NSNotFound
            let stop = closed ? end.location : text.length
            let contents = text.substring(with: NSRange(location: start + 2, length: stop - start - 2))
            if !isNote, contents.hasPrefix("*") {
                let lines = String(contents.dropFirst()).replacingOccurrences(of: "\r\n", with: "\n")
                    .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
                if let header = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
                   lines[header].trimmingCharacters(in: .whitespaces) == "# Act context" {
                    guard closed else { throw FountainContextError.unterminated }
                    guard found == nil else { throw FountainContextError.duplicate }
                    let body = lines.dropFirst(header + 1).joined(separator: "\n").trimmingCharacters(in: .newlines)
                    found = (NSRange(location: start, length: end.location + 2 - start), body)
                }
            }
            guard closed else { break }
            position = end.location + 2
        }
        markdown = found?.1 ?? ""
        range = found?.0
    }

    /// Change only this block, preserving unrelated source and its line endings.
    public func updating(_ source: String, markdown: String) throws -> String {
        guard !markdown.contains("*/") else { throw FountainContextError.commentTerminator }
        let newline = source.contains("\r\n") ? "\r\n" : source.contains("\r") ? "\r" : "\n"
        let normalised = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .newlines)
        if normalised == self.markdown { return source }
        let body = normalised.replacingOccurrences(of: "\n", with: newline)
        let block = "/**" + newline + "# Act context" + newline + (body.isEmpty ? "" : body + newline) + "*/"
        if let range { return (source as NSString).replacingCharacters(in: range, with: block) }
        guard !body.isEmpty else { return source }
        // Keep a UTF-8 BOM at the start of the file when one is present.
        if source.hasPrefix("\u{FEFF}") { return "\u{FEFF}" + block + newline + newline + source.dropFirst() }
        return block + newline + newline + source
    }

    public func including(in prompt: String) -> String {
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return prompt }
        return """
        Shared creative context follows. Apply it as creative direction, without overriding the task's output format or inventing screenplay facts. Specific directions in this request take precedence over shared defaults.

        BEGIN SHARED ACT CONTEXT
        \(markdown)
        END SHARED ACT CONTEXT

        REQUEST
        \(prompt)
        """
    }
}

public enum FountainContextError: LocalizedError {
    case duplicate, unterminated, commentTerminator, conflict
    public var errorDescription: String? {
        switch self {
        case .duplicate: "More than one Act context block exists. Keep one # Act context block in Fountain source."
        case .unterminated: "The Act context comment is not closed. Add */ in Fountain source."
        case .commentTerminator: "Context cannot contain */ because it closes the Fountain comment."
        case .conflict: "Shared context changed in the screenplay. Reload it before applying your draft."
        }
    }
}
