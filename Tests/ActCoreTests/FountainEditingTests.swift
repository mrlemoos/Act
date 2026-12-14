import Foundation
import XCTest
@testable import ActCore

final class FountainEditingTests: XCTestCase {
    func testTitleReturnCreatesMultilineMetadata() {
        for newline in ["\n", "\r\n", "\r"] {
            let source = "Title: First" + newline
            let selection = NSRange(location: ("Title: First" as NSString).length, length: 0)
            let insertion = FountainEditing.returnInsertion(in: source, selection: selection)
            XCTAssertEqual(insertion, newline + "    ")
            let edited = (source as NSString).replacingCharacters(in: selection, with: insertion + "Second")
            XCTAssertEqual(FountainTitleField.read(from: edited).first?.value, "First\nSecond")
            XCTAssertEqual(self.insertion("Title: First" + newline + "    Second"), newline + "    ")
            XCTAssertEqual(self.insertion("Title: First" + newline + "    "), newline + newline)
        }
    }

    private func insertion(_ source: String) -> String {
        FountainEditing.returnInsertion(in: source, selection: NSRange(location: (source as NSString).length, length: 0))
    }

    func testEveryTitleAttributeUsesTheSameContinuationLogic() {
        for key in ["Title", "Credit", "Author", "Authors", "Source", "Draft date", "Contact", "Copyright", "Notes", "Paper"] {
            for newline in ["\n", "\r\n", "\r"] {
                let source = key + ": First"
                XCTAssertEqual(insertion(source), "\n    ", key)
                XCTAssertEqual(insertion(key + ":"), "\n    ", key)
                let continued = source + newline + "\tSecond: café 🐇"
                XCTAssertEqual(insertion(continued), newline + "\t", key)
                XCTAssertEqual(FountainTitleField.read(from: continued).first?.value, "First\nSecond: café 🐇", key)
                XCTAssertEqual(insertion(continued + newline + "\t"), newline + newline, key)
                XCTAssertEqual(insertion(continued + newline + newline + "Action."), newline + newline, key)
                XCTAssertEqual(insertion("Action." + newline + newline + key + ": First"), newline + newline, key)
            }
        }
    }

    func testActionHeadingsAndOutlineUseTwoBreaks() {
        for source in ["", "She closes the door.", "INT. ROOM - DAY", "# Act one", "= She leaves.", "!THE ROOM IS EMPTY.", "> CUT TO:"] {
            XCTAssertEqual(insertion(source), "\n\n", source)
        }
    }

    func testCharacterBeingTypedNeedsNoExistingDialogueLookahead() {
        for source in ["MARA", "INT. ROOM - DAY\n\nMARA", "@Mara", "MARA (V.O.)", "MARA ^"] {
            XCTAssertEqual(insertion(source), "\n", source)
        }
    }

    func testDialogueEndsWithTwoBreaks() {
        for source in ["MARA\nPlease stay.", "MARA\nHello.\nI mean it.", "MARA\nPLEASE STAY."] {
            XCTAssertEqual(insertion(source), "\n\n", source)
        }
    }

    func testParentheticalsAndEmptyDialogueLinesUseOneBreak() {
        for source in ["MARA\n(quietly)", "MARA\n", "MARA\nHello.\n"] {
            XCTAssertEqual(insertion(source), "\n", source)
        }
    }

    func testBlankSeparatorLeavesDialogueContext() {
        XCTAssertEqual(insertion("MARA\nHello.\n\n"), "\n\n")
        XCTAssertEqual(insertion("MARA\nHello.\n\nShe turns."), "\n\n")
    }

    func testUnicodeSelectionUsesItsStartingLineWithoutChangingSource() {
        let source = "INT. CAFÉ - DAY\n\nÉVA\nOlá, mundo.\n\nShe leaves."
        let text = source as NSString
        let selection = text.range(of: "Olá, mundo.")
        XCTAssertEqual(FountainEditing.returnInsertion(in: source, selection: selection), "\n\n")
        XCTAssertEqual(source, "INT. CAFÉ - DAY\n\nÉVA\nOlá, mundo.\n\nShe leaves.")
        let middle = text.range(of: "She leaves.").location + 3
        XCTAssertEqual(FountainEditing.returnInsertion(in: source, selection: NSRange(location: middle, length: 0)), "\n\n")
    }

    func testExistingLocalLineEndingsArePreserved() {
        XCTAssertEqual(insertion("INT. ROOM - DAY\r\n\r\nShe waits."), "\r\n\r\n")
        XCTAssertEqual(insertion("INT. ROOM - DAY\r\n\r\nMARA"), "\r\n")
        XCTAssertEqual(insertion("MARA\r\nHello."), "\r\n\r\n")
        XCTAssertEqual(insertion("INT. ROOM - DAY\r\rShe waits."), "\r\r")
        XCTAssertEqual(insertion("First.\r\n\r\nSecond.\n\nThird."), "\n\n")
    }

    func testSelectionAfterAstralCharactersUsesUTF16OffsetsAndLocalCRLF() {
        let source = "INT. CAFÉ - DAY\r\n\r\nA 🐇 crosses the room.\r\n\r\n@Éva\r\nOlá, 👋 mundo.\r\n\r\nShe leaves."
        let text = source as NSString
        let selected = text.range(of: "Olá, 👋 mundo.")
        XCTAssertEqual(FountainEditing.returnInsertion(in: source, selection: selected), "\r\n\r\n")
        let replacement = text.replacingCharacters(in: selected, with: "\r\n\r\n")
        XCTAssertTrue(replacement.contains("A 🐇 crosses the room."))
        XCTAssertTrue(replacement.hasSuffix("She leaves."))
        let crossBlock = NSRange(location: selected.location, length: text.length - selected.location)
        XCTAssertEqual(FountainEditing.returnInsertion(in: source, selection: crossBlock), "\r\n\r\n")
    }

    func testNegativeLengthAndLocationPastEndUseSafeFallback() {
        XCTAssertEqual(FountainEditing.returnInsertion(in: "Éva 👋", selection: NSRange(location: 0, length: -1)), "\n\n")
        XCTAssertEqual(FountainEditing.returnInsertion(in: "Éva 👋", selection: NSRange(location: 100, length: 0)), "\n\n")
    }

    func testInvalidSelectionsDoNotCrash() {
        XCTAssertEqual(FountainEditing.returnInsertion(in: "Hi", selection: NSRange(location: -1, length: 0)), "\n\n")
        XCTAssertEqual(FountainEditing.returnInsertion(in: "Hi", selection: NSRange(location: NSNotFound, length: 0)), "\n\n")
        XCTAssertEqual(FountainEditing.returnInsertion(in: "Hi", selection: NSRange(location: 1, length: 99)), "\n\n")
    }
}
