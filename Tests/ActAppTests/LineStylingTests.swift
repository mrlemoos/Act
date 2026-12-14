import ActCore
import AppKit
import Foundation
import Testing
@testable import Act

@Suite(.serialized) @MainActor
struct LineStylingTests {
    @Test(arguments: ["#", "##", "###"], ["", "She waits.\n\n", "# Earlier\n= Café 🎬\n\n"])
    func returningAfterSectionPreservesRenderedCharacters(marker: String, prefix: String) throws {
        let host = try TestEditorHost(source: prefix)
        defer { host.close() }
        host.window.makeFirstResponder(host.textView)
        host.textView.setSelectedRange(NSRange(location: (host.textView.string as NSString).length, length: 0))
        func key(_ characters: String, code: UInt16 = 0) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: host.window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            host.textView.keyDown(with: event)
            TestEditorHost.pump()
        }
        for character in "\(marker) Departure" { key(String(character)) }
        let before = host.textView.string
        let initialLayout = try #require(host.textView.layoutManager)
        initialLayout.ensureLayout(for: try #require(host.textView.textContainer))
        key("\r", code: 36)
        #expect(host.textView.string == before + "\n\n")
        #expect(host.document.source == host.textView.string)
        let layout = try #require(host.textView.layoutManager)
        let container = try #require(host.textView.textContainer)
        layout.ensureLayout(for: container)
        let range = (host.textView.string as NSString).range(of: "Departure")
        func glyphs() -> [NSGlyph] {
            let glyphRange = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            return (glyphRange.location..<NSMaxRange(glyphRange)).map { layout.glyph(at: $0) }
        }
        let rendered = glyphs()
        layout.invalidateGlyphs(forCharacterRange: range, changeInLength: 0, actualCharacterRange: nil)
        layout.ensureLayout(for: container)
        #expect(rendered == glyphs(), "Return must not leave glyphs from the previous font")
    }

    @Test func titleSupportsUnderlineInEditor() throws {
        let source = "Title: _Café_\n\nINT. ROOM - DAY\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let storage = try #require(host.textView.textStorage)
        let range = (source as NSString).range(of: "Café")
        #expect(storage.attribute(.underlineStyle, at: range.location, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(host.document.source == source)
    }

    private static let probe = NSAttributedString.Key("LineStylingProbe")

    private func isBold(_ host: TestEditorHost, at location: Int) -> Bool {
        guard let font = host.textView.textStorage?.attribute(.font, at: location, effectiveRange: nil) as? NSFont else { return false }
        return NSFontManager.shared.traits(of: font).contains(.boldFontMask)
    }

    private func headIndent(_ host: TestEditorHost, at location: Int) -> CGFloat {
        (host.textView.textStorage?.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle)?.headIndent ?? 0
    }

    private func type(_ text: String, in host: TestEditorHost) {
        for character in text { host.insert(String(character)) }
    }

    @Test func typingInsideALineDefersStylingUntilReturn() throws {
        let source = "She waits.\n\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        host.textView.setSelectedRange(NSRange(location: (source as NSString).length, length: 0))
        type("INT. ROOM - DAY", in: host)
        let heading = (source as NSString).length
        #expect(!isBold(host, at: heading))
        host.command(#selector(NSTextView.insertNewline(_:)))
        #expect(isBold(host, at: heading))
        #expect(host.document.source == source + "INT. ROOM - DAY\n\n")
    }

    @Test func outlineFollowsCommittedLinesNotKeystrokes() throws {
        let source = "INT. ROOM - DAY\n\nShe waits.\n\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        #expect(host.document.outline.map(\.text) == ["INT. ROOM - DAY"])
        host.textView.setSelectedRange(NSRange(location: (source as NSString).length, length: 0))
        TestEditorHost.pump()
        type("EXT. ROAD - NIGHT", in: host)
        TestEditorHost.pump()
        #expect(host.document.outline.count == 1)
        host.command(#selector(NSTextView.insertNewline(_:)))
        TestEditorHost.pump()
        #expect(host.document.outline.count == 2)
        while host.document.undoManager?.canUndo == true { host.undo() }
        #expect(host.document.source == source)
        #expect(host.document.outline.count == 1)
    }

    @Test func leavingTheLineCommitsItsStyling() throws {
        let source = "She waits.\n\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        host.textView.setSelectedRange(NSRange(location: (source as NSString).length, length: 0))
        type("INT. ROOM - DAY", in: host)
        #expect(!isBold(host, at: 12))
        host.textView.setSelectedRange(NSRange(location: 0, length: 0))
        TestEditorHost.pump()
        #expect(isBold(host, at: 12))
    }

    @Test func losingFocusCommitsTheLine() throws {
        let source = "She waits.\n\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        host.window.makeFirstResponder(host.textView)
        host.textView.setSelectedRange(NSRange(location: (source as NSString).length, length: 0))
        type("INT. ROOM - DAY", in: host)
        #expect(!isBold(host, at: 12))
        host.window.makeFirstResponder(nil)
        TestEditorHost.pump()
        #expect(isBold(host, at: 12))
    }

    @Test func committingRestylesOnlyTheChangedLines() throws {
        let source = "INT. ROOM - DAY\n\nShe waits.\n\nMARA\nHello.\n\nHe leaves.\n\nEXT. ROAD - NIGHT\n\nRain."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let storage = try #require(host.textView.textStorage)
        let ns = source as NSString
        let untouched = [ns.range(of: "INT. ROOM"), ns.range(of: "Hello."), ns.range(of: "EXT. ROAD"), ns.range(of: "Rain.")]
        for range in untouched { storage.addAttribute(Self.probe, value: true, range: range) }
        let edit = ns.range(of: "He leaves.")
        host.textView.setSelectedRange(NSRange(location: NSMaxRange(edit), length: 0))
        TestEditorHost.pump()
        type(" Slowly.", in: host)
        let edited = host.textView.string as NSString
        host.textView.setSelectedRange(NSRange(location: edited.range(of: "She waits.").location, length: 0))
        TestEditorHost.pump()
        #expect(edited.range(of: "He leaves. Slowly.").location != NSNotFound)
        for text in ["INT. ROOM", "Hello.", "EXT. ROAD", "Rain."] {
            let range = edited.range(of: text)
            #expect(storage.attribute(Self.probe, at: range.location, effectiveRange: nil) as? Bool == true, "\(text) was restyled")
        }
    }

    @Test func commitRestylesNeighboursWhoseClassificationChanged() throws {
        let source = "She waits.\n\nmara\nHello there."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let ns = source as NSString
        let cue = ns.range(of: "mara")
        let line = ns.range(of: "Hello there.")
        #expect(headIndent(host, at: line.location) == 0)
        host.insert("MARA", selection: cue)
        #expect(headIndent(host, at: line.location) == 0)
        host.textView.setSelectedRange(NSRange(location: 0, length: 0))
        TestEditorHost.pump()
        #expect(headIndent(host, at: line.location) > 0)
        #expect(headIndent(host, at: cue.location) > headIndent(host, at: line.location))
    }

    private func press(_ characters: String, keyCode: UInt16 = 0, in host: TestEditorHost) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: host.window.windowNumber,
                                     context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)!
        host.document.undoManager?.beginUndoGrouping()
        host.textView.keyDown(with: event)
        host.document.undoManager?.endUndoGrouping()
        TestEditorHost.pump()
    }

    @Test func typedKeyEventsIndentACueAndDialogueOnReturn() throws {
        let source = "She waits."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        host.window.makeFirstResponder(host.textView)
        host.textView.setSelectedRange(NSRange(location: (source as NSString).length, length: 0))
        TestEditorHost.pump()
        press("\r", keyCode: 36, in: host)
        for character in "MARA" { press(String(character), in: host) }
        press("\r", keyCode: 36, in: host)
        #expect(host.textView.string == "She waits.\n\nMARA\n")
        let cueStart = ("She waits.\n\n" as NSString).length
        #expect(headIndent(host, at: cueStart) > 0)
        #expect((host.textView.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.headIndent ?? 0 > 0)
        press("H", in: host)
        #expect(headIndent(host, at: cueStart + 5) > 0)
        for character in "ello there." { press(String(character), in: host) }
        press("\r", keyCode: 36, in: host)
        let snapshot = host.textView.string
        let text = snapshot as NSString
        #expect(snapshot == "She waits.\n\nMARA\nHello there.\n\n")
        #expect((host.textView.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.headIndent == 0)
        press("S", in: host)
        #expect(headIndent(host, at: (host.textView.string as NSString).length - 1) == 0)
        let cue = text.range(of: "MARA").location
        let line = text.range(of: "Hello there.").location
        #expect(headIndent(host, at: line) > 0)
        #expect(headIndent(host, at: cue) > headIndent(host, at: line))
        let layout = try #require(host.textView.layoutManager)
        func laidOutX(_ location: Int) -> CGFloat {
            layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: location), effectiveRange: nil).minX
        }
        #expect(laidOutX(cue) >= headIndent(host, at: cue), "Cue laid out at \(laidOutX(cue))")
        #expect(laidOutX(line) >= headIndent(host, at: line), "Dialogue laid out at \(laidOutX(line))")
    }

    @Test func returnAfterAKnownCueStartsDialogueWithoutAcceptingAnExtension() throws {
        let source = "MARA\r\nHello.\r\n\r\n"
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        host.window.makeFirstResponder(host.textView)
        let start = (source as NSString).length
        host.textView.setSelectedRange(NSRange(location: start, length: 0))
        for character in "MARA" { press(String(character), in: host) }
        #expect(host.coordinator.autocomplete.isVisible)
        press("\r", keyCode: 36, in: host)
        #expect(host.document.source == source + "MARA\r\n")
        #expect(headIndent(host, at: start) > 0)
        #expect((host.textView.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.headIndent ?? 0 > 0)
        host.undo()
        #expect(host.document.source == source + "MARA")
        host.redo()
        #expect(host.document.source == source + "MARA\r\n")
    }

    @Test func continuationAnnotationsFollowEditsBeforeThem() throws {
        let source = "INT. ROOM - DAY\n\nMARA\nOne.\n\nShe waits.\n\nMARA\nTwo."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let text = try #require(host.textView as? ScreenplayTextView)
        #expect(text.continuations.map(\.text) == [" (CONT'D)"])
        host.insert("Long", selection: NSRange(location: 0, length: 0))
        let cue = (host.textView.string as NSString).range(of: "MARA", options: .backwards)
        #expect(text.continuations.first?.range == cue)
    }

    @Test func deletingUpToARepeatedCueClearsItsStaleAnnotation() throws {
        let source = "INT. ROOM - DAY\n\nMARA\nOne.\n\nShe waits.\n\nMARA\nOne."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let text = try #require(host.textView as? ScreenplayTextView)
        #expect(text.continuations.map(\.text) == [" (CONT'D)"])
        let first = (source as NSString).range(of: "MARA").location
        let second = (source as NSString).range(of: "MARA", options: .backwards).location
        host.insert("", selection: NSRange(location: first, length: second - first))
        #expect(host.textView.string == "INT. ROOM - DAY\n\nMARA\nOne.")
        #expect(text.continuations.isEmpty)
        let style = host.textView.textStorage?.attribute(.paragraphStyle, at: first, effectiveRange: nil) as? NSParagraphStyle
        #expect(style?.tailIndent == 0)
    }

    @Test func undoAcrossRepeatedLinesClearsStaleAnnotations() throws {
        let source = "INT. ROOM - DAY\n\nMARA\nOne.\n\nShe waits.\n\nMARA\nOne."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let text = try #require(host.textView as? ScreenplayTextView)
        host.insert("MARA\nOne.\n\nShe waits.\n\n", selection: NSRange(location: 17, length: 0))
        host.textView.setSelectedRange(NSRange(location: 0, length: 0))
        TestEditorHost.pump()
        #expect(text.continuations.count == 2)
        host.undo()
        #expect(host.textView.string == source)
        #expect(text.continuations.map(\.range) == [(source as NSString).range(of: "MARA", options: .backwards)])
    }

    @Test func replacingSeveralRangesCommitsNewLineBreaks() throws {
        let source = "She waits.\n\nHe nods. MARA\nHello there."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let ns = source as NSString
        let ranges = [ns.range(of: " MARA"), ns.range(of: "Hello")]
        let replacements = ["\n\nMARA", "Hello"]
        host.textView.setSelectedRange(NSRange(location: 0, length: 0))
        TestEditorHost.pump()
        host.document.undoManager?.beginUndoGrouping()
        #expect(host.textView.shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: replacements))
        let storage = try #require(host.textView.textStorage)
        storage.beginEditing()
        for (range, replacement) in zip(ranges, replacements).reversed() { storage.replaceCharacters(in: range, with: replacement) }
        storage.endEditing()
        host.textView.didChangeText()
        host.document.undoManager?.endUndoGrouping()
        TestEditorHost.pump()
        let line = (host.textView.string as NSString).range(of: "Hello there.").location
        #expect(headIndent(host, at: line) > 0)
    }

    @Test func characterLibraryChangesRefreshHighlightsWithoutACommit() throws {
        let source = "INT. ROOM - DAY\n\nORLEANS waits."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let range = (source as NSString).range(of: "ORLEANS")
        let storage = try #require(host.textView.textStorage)
        #expect(host.document.characterWorkspace.mark(selection: range))
        TestEditorHost.pump()
        #expect(storage.attribute(.backgroundColor, at: range.location, effectiveRange: nil) != nil)
        host.document.characterWorkspace.library.characters[0].marks[0].isDetached = true
        TestEditorHost.pump()
        #expect(storage.attribute(.backgroundColor, at: range.location, effectiveRange: nil) == nil)
    }

    @Test func undoRestoresStylingWithoutResettingTheScript() throws {
        let source = "She waits.\n\nINT. ROOM - DAY\n\nRain."
        let host = try TestEditorHost(source: source)
        defer { host.close() }
        let storage = try #require(host.textView.textStorage)
        let rain = (source as NSString).range(of: "Rain.")
        storage.addAttribute(Self.probe, value: true, range: rain)
        host.insert("X", selection: NSRange(location: 12, length: 0))
        host.textView.setSelectedRange(NSRange(location: 0, length: 0))
        TestEditorHost.pump()
        #expect(!isBold(host, at: 12))
        host.undo()
        #expect(host.textView.string == source)
        #expect(isBold(host, at: 12))
        #expect(storage.attribute(Self.probe, at: rain.location, effectiveRange: nil) as? Bool == true)
    }
}
