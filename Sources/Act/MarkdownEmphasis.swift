import Foundation

enum MarkdownEmphasis {
    static func apply(_ marker: String, to text: inout String, selection: Range<String.Index>) -> Range<String.Index> {
        var range = selection
        let selected = String(text[range])
        let whitespace = selected.prefix(while: { $0.isWhitespace })
        let trailing = selected.dropFirst(whitespace.count).reversed().prefix(while: { $0.isWhitespace })
        range = text.index(range.lowerBound, offsetBy: whitespace.count)..<text.index(range.upperBound, offsetBy: -trailing.count)
        guard !text[range].contains(where: \.isNewline) else { return selection }

        let left = text[..<range.lowerBound].reversed().prefix(while: { $0 == "*" }).count
        let right = text[range.upperBound...].prefix(while: { $0 == "*" }).count
        var existingMark = ""
        if left == right, (1...3).contains(left) {
            existingMark = String(repeating: "*", count: left)
            range = text.index(range.lowerBound, offsetBy: -left)..<text.index(range.upperBound, offsetBy: right)
        }

        var content = String(text[range]).dropFirst(existingMark.count).dropLast(existingMark.count)
        if existingMark.isEmpty {
            let leading = content.prefix(while: { $0 == "*" }).count
            let ending = content.reversed().prefix(while: { $0 == "*" }).count
            if (1...3).contains(leading), leading == ending, content.count > leading + ending {
                existingMark = String(repeating: "*", count: leading)
                content = content.dropFirst(leading).dropLast(ending)
            }
        }

        let replacementMarker = existingMark == marker ? "" : marker
        let prose = marker.isEmpty ? String(content).replacingOccurrences(
            of: #"(?<![\*])(\*{1,3})([^*\n]+)\1(?!\*)"#,
            with: "$2",
            options: .regularExpression
        ) : String(content)
        let formatted = replacementMarker + prose + replacementMarker
        let startOffset = text.distance(from: text.startIndex, to: range.lowerBound)
        text.replaceSubrange(range, with: formatted)
        let start = text.index(text.startIndex, offsetBy: startOffset + replacementMarker.count)
        let end = text.index(start, offsetBy: prose.count)
        return start..<end
    }
}
