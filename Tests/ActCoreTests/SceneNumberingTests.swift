import Foundation
import Testing
@testable import ActCore

struct SceneNumberingTests {
    @Test func initialNumberingPreservesUnicodeAndLineEndings() throws {
        let source = "Title: Film\r\n\r\n.INT. CAFÉ - DAY\r\n\r\nÉva waits. 🎬\r\n\r\nEXT. ROAD - NIGHT\r\n\r\nRain.\r\n"
        let plan = try SceneNumbering.number(source)
        #expect(plan.source == source.replacingOccurrences(of: "CAFÉ - DAY", with: "CAFÉ - DAY #1#").replacingOccurrences(of: "ROAD - NIGHT", with: "ROAD - NIGHT #2#"))
        #expect(plan.edits.count == 2)
        let scenes = FountainParser.parse(plan.source).scenes
        #expect(scenes.map(\.number) == ["1", "2"])
        #expect(scenes[0].heading == "INT. CAFÉ - DAY")
        #expect(scenes[0].numberedHeading == "1  INT. CAFÉ - DAY")
    }

    @Test func insertionDefaults() throws {
        let cases: [(String?, String?, String)] = [(nil, "1", "0A"), ("12", "13", "12A"), ("12A", "13", "12B"), ("12A", "12B", "12AA"), ("12B", nil, "13")]
        for values in cases { #expect(try SceneNumbering.insertion(after: values.0, before: values.1) == values.2) }
    }

    @Test func existingNumbersArePreservedAndRenumberRequiresSeparateOperation() throws {
        let source = "INT. A - DAY #12#\n\nOne.\n\nINT. B - DAY\n\nTwo.\n\nEXT. C - NIGHT #13#\n\nThree.\n"
        let numbered = try SceneNumbering.number(source).source
        #expect(FountainParser.parse(numbered).scenes.map(\.number) == ["12", "12A", "13"])
        #expect(try SceneNumbering.number(numbered).edits.isEmpty)
        #expect(try FountainParser.parse(SceneNumbering.number(numbered, renumber: true).source).scenes.map(\.number) == ["1", "2", "3"])
    }

    @Test(arguments: ["01", "00A", "0", "-1", "12 A", "A12", "12.1", "", "9999999999999999999999999"])
    func invalidEditedNumbersAreRejected(value: String) {
        #expect(throws: (any Error).self) { try SceneNumbering.label(value) }
    }

    @Test func normalisationDuplicateAndRepair() throws {
        #expect(try SceneNumbering.label("12aa") == "12AA")
        let duplicate = "INT. A - DAY #1#\n\nOne.\n\nEXT. B - NIGHT #1#\n\nTwo.\n"
        #expect(throws: (any Error).self) { try SceneNumbering.number(duplicate) }
        #expect(try FountainParser.parse(SceneNumbering.number(duplicate, renumber: true).source).scenes.map(\.number) == ["1", "2"])
        #expect(throws: (any Error).self) { try SceneNumbering.edit(duplicate, sceneIndex: 1, number: "1") }
        let unsupported = duplicate.replacingOccurrences(of: "#1#", with: "#A#")
        #expect(throws: (any Error).self) { try SceneNumbering.number(unsupported) }
        #expect(try SceneNumbering.number(unsupported, renumber: true).edits.count == 2)
        let empty = "INT. ROOM - DAY ##\n\nWait.\n"
        #expect(throws: (any Error).self) { try SceneNumbering.number(empty) }
        #expect(try SceneNumbering.number(empty, renumber: true).source == "INT. ROOM - DAY #1#\n\nWait.\n")
    }

    @Test func canonicalSceneTextOmitsOnlyNumberSuffix() throws {
        let source = "INT. CAFÉ - DAY\r\n\r\nA *bold* word.\r\n"
        let old = try #require(FountainParser.parse(source).scenes.first)
        let new = try #require(FountainParser.parse(SceneNumbering.number(source).source).scenes.first)
        #expect(SceneNumbering.canonical(old) == SceneNumbering.canonical(new))
        #expect(SceneNumbering.canonical(new).contains("A *bold* word."))
    }

    @Test func numberingPreservesHeadingCommentsAndTrailingSpaces() throws {
        let source = ".INT. CAFÉ - DAY [[#99# is a note]]  \r\n\r\nÉva waits.\r\n"
        let numbered = try SceneNumbering.number(source).source
        #expect(numbered == source.replacingOccurrences(of: "DAY [[", with: "DAY #1# [["))
        let before = try #require(FountainParser.parse(source).scenes.first)
        let after = try #require(FountainParser.parse(numbered).scenes.first)
        #expect(SceneNumbering.canonical(before) == SceneNumbering.canonical(after))
        let edited = try SceneNumbering.edit(numbered, sceneIndex: 0, number: "12A").source
        #expect(edited.contains("DAY #12A# [[#99# is a note]]  \r\n"))
    }

    @Test func identitySurvivesNumberingRenamingAndReopen() throws {
        let source = "INT. ROOM - DAY\n\nUno waits.\n"
        var identities = SceneIdentityDocument()
        let original = identities.resolve(FountainParser.parse(source))
        identities.numberingEnabled = true
        let numbered = identities.observeNumbering(FountainParser.parse(try SceneNumbering.number(source).source))
        #expect(numbered.scenes.map(\.id) == original.scenes.map(\.id))
        let renamedSource = numbered.source.replacingOccurrences(of: "ROOM", with: "KITCHEN")
        let renamed = identities.resolve(FountainParser.parse(renamedSource), previous: numbered)
        #expect(renamed.scenes[0].id == original.scenes[0].id)
        var reopened = try SceneIdentityDocument.decode(identities.data())
        #expect(reopened.resolve(FountainParser.parse(renamedSource)).scenes[0].id == original.scenes[0].id)
    }

    @Test func repeatedIdenticalScenesKeepIDsOnUnchangedReopenAndExplicitNumbering() throws {
        let source = "INT. ROOM - DAY\n\nWait.\n\nINT. ROOM - DAY\n\nWait.\n\n"
        var identities = SceneIdentityDocument()
        let original = identities.resolve(FountainParser.parse(source))
        let numbered = identities.observeNumbering(FountainParser.parse(try SceneNumbering.number(source).source))
        #expect(numbered.scenes.map(\.id) == original.scenes.map(\.id))
        var reopened = try SceneIdentityDocument.decode(identities.data())
        #expect(reopened.resolve(FountainParser.parse(numbered.source)).scenes.map(\.id) == original.scenes.map(\.id))
    }

    @Test func ambiguousExternalChangesRequireRelinking() throws {
        let source = "INT. ROOM - DAY\n\nFirst.\n\nINT. ROOM - DAY\n\nSecond.\n"
        var identities = SceneIdentityDocument()
        let old = identities.resolve(FountainParser.parse(source))
        let changed = source.replacingOccurrences(of: "First.", with: "Changed first.").replacingOccurrences(of: "Second.", with: "Changed second.")
        let external = identities.resolve(FountainParser.parse(changed))
        #expect(Set(external.scenes.map(\.id)).isDisjoint(with: Set(old.scenes.map(\.id))))
        #expect(identities.unresolved.count == 2)
        try identities.relink(id: old.scenes[0].id, sceneIndex: 0, screenplay: external)
        #expect(identities.applying(to: external).scenes[0].id == old.scenes[0].id)
    }

    @Test func reusingDeletedHeadingForDifferentContentDoesNotResurrectPlanning() throws {
        var identities = SceneIdentityDocument()
        let old = identities.resolve(FountainParser.parse("INT. ROOM - DAY\n\nOriginal scene.\n"))
        _ = identities.resolve(FountainParser.parse(""), previous: old)
        let replacement = identities.resolve(FountainParser.parse("INT. ROOM - DAY\n\nAn unrelated new scene.\n"))
        #expect(replacement.scenes[0].id != old.scenes[0].id)
        #expect(identities.unresolved.contains { $0.id == old.scenes[0].id })
    }

    @Test func closedShotListsMigrateNumbersWithoutAcknowledgingStaleContent() throws {
        let source = "INT. ROOM - DAY\n\nUno waits.\n"
        var identities = SceneIdentityDocument()
        let original = identities.resolve(FountainParser.parse(source))
        let scene = original.scenes[0]
        let shot = Shot(sceneID: scene.id, action: "Keep the storyboard association.")
        let list = ShotListDocument(source: source, anchors: [SceneAnchor(id: scene.id, heading: scene.heading, text: scene.text)], shots: [shot])
        let numbered = identities.observeNumbering(FountainParser.parse(try SceneNumbering.number(source).source))
        let migrated = identities.reconciling(list, screenplay: numbered)
        #expect(migrated.shots == [shot])
        #expect(migrated.linkState(for: scene.id, currentScenes: numbered.scenes.map { SceneAnchor(id: $0.id, heading: $0.heading, text: $0.text) }) == .current)
        var stale = list
        stale.anchors[0].fingerprint = SceneAnchor.digest("An older, different scene.")
        #expect(identities.reconciling(stale, screenplay: numbered) == stale)
    }

    @Test @MainActor func pdfNumbersAppearInMarginsWithoutFountainMarkers() throws {
        let source = "INT. CAFÉ - DAY #12A#\n\nA quiet room.\n"
        let page = try #require(ScreenplayPDF.layout(source: source).first)
        let heading = try #require(page.lines.first { $0.text == "INT. CAFÉ - DAY" })
        let numbers = page.lines.filter { $0.text == "12A" }
        #expect(numbers.count == 2)
        #expect(numbers.allSatisfy { $0.baseline == heading.baseline })
        #expect(numbers.contains { $0.x < heading.x })
        #expect(numbers.contains { $0.x > heading.x })
        #expect(!page.lines.contains { $0.text.contains("#12A#") })
    }
}
