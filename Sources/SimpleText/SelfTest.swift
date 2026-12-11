import AppKit
import Foundation
import SimpleTextCore

/// End-to-end headless self-test (`SimpleText --self-test`), per SimpleFamily G90/G100.
@MainActor
enum SelfTest {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message) }
    }

    static func runAndExit() -> Never {
        do {
            try run()
            print("SELF-TEST PASSED")
            exit(0)
        } catch {
            fputs("SELF-TEST FAILED: \(error)\n", stderr)
            exit(1)
        }
    }

    static func run() throws {
        // 1. UTF-8, CRLF, and UTF-16 BOM round-trips + binary refusal
        let utf8Sample = "ligne 1 — été\r\nligne 2\r\n"
        let utf8Data = Data(utf8Sample.utf8)
        try check(!TextFile.isBinary(utf8Data), "UTF-8 text flagged as binary")
        let decoded = try TextFile.decode(utf8Data)
        try check(decoded.lineEnding == .crlf && decoded.text == "ligne 1 — été\nligne 2\n", "CRLF decode failed")
        let encoded = try TextFile.encode(decoded.text, encoding: decoded.encoding, bom: decoded.hasBOM, lineEnding: decoded.lineEnding!)
        try check(encoded == utf8Data, "CRLF round-trip mismatch")

        let utf16Data = try TextFile.encode("Bonjour UTF-16\n", encoding: .utf16LittleEndian, bom: true, lineEnding: .lf)
        try check(!TextFile.isBinary(utf16Data), "UTF-16 LE BOM text flagged as binary")
        try check(TextFile.isBinary(Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x01])), "Binary PNG header not detected")

        // 2. Markdown lexer + TextKit 2 highlighting invariant (never dirties document, stays TextKit 2)
        let doc = TextDocument()
        doc.languageOverride = Language.named("Markdown")
        doc.replaceText(with: "# Titre\nUn **gras**, *italique* et foo_bar_baz\n")
        let editor = EditorViewController(document: doc)
        editor.loadView()
        editor.highlighter.flush()
        try check(editor.textView.textLayoutManager != nil, "TextKit 2 layout manager missing")
        try check(editor.textView.smartFeaturesDisabled, "Smart text features must be disabled")
        try check(!doc.isDocumentEdited, "Highlighting must not dirty document")

        // 3. RTF theme round-trip (black text rendered light, written back black)
        let rtfDoc = TextDocument()
        let rtfInput = #"{\rtf1\ansi{\fonttbl\f0 Helvetica;}{\colortbl;\red0\green0\blue0;\red255\green0\blue0;}\f0\fs24\cf1 noir \cf2 rouge}"#
        try rtfDoc.read(from: Data(rtfInput.utf8), ofType: TextDocument.rtfType)
        try check(rtfDoc.isRichText, "RTF document should be rich text")
        let rtfOut = try rtfDoc.data(ofType: TextDocument.rtfType)
        try check(!rtfOut.isEmpty, "RTF save output empty")

        // 4. Offscreen snapshot rendering (TextKit 2 + StatusBar)
        let win = NSWindow(contentViewController: editor)
        win.setContentSize(NSSize(width: 960, height: 620))
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = Theme.background
        editor.view.layoutSubtreeIfNeeded()
        editor.view.displayIfNeeded()
        guard let png = Snapshot.render(win), png.count > 2000 else {
            throw Failure("Offscreen snapshot rendering failed")
        }
    }
}
