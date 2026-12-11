import AppKit
import Testing
@testable import SimpleText
@testable import SimpleTextCore

@Suite("TextDocument and editor")
@MainActor
struct TextDocumentTests {
    @Test("A document reads CRLF Latin-1 data and writes it back unchanged")
    func roundTrip() throws {
        let document = TextDocument()
        let data = "héllo\r\nworld".data(using: .isoLatin1)!
        try document.read(from: data, ofType: DocumentController.textType)
        #expect(document.text == "héllo\nworld")
        #expect(document.lineEnding == .crlf)
        #expect(try document.data(ofType: DocumentController.textType) == data)
    }

    @Test("Binary data is refused")
    func binary() {
        let document = TextDocument()
        #expect(throws: TextFileError.self) {
            try document.read(from: Data([0x00, 0x01, 0x02]), ofType: DocumentController.textType)
        }
    }

    @Test("The editor keeps TextKit 2 and every smart text feature off")
    func editorSetup() {
        let document = TextDocument()
        document.replaceText(with: "let a = \"quoted\"\n")
        let controller = EditorViewController(document: document)
        controller.loadView()
        let textView = controller.textView!
        #expect(textView.textLayoutManager != nil)
        #expect(textView.smartFeaturesDisabled)
        #expect(textView.allowsUndo)
        textView.applyFont(Preferences.editorFont, tabWidth: 4)
        #expect(textView.textLayoutManager != nil)
        #expect(textView.currentLineRect() != nil)
    }

    @Test("Typing dirties the document, undo cleans it, attribute changes never dirty it")
    func dirtyState() {
        let document = TextDocument()
        let controller = EditorViewController(document: document)
        controller.loadView()
        let textView = controller.textView!
        #expect(!document.isDocumentEdited)
        textView.insertText("abc", replacementRange: NSRange(location: 0, length: 0))
        // The undo group, and with it the change count, closes with the event loop cycle.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(document.isDocumentEdited)
        #expect(document.text == "abc")
        document.undoManager?.undo()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(document.text == "")
        #expect(!document.isDocumentEdited)
        textView.insertText("xyz", replacementRange: NSRange(location: 0, length: 0))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        document.updateChangeCount(.changeCleared)
        textView.applyFont(Preferences.editorFont, tabWidth: 2)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(!document.isDocumentEdited)
    }

    @Test("Line commands: duplicate, delete, move, indent, comment")
    func lineCommands() {
        let document = TextDocument()
        document.languageOverride = Language.named("Swift")
        document.replaceText(with: "one\ntwo\nthree")
        let controller = EditorViewController(document: document)
        controller.loadView()
        let textView = controller.textView!
        textView.indentStyle = IndentStyle(usesTabs: false, width: 2)

        textView.setSelectedRange(NSRange(location: 5, length: 0)) // inside "two"
        textView.duplicateLine(nil)
        #expect(document.text == "one\ntwo\ntwo\nthree")
        #expect(textView.selectedRange().location == 9)

        textView.deleteLine(nil)
        #expect(document.text == "one\ntwo\nthree")

        textView.setSelectedRange(NSRange(location: 9, length: 0)) // inside "three"
        textView.moveLineUp(nil)
        #expect(document.text == "one\nthree\ntwo")
        textView.moveLineDown(nil)
        #expect(document.text == "one\ntwo\nthree")

        textView.setSelectedRange(NSRange(location: 0, length: document.text.utf16.count))
        textView.indentSelection(nil)
        #expect(document.text == "  one\n  two\n  three")
        textView.toggleComment(nil)
        #expect(document.text == "  // one\n  // two\n  // three")
        textView.toggleComment(nil)
        #expect(document.text == "  one\n  two\n  three")
        textView.outdentSelection(nil)
        #expect(document.text == "one\ntwo\nthree")

        textView.setSelectedRange(NSRange(location: 3, length: 0))
        textView.insertText(" {", replacementRange: textView.selectedRange())
        textView.insertNewline(nil)
        #expect(document.text == "one {\n  \ntwo\nthree")
        #expect(textView.selectedRange().location == 8)
    }

    @Test("Switching encoding to UTF-16 writes a BOM so the saved file reopens as text, not binary")
    func utf16EncodingSwitchRoundTrip() throws {
        let document = TextDocument()
        document.replaceText(with: "Bonjour SimpleText\nLigne 2\n")
        try document.setEncoding(.utf16LittleEndian)
        let dataLE = try document.data(ofType: DocumentController.textType)
        #expect(!TextFile.isBinary(dataLE))
        let reopenedLE = TextDocument()
        try reopenedLE.read(from: dataLE, ofType: DocumentController.textType)
        #expect(reopenedLE.text == "Bonjour SimpleText\nLigne 2\n")
        #expect(reopenedLE.encoding == .utf16LittleEndian)
        #expect(reopenedLE.hasBOM)

        try document.setEncoding(.utf16BigEndian)
        let dataBE = try document.data(ofType: DocumentController.textType)
        #expect(!TextFile.isBinary(dataBE))
        let reopenedBE = TextDocument()
        try reopenedBE.read(from: dataBE, ofType: DocumentController.textType)
        #expect(reopenedBE.text == "Bonjour SimpleText\nLigne 2\n")
        #expect(reopenedBE.encoding == .utf16BigEndian)
    }

    @Test("Go to line parses optional line:column targets with whitespace")
    func goToLineAndColumn() {
        let document = TextDocument()
        document.replaceText(with: "alpha\nbeta gamma\nomega")
        let controller = EditorViewController(document: document)
        controller.loadView()
        let textView = controller.textView!
        let index = controller.lineIndex()
        let parsed1 = EditorViewController.parseLineColumn(" 2:6 ")
        #expect(parsed1?.line == 2 && parsed1?.column == 6)
        let parsed2 = EditorViewController.parseLineColumn("3")
        #expect(parsed2?.line == 3 && parsed2?.column == 1)
        #expect(EditorViewController.parseLineColumn("abc") == nil)
        textView.goTo(line: 2, column: 6, index: index)
        #expect(textView.selectedRange().location == 11) // "alpha\n" (6) + 5 = offset 11
    }

    @Test("AppVersion unbundled fallback matches release version without dev placeholder")
    func appVersionUnbundledFallback() {
        #expect(AppVersion.short == AppVersion.fallbackVersion)
        #expect(AppVersion.short != "dev")
        #expect(AppVersion.description.hasPrefix("SimpleText \(AppVersion.fallbackVersion)"))
    }
}

@Suite("Syntax highlighting in the editor")
@MainActor
struct HighlighterTests {
    private func color(at offset: Int, in document: TextDocument) -> NSColor? {
        document.textStorage.attribute(.foregroundColor, at: offset, effectiveRange: nil) as? NSColor
    }

    @Test("A Swift document is coloured on load, without dirtying it")
    func initialHighlight() {
        let document = TextDocument()
        document.languageOverride = Language.named("Swift")
        document.replaceText(with: "let name = \"x\" // c\nfunc f() {}")
        let controller = EditorViewController(document: document)
        controller.loadView()
        #expect(color(at: 0, in: document) == Theme.accent)        // let
        #expect(color(at: 4, in: document) == Theme.text)          // name
        #expect(color(at: 11, in: document) == Theme.green)        // "x"
        #expect(color(at: 15, in: document) == Theme.commentColor) // // c
        #expect(color(at: 20, in: document) == Theme.accent)       // func
        #expect(color(at: 25, in: document) == Theme.blue)         // f
        #expect(!document.isDocumentEdited)
        #expect(controller.textView.textLayoutManager != nil)
    }

    @Test("An edit re-lexes the changed lines and the ones its state reaches")
    func incrementalHighlight() {
        let document = TextDocument()
        document.languageOverride = Language.named("Swift")
        document.replaceText(with: "let a = 1\nlet b = 2\nlet c = 3")
        let controller = EditorViewController(document: document)
        controller.loadView()
        let textView = controller.textView!
        // Open a block comment on line 1: lines 2 and 3 must turn into comment.
        textView.insertText("/* ", replacementRange: NSRange(location: 0, length: 0))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(color(at: 3, in: document) == Theme.commentColor)
        #expect(color(at: 14, in: document) == Theme.commentColor)
        #expect(color(at: 24, in: document) == Theme.commentColor)
        #expect(controller.highlighter.lineStarts == [0, 13, 23])
        // Close it on line 2: line 3 goes back to code.
        textView.insertText(" */", replacementRange: NSRange(location: 22, length: 0))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(color(at: 26, in: document) == Theme.accent)
        // A new line in the middle keeps the index right.
        textView.insertText("\n", replacementRange: NSRange(location: 13, length: 0))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(controller.highlighter.lineStarts == [0, 13, 14, 27])
        #expect(controller.highlighter.line(containing: 20) == 2)
    }

    private func font(at offset: Int, in document: TextDocument) -> NSFont? {
        document.textStorage.attribute(.font, at: offset, effectiveRange: nil) as? NSFont
    }

    private func isBold(_ font: NSFont?) -> Bool {
        font?.fontDescriptor.symbolicTraits.contains(.bold) == true
    }

    /// "# Titre" / "**gras** *ital* ~~x~~ `c` [l](u)" / "- item": offsets used by the Markdown tests.
    private static let markdown = "# Titre\n**gras** *ital* ~~x~~ `c` [l](u)\n- item"

    @Test("Markdown is formatted in place: heading, strong, emphasis, strike, code, link, list marker")
    func markdownFormatting() {
        let document = TextDocument()
        document.languageOverride = Language.named("Markdown")
        document.replaceText(with: Self.markdown)
        let controller = EditorViewController(document: document)
        controller.loadView()
        let base = Preferences.editorFont
        let heading = font(at: 2, in: document)
        #expect(isBold(heading))
        #expect(heading?.pointSize == base.pointSize * 1.4)
        #expect(color(at: 0, in: document) == Theme.textFaint)     // the # fades
        #expect(color(at: 2, in: document) == Theme.accent)
        #expect(isBold(font(at: 10, in: document)))                 // gras
        #expect(font(at: 10, in: document)?.pointSize == base.pointSize)
        #expect(color(at: 8, in: document) == Theme.textFaint)     // **
        let emphasis = font(at: 18, in: document)                   // ital
        let slanted = emphasis?.fontDescriptor.symbolicTraits.contains(.italic) == true
            || document.textStorage.attribute(.obliqueness, at: 18, effectiveRange: nil) != nil
        #expect(slanted)
        #expect(document.textStorage.attribute(.strikethroughStyle, at: 26, effectiveRange: nil) as? Int == 1)
        #expect(document.textStorage.attribute(.backgroundColor, at: 31, effectiveRange: nil) as? NSColor == Theme.laneAlt)
        #expect(document.textStorage.attribute(.underlineStyle, at: 35, effectiveRange: nil) as? Int == 1)
        #expect(isBold(font(at: 41, in: document)))                 // the list dash
        #expect(!isBold(font(at: 43, in: document)))                // item
        #expect(!document.isDocumentEdited)
        // Removing the closing ** puts the word back in the base font.
        controller.textView.insertText("", replacementRange: NSRange(location: 14, length: 2))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(!isBold(font(at: 10, in: document)))
        #expect(color(at: 10, in: document) == Theme.text)
    }

    @Test("Hidden markup: markers vanish on every line but the caret's, and come back when turned off")
    func hiddenMarkup() {
        let document = TextDocument()
        document.languageOverride = Language.named("Markdown")
        document.replaceText(with: Self.markdown)
        let controller = EditorViewController(document: document)
        controller.loadView()
        let storage = document.textStorage
        func hidden(_ offset: Int) -> Bool {
            font(at: offset, in: document)?.pointSize == 0.1 && color(at: offset, in: document) == .clear
        }
        UserDefaults.standard.set(true, forKey: Preferences.Key.hideMarkdownMarkup)
        defer { UserDefaults.standard.removeObject(forKey: Preferences.Key.hideMarkdownMarkup) }
        controller.applyPreferences()
        controller.highlighter.flush()
        // The caret sits on line 1: its # stays, faded; line 2's markers are gone.
        #expect(color(at: 0, in: document) == Theme.textFaint)
        #expect(hidden(8) && hidden(15))                            // ** **
        #expect(hidden(17) && hidden(24) && hidden(30) && hidden(34)) // * ~~ ` [
        #expect(hidden(37) && hidden(39))                           // (u)
        #expect(!hidden(10) && !hidden(35))                         // gras, l
        #expect(storage.string == Self.markdown)
        // Moving the caret to line 2 swaps which line shows its markers.
        controller.textView.setSelectedRange(NSRange(location: 10, length: 0))
        #expect(hidden(0))
        #expect(color(at: 8, in: document) == Theme.textFaint)
        #expect(font(at: 8, in: document)?.pointSize == Preferences.editorFont.pointSize)
        UserDefaults.standard.set(false, forKey: Preferences.Key.hideMarkdownMarkup)
        controller.applyPreferences()
        controller.highlighter.flush()
        #expect(color(at: 0, in: document) == Theme.textFaint && !hidden(0))
        #expect(color(at: 37, in: document) == Theme.purple)
    }

    @Test("Other languages keep one font; leaving Markdown or changing the font keeps the styles right")
    func fontsFollowLexerAndPreferences() {
        let document = TextDocument()
        document.languageOverride = Language.named("Markdown")
        document.replaceText(with: Self.markdown)
        let controller = EditorViewController(document: document)
        controller.loadView()
        let base = Preferences.editorFont
        // A bigger editor font scales the heading with it.
        UserDefaults.standard.set(Double(base.pointSize + 2), forKey: "fontSize")
        defer { UserDefaults.standard.removeObject(forKey: "fontSize") }
        controller.applyPreferences()
        controller.highlighter.flush()
        #expect(font(at: 2, in: document)?.pointSize == (base.pointSize + 2) * 1.4)
        #expect(font(at: 43, in: document)?.pointSize == base.pointSize + 2)
        // Swift gets the one font everywhere, heading included.
        document.languageOverride = Language.named("Swift")
        controller.refreshDocumentState()
        controller.highlighter.flush()
        var names = Set<String>()
        var sizes = Set<CGFloat>()
        document.textStorage.enumerateAttribute(.font, in: NSRange(location: 0, length: document.textStorage.length)) { value, _, _ in
            if let font = value as? NSFont { names.insert(font.fontName); sizes.insert(font.pointSize) }
        }
        #expect(names.count == 1 && !isBold(font(at: 2, in: document)))
        #expect(sizes == [base.pointSize + 2])
        #expect(document.textStorage.attribute(.underlineStyle, at: 35, effectiveRange: nil) == nil)
    }

    @Test("A document without a lexer is left plain and flush returns at once")
    func plainText() {
        let document = TextDocument()
        document.replaceText(with: "just words\nno language")
        let controller = EditorViewController(document: document)
        controller.loadView()
        #expect(controller.highlighter.lexer == nil)
        controller.highlighter.flush()
        #expect(color(at: 0, in: document) == Theme.text)
        document.languageOverride = Language.named("Swift")
        controller.refreshDocumentState()
        controller.highlighter.flush()
        #expect(color(at: 0, in: document) == Theme.text)
        document.languageOverride = nil
        controller.refreshDocumentState()
        controller.highlighter.flush()
        #expect(controller.highlighter.lexer == nil)
    }

    @Test("Highlighting a 1 MB file stays under a second")
    func largeFile() {
        let unit = "import AVFoundation\n/// Plays a clip\nfinal class Player { var gain: Float = 0.5 /* x */ }\nlet s = \"text \\(a)\"\n"
        let text = String(repeating: unit, count: 1_000_000 / unit.utf8.count)
        let document = TextDocument()
        document.languageOverride = Language.named("Swift")
        document.replaceText(with: text)
        let started = Date()
        let controller = EditorViewController(document: document)
        controller.loadView()
        controller.highlighter.flush()
        let elapsed = Date().timeIntervalSince(started)
        print("highlight 1 MB:", Int(elapsed * 1000), "ms,", controller.highlighter.lineStarts.count, "lines")
        #if DEBUG
        #expect(elapsed < 6.0)
        #else
        #expect(elapsed < 1.0)
        #endif
        #expect(color(at: 0, in: document) == Theme.accent)
        #expect(color(at: text.utf16.count - 3, in: document) == Theme.green)
    }
}

@Suite("Rich text (RTF)")
@MainActor
struct RichTextTests {
    /// "Noir gras rouge grand": Noir 0–3, gras 5–8 (bold), rouge 10–14 (red), grand 16–20 (18 pt).
    static let rtf = #"""
    {\rtf1\ansi\ansicpg1252\cocoartf2822
    {\fonttbl\f0\fswiss\fcharset0 Helvetica;\f1\fswiss\fcharset0 Helvetica-Bold;}
    {\colortbl;\red255\green255\blue255;\red0\green0\blue0;\red255\green0\blue0;}
    \pard\f0\fs24 \cf2 Noir \f1\b gras\f0\b0  \cf3 rouge\cf2  \fs36 grand}
    """#

    private func color(at offset: Int, in text: NSAttributedString) -> NSColor? {
        (text.attribute(.foregroundColor, at: offset, effectiveRange: nil) as? NSColor)?.usingColorSpace(.sRGB)
    }

    private func font(at offset: Int, in text: NSAttributedString) -> NSFont? {
        text.attribute(.font, at: offset, effectiveRange: nil) as? NSFont
    }

    @Test("An RTF file reads as rich text: black takes the theme colour, red and bold stay, and the file gets its black back")
    func readAndWrite() throws {
        let document = TextDocument()
        try document.read(from: Data(Self.rtf.utf8), ofType: TextDocument.rtfType)
        #expect(document.isRichText)
        let storage = document.textStorage
        #expect(storage.string.hasPrefix("Noir gras rouge grand"))
        #expect(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == Theme.text)
        #expect(color(at: 10, in: storage)?.redComponent == 1)
        #expect(font(at: 5, in: storage)?.fontName == "Helvetica-Bold")
        #expect(font(at: 16, in: storage)?.pointSize == 18)
        let data = try document.data(ofType: TextDocument.rtfType)
        let back = try #require(NSAttributedString(rtf: data, documentAttributes: nil))
        #expect(back.string.hasPrefix("Noir gras rouge grand"))
        let black = color(at: 0, in: back)
        #expect(black == nil || (black!.redComponent == 0 && black!.greenComponent == 0 && black!.blueComponent == 0))
        #expect(color(at: 10, in: back)?.redComponent == 1)
        #expect(font(at: 5, in: back)?.fontName == "Helvetica-Bold")
        #expect(font(at: 16, in: back)?.pointSize == 18)
    }

    @Test("The editor leaves a rich document's fonts and colours alone")
    func editorKeepsFormatting() throws {
        let document = TextDocument()
        try document.read(from: Data(Self.rtf.utf8), ofType: TextDocument.rtfType)
        let controller = EditorViewController(document: document)
        controller.loadView()
        controller.applyPreferences()
        controller.highlighter.flush()
        #expect(controller.textView.isRichText)
        #expect(!controller.highlighter.isActive)
        #expect(font(at: 5, in: document.textStorage)?.fontName == "Helvetica-Bold")
        #expect(font(at: 0, in: document.textStorage)?.fontName == "Helvetica")
        #expect(color(at: 10, in: document.textStorage)?.redComponent == 1)
        #expect(!document.isDocumentEdited)
    }

    @Test("An untitled document converts to rich text and back; undo restores the formatting")
    func convert() {
        let document = TextDocument()
        document.replaceText(with: "let a = 1")
        let controller = EditorViewController(document: document)
        controller.loadView()
        document.convert(toRichText: true)
        #expect(document.isRichText && document.fileType == TextDocument.rtfType)
        #expect(document.fileNameExtension(forType: TextDocument.rtfType, saveOperation: .saveOperation) == "rtf")
        #expect(controller.textView.isRichText && !controller.highlighter.isActive)
        document.textStorage.addAttribute(.font, value: NSFont(name: "Helvetica-Bold", size: 12)!, range: NSRange(location: 0, length: 3))
        // Each conversion is its own undo group once the run loop turns, as between two menu actions.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        document.convert(toRichText: false)
        #expect(!document.isRichText && !controller.textView.isRichText && controller.highlighter.isActive)
        #expect(font(at: 0, in: document.textStorage)?.fontName != "Helvetica-Bold")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        document.undoManager?.undo()
        #expect(document.isRichText && controller.textView.isRichText)
        #expect(font(at: 0, in: document.textStorage)?.fontName == "Helvetica-Bold")
    }

    @Test("Reading plain text into a rich document resets isRichText to false")
    func readPlainTextResetsRichText() throws {
        let document = TextDocument()
        try document.read(from: Data(Self.rtf.utf8), ofType: TextDocument.rtfType)
        #expect(document.isRichText)
        try document.read(from: Data("plain again".utf8), ofType: DocumentController.textType)
        #expect(!document.isRichText)
        #expect(document.text == "plain again")
    }

    @Test("Standalone Markdown inline code span covering an entire line still receives background styling")
    func markdownStandaloneCodeSpan() {
        let document = TextDocument()
        document.languageOverride = Language.named("Markdown")
        document.replaceText(with: "`standalone`")
        let controller = EditorViewController(document: document)
        controller.loadView()
        controller.highlighter.flush()
        #expect(document.textStorage.attribute(.backgroundColor, at: 2, effectiveRange: nil) as? NSColor == Theme.laneAlt)
        #expect(document.textStorage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == Theme.textFaint)
    }
}
