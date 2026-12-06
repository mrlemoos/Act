import XCTest
import PDFKit
@testable import ActCore

final class FountainContextTests: XCTestCase {
    @MainActor func testMarkdownRoundTripsAndPreservesTitlePageAndScene() throws {
        let source = "Title: Frontier\nAuthor: Éva\n\nINT. SALOON - NIGHT\n\nMARA waits.\n"
        let markdown = "## Visual direction\nWestern animation with strong lines.\n\n## World\nA dusty frontier."
        let updated = try FountainContext(source: source).updating(source, markdown: markdown)
        XCTAssertTrue(updated.hasPrefix("/**\n# Act context\n"))
        XCTAssertTrue(updated.hasSuffix(source))
        XCTAssertEqual(try FountainContext(source: updated).markdown, markdown)
        XCTAssertEqual(FountainTitleField.read(from: updated), FountainTitleField.read(from: source))
        XCTAssertEqual(FountainParser.parse(updated).scenes.map(\.heading), FountainParser.parse(source).scenes.map(\.heading))
        let pdf = try XCTUnwrap(PDFDocument(data: ScreenplayPDF.data(source: updated)))
        XCTAssertFalse((pdf.string ?? "").contains("Western animation"))
        XCTAssertTrue((pdf.string ?? "").contains("MARA waits."))
        XCTAssertFalse(FountainOutline.entries(in: FountainParser.parse(updated)).contains { $0.text.contains("Visual direction") })
        XCTAssertEqual(try FountainContext(source: updated).updating(updated, markdown: markdown), updated)
    }

    func testOnlyMarkedBlockChangesAndLineEndingsSurvive() throws {
        for newline in ["\n", "\r\n", "\r"] {
            let before = "Title: Frontier" + newline + newline + "/* Leave this note alone. */" + newline
            let after = newline + "INT. SALOON - DAY" + newline + newline + "ÉVA waits." + newline
            let original = before + ["/**", "# Act context", "## Visual direction", "Old", "*/"].joined(separator: newline) + after
            let updated = try FountainContext(source: original).updating(original, markdown: "## Visual direction\nStrong lines.")
            XCTAssertEqual(updated, before + ["/**", "# Act context", "## Visual direction", "Strong lines.", "*/"].joined(separator: newline) + after)
            XCTAssertEqual(try FountainContext(source: updated).markdown, "## Visual direction\nStrong lines.")
        }
    }

    func testOrdinaryCommentsNotesAndUnmarkedDocCommentsAreNotContext() throws {
        let source = "/* # Act context\nordinary */\n[[ /**\n# Act context\ninside a note\n*/ ]]\n/**\nOther heading\nordinary\n*/\nINT. ROOM - DAY"
        XCTAssertEqual(try FountainContext(source: source).markdown, "")
        XCTAssertEqual(try FountainContext(source: "").updating("", markdown: ""), "")
    }

    func testAmbiguousAndUnterminatedContextFailWithoutRewritingSource() throws {
        let block = "/**\n# Act context\nStrong lines.\n*/"
        XCTAssertThrowsError(try FountainContext(source: block + "\n" + block))
        XCTAssertThrowsError(try FountainContext(source: "/**\n# Act context\nUnclosed"))
        let context = try FountainContext(source: block)
        XCTAssertThrowsError(try context.updating(block, markdown: "An accidental */ terminator"))
        XCTAssertEqual(try context.updating(block, markdown: ""), "/**\n# Act context\n*/")
    }

    func testPromptIncludesSharedDefaultsBeforeSpecificRequest() throws {
        let context = try FountainContext(source: "/**\n# Act context\n## Style\nWestern animation.\n*/")
        let prompt = context.including(in: "Make this character's outline soft.")
        XCTAssertTrue(prompt.contains("Western animation."))
        XCTAssertTrue(prompt.hasSuffix("Make this character's outline soft."))
        XCTAssertTrue(prompt.contains("Specific directions in this request take precedence"))
        XCTAssertEqual(try FountainContext(source: "INT. ROOM - DAY").including(in: "Original prompt"), "Original prompt")
    }

    func testUTF8BOMStaysAtStart() throws {
        let source = "\u{FEFF}Title: Frontier\r\n\r\nINT. ROOM - DAY\r\n"
        let updated = try FountainContext(source: source).updating(source, markdown: "## Style\nStrong lines.")
        XCTAssertTrue(updated.hasPrefix("\u{FEFF}/**\r\n"))
        XCTAssertTrue(updated.hasSuffix(String(source.dropFirst())))
    }
}
