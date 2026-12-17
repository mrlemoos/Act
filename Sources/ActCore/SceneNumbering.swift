import Foundation

public enum SceneNumberingError: LocalizedError {
    case invalidLabel(String), duplicateLabel(String), noSpace, missingScene, invalidIdentityFile

    public var errorDescription: String? {
        switch self {
        case .invalidLabel(let label): "Unsupported scene number ‘\(label)’. Use 12, 12A or 0A, without leading zeros."
        case .duplicateLabel(let label): "Scene number \(label) is already in use. Edit it or confirm Renumber all."
        case .noSpace: "No automatic label fits between these scenes. Edit a neighbouring number or use Renumber all."
        case .missingScene: "The scene has changed. Select it again before editing its number."
        case .invalidIdentityFile: "Scene identities could not be read. Restore the .scenes.json sidecar before numbering."
        }
    }
}

public struct SceneNumberEdit: Sendable {
    public let range: NSRange
    public let text: String
}

public struct SceneNumberingPlan: Sendable {
    public let source: String
    /// Ordered from the end of the source so each range remains valid when applied.
    public let edits: [SceneNumberEdit]
}

public enum SceneNumbering {
    public static func label(_ value: String) throws -> String {
        let value = value.trimmingCharacters(in: .whitespaces).uppercased()
        guard value.range(of: #"^(?:[1-9][0-9]*[A-Z]*|0[A-Z]+)$"#, options: .regularExpression) != nil,
              let root = Int(value.prefix(while: { $0.isNumber })), root < Int.max else {
            throw SceneNumberingError.invalidLabel(value)
        }
        return value
    }

    public static func validate(_ labels: [String?]) throws {
        var used = Set<String>()
        for value in labels.compactMap({ $0 }) {
            let normalised = try label(value)
            guard normalised == value else { throw SceneNumberingError.invalidLabel(value) }
            guard used.insert(value).inserted else { throw SceneNumberingError.duplicateLabel(value) }
        }
    }

    public static func number(_ source: String, renumber: Bool = false) throws -> SceneNumberingPlan {
        let screenplay = FountainParser.parse(source)
        var labels = screenplay.scenes.map(\.number)
        if renumber || labels.allSatisfy({ $0 == nil }) {
            labels = labels.indices.map { String($0 + 1) }
        } else {
            try validate(labels)
            for index in labels.indices where labels[index] == nil {
                let previous = index > 0 ? labels[index - 1] : nil
                let next = labels.dropFirst(index + 1).compactMap { $0 }.first
                let candidate = try insertion(after: previous, before: next)
                guard !labels.contains(candidate) else { throw SceneNumberingError.duplicateLabel(candidate) }
                labels[index] = candidate
            }
        }
        return plan(source, screenplay: screenplay, labels: labels)
    }

    public static func edit(_ source: String, sceneIndex: Int, number: String) throws -> SceneNumberingPlan {
        let screenplay = FountainParser.parse(source)
        guard screenplay.scenes.indices.contains(sceneIndex) else { throw SceneNumberingError.missingScene }
        var labels = screenplay.scenes.map(\.number)
        labels[sceneIndex] = try label(number)
        // Existing unsupported labels are left for explicit repair; duplicate target labels are never accepted.
        let others = labels.enumerated().filter { $0.offset != sceneIndex }.compactMap { $0.element?.uppercased() }
        guard !others.contains(labels[sceneIndex]!) else { throw SceneNumberingError.duplicateLabel(labels[sceneIndex]!) }
        return plan(source, screenplay: screenplay, labels: labels)
    }

    public static func insertion(after previousValue: String?, before nextValue: String?) throws -> String {
        guard let previousValue else {
            guard let nextValue else { return "1" }
            return try available("0A", before: nextValue)
        }
        let previous = try label(previousValue)
        let digits = String(previous.prefix(while: { $0.isNumber }))
        let root = Int(digits)!
        guard let nextValue else { return String(root + 1) }
        let next = try label(nextValue)
        let suffix = String(previous.dropFirst(digits.count))
        var candidate = digits + "A"
        if let last = suffix.utf8.last, last < 90 {
            candidate = digits + suffix.dropLast() + String(UnicodeScalar(Int(last) + 1)!)
        } else if !suffix.isEmpty { candidate = previous + "A" }
        if !less(candidate, next) { candidate = previous + "A" }
        return try available(candidate, before: next)
    }

    private static func available(_ candidate: String, before next: String) throws -> String {
        guard less(candidate, next) else { throw SceneNumberingError.noSpace }
        return candidate
    }

    private static func less(_ a: String, _ b: String) -> Bool {
        let ad = a.prefix(while: { $0.isNumber }), bd = b.prefix(while: { $0.isNumber })
        guard let ai = Int(ad), let bi = Int(bd) else { return false }
        return ai == bi ? a.dropFirst(ad.count).lexicographicallyPrecedes(b.dropFirst(bd.count)) : ai < bi
    }

    private static func plan(_ source: String, screenplay: FountainScreenplay, labels: [String?]) -> SceneNumberingPlan {
        let headings = screenplay.elements.filter { $0.kind == .sceneHeading }
        let edits = headings.enumerated().compactMap { index, heading -> SceneNumberEdit? in
            guard let number = labels[index], number != screenplay.scenes[index].number else { return nil }
            if let range = numberRange(in: heading.text) {
                return SceneNumberEdit(range: NSRange(location: heading.range.location + range.location, length: range.length), text: "#\(number)#")
            }
            let visible = maskedComments(in: heading.text).trimmingCharacters(in: .whitespaces)
            let mask = maskedComments(in: heading.text) as NSString
            let end = mask.range(of: visible, options: .backwards)
            return SceneNumberEdit(range: NSRange(location: heading.range.location + NSMaxRange(end), length: 0), text: " #\(number)#")
        }.reversed()
        var result = source
        for edit in edits { result = (result as NSString).replacingCharacters(in: edit.range, with: edit.text) }
        return SceneNumberingPlan(source: result, edits: Array(edits))
    }

    /// Number-only changes have the same canonical scene text. Other content is kept literal.
    public static func canonical(_ scene: FountainScene) -> String {
        let ns = scene.text as NSString
        let first = ns.lineRange(for: NSRange(location: 0, length: 0))
        let heading = ns.substring(with: first)
        var prefix = heading.trimmingCharacters(in: .newlines)
        if var range = numberRange(in: prefix) {
            let text = prefix as NSString
            if range.location > 0, text.character(at: range.location - 1) == 32 { range.location -= 1; range.length += 1 }
            prefix = text.replacingCharacters(in: range, with: "")
        }
        prefix = prefix.trimmingCharacters(in: .whitespaces)
        let newline = heading.hasSuffix("\r\n") ? "\r\n" : heading.hasSuffix("\n") ? "\n" : heading.hasSuffix("\r") ? "\r" : ""
        return prefix + newline + ns.substring(from: NSMaxRange(first))
    }

    public static func numberRange(in heading: String) -> NSRange? {
        let masked = maskedComments(in: heading)
        let trimmed = masked.trimmingCharacters(in: .whitespacesAndNewlines)
        // The parser recognises an empty suffix as an existing, invalid label. Explicit repair replaces it too.
        let suffix: String
        if trimmed.hasSuffix("##") { suffix = "##" }
        else if let value = FountainParser.trailingSceneNumberSuffix(in: trimmed) { suffix = value }
        else { return nil }
        let range = (masked as NSString).range(of: suffix, options: .backwards)
        return range.location == NSNotFound ? nil : range
    }

    /// Retain UTF-16 offsets while excluding comments from numbering syntax.
    private static func maskedComments(in line: String) -> String {
        let raw = Array(line.utf16)
        var result = raw, end: [UInt16]?, index = 0
        while index < raw.count {
            if let delimiter = end {
                if index + 1 < raw.count, raw[index] == delimiter[0], raw[index + 1] == delimiter[1] {
                    result[index] = 32; result[index + 1] = 32; end = nil; index += 2
                } else { result[index] = 32; index += 1 }
            } else if index + 1 < raw.count, (raw[index] == 47 && raw[index + 1] == 42) || (raw[index] == 91 && raw[index + 1] == 91) {
                end = raw[index] == 47 ? [42, 47] : [93, 93]
                result[index] = 32; result[index + 1] = 32; index += 2
            } else { index += 1 }
        }
        return String(decoding: result, as: UTF16.self)
    }
}

public struct SceneIdentityRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var heading: String
    public var fingerprint: String
    /// Full-text fingerprints differing only in number. They migrate closed shot lists without accepting stale content.
    public var numberingFingerprints: [String] = []
}

/// Mutable numbers never define identity once a screenplay has an identity sidecar.
public struct SceneIdentityDocument: Codable, Equatable, Sendable {
    public var version = 1
    public var numberingEnabled = false
    public var records: [SceneIdentityRecord] = []
    public var activeIDs: [String] = []
    public var sourceFingerprint = ""

    public init() {}

    public static func url(for screenplay: URL) -> URL { screenplay.deletingPathExtension().appendingPathExtension("scenes.json") }

    public static func decode(_ data: Data) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        guard value.version == 1, Set(value.records.map(\.id)).count == value.records.count,
              Set(value.activeIDs).count == value.activeIDs.count,
              value.activeIDs.allSatisfy({ id in value.records.contains { $0.id == id } }) else { throw SceneNumberingError.invalidIdentityFile }
        return value
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public var unresolved: [SceneIdentityRecord] { records.filter { !activeIDs.contains($0.id) } }

    /// Exact unique text and then unique headings are safe across external edits. Ambiguity stays unresolved.
    public mutating func resolve(_ screenplay: FountainScreenplay, previous: FountainScreenplay? = nil) -> FountainScreenplay {
        if sourceFingerprint == SceneAnchor.digest(screenplay.source), activeIDs.count == screenplay.scenes.count { return applying(to: screenplay) }
        let scenes = screenplay.scenes
        let previouslyActive = Set(activeIDs)
        let fingerprints = scenes.map { SceneAnchor.digest(SceneNumbering.canonical($0)) }
        var ids: [String?] = Array(repeating: nil, count: scenes.count)
        var used = Set<String>()
        func assign(_ index: Int, _ id: String) {
            guard !used.contains(id) else { return }
            ids[index] = id; used.insert(id)
        }
        let firstUse = records.isEmpty
        for index in scenes.indices {
            let candidates = records.filter { $0.fingerprint == fingerprints[index] && !used.contains($0.id) }
            if candidates.count == 1, fingerprints.filter({ $0 == fingerprints[index] }).count == 1 { assign(index, candidates[0].id) }
        }
        // Live editing has a known old source. Unchanged heading starts outside the edit remain exact anchors,
        // including repeated headings. Never use position to infer identity after reopening an external edit.
        if let previous {
            let old = Array(previous.source.utf16), new = Array(screenplay.source.utf16)
            var prefix = 0, suffix = 0
            while prefix < min(old.count, new.count), old[prefix] == new[prefix] { prefix += 1 }
            while suffix < min(old.count, new.count) - prefix, old[old.count - 1 - suffix] == new[new.count - 1 - suffix] { suffix += 1 }
            let oldEnd = old.count - suffix, delta = new.count - old.count
            for scene in previous.scenes where !used.contains(scene.id) {
                let expected: Int?
                if scene.range.location < prefix { expected = scene.range.location }
                else if scene.range.location >= oldEnd { expected = scene.range.location + delta }
                else { expected = nil }
                if let expected, let index = scenes.indices.first(where: { ids[$0] == nil && scenes[$0].range.location == expected }) { assign(index, scene.id) }
            }
        }
        for index in scenes.indices where ids[index] == nil {
            let candidates = records.filter { previouslyActive.contains($0.id) && $0.heading == scenes[index].heading && !used.contains($0.id) }
            if candidates.count == 1, scenes.filter({ $0.heading == scenes[index].heading }).count == 1 { assign(index, candidates[0].id) }
        }
        for index in scenes.indices {
            if ids[index] == nil {
                let legacy = scenes[index].id
                assign(index, firstUse && !used.contains(legacy) ? legacy : UUID().uuidString)
            }
            var record = SceneIdentityRecord(id: ids[index]!, heading: scenes[index].heading, fingerprint: fingerprints[index],
                                             numberingFingerprints: [SceneAnchor.digest(scenes[index].text)])
            if let existing = records.firstIndex(where: { $0.id == record.id }) {
                if records[existing].fingerprint == record.fingerprint {
                    record.numberingFingerprints = Array(Set(record.numberingFingerprints + records[existing].numberingFingerprints)).sorted()
                }
                records[existing] = record
            }
            else { records.append(record) }
        }
        activeIDs = ids.map { $0! }
        sourceFingerprint = SceneAnchor.digest(screenplay.source)
        return applying(to: screenplay)
    }

    public func applying(to screenplay: FountainScreenplay) -> FountainScreenplay {
        guard screenplay.scenes.count == activeIDs.count else { return screenplay }
        let scenes = screenplay.scenes.enumerated().map { index, scene in
            FountainScene(id: activeIDs[index], heading: scene.heading, text: scene.text, range: scene.range, number: scene.number)
        }
        return FountainScreenplay(source: screenplay.source, elements: screenplay.elements, scenes: scenes)
    }

    /// A numbering transaction knows the exact scene correspondence, even for identical repeated scenes.
    public mutating func observeNumbering(_ screenplay: FountainScreenplay) -> FountainScreenplay {
        guard activeIDs.count == screenplay.scenes.count else { return screenplay }
        for (index, scene) in screenplay.scenes.enumerated() {
            guard let recordIndex = records.firstIndex(where: { $0.id == activeIDs[index] }) else { continue }
            let fingerprint = SceneAnchor.digest(scene.text)
            if !records[recordIndex].numberingFingerprints.contains(fingerprint) { records[recordIndex].numberingFingerprints.append(fingerprint) }
            records[recordIndex].heading = scene.heading
            records[recordIndex].fingerprint = SceneAnchor.digest(SceneNumbering.canonical(scene))
        }
        sourceFingerprint = SceneAnchor.digest(screenplay.source)
        return applying(to: screenplay)
    }

    public func reconciling(_ list: ShotListDocument, screenplay: FountainScreenplay) -> ShotListDocument {
        var result = list
        for index in result.anchors.indices {
            let anchor = result.anchors[index]
            guard let record = records.first(where: { $0.id == anchor.id }),
                  let scene = screenplay.scenes.first(where: { $0.id == anchor.id }),
                  record.fingerprint == SceneAnchor.digest(SceneNumbering.canonical(scene)),
                  record.numberingFingerprints.contains(anchor.fingerprint) else { continue }
            var updated = SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text)
            updated.markdownNotes = anchor.markdownNotes
            result.anchors[index] = updated
        }
        return result
    }

    public mutating func relink(id: String, sceneIndex: Int, screenplay: FountainScreenplay) throws {
        guard activeIDs.indices.contains(sceneIndex), records.contains(where: { $0.id == id }), !activeIDs.contains(id) else { throw SceneNumberingError.missingScene }
        activeIDs[sceneIndex] = id
        let scene = screenplay.scenes[sceneIndex]
        let index = records.firstIndex { $0.id == id }!
        records[index].heading = scene.heading
        records[index].fingerprint = SceneAnchor.digest(SceneNumbering.canonical(scene))
        records[index].numberingFingerprints = [SceneAnchor.digest(scene.text)]
    }

    public mutating func registerMissingAnchors(_ anchors: [SceneAnchor]) -> Bool {
        var added = false
        for anchor in anchors where !records.contains(where: { $0.id == anchor.id }) {
            records.append(SceneIdentityRecord(id: anchor.id, heading: anchor.heading, fingerprint: ""))
            added = true
        }
        return added
    }
}
