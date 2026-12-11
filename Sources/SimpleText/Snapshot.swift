import AppKit

/// `SimpleText --snapshot out.png [file]`: opens the file (or a sample), renders the window, exits.
/// The only way to look at the app without a screen (DECISIONS.md).
@MainActor
enum Snapshot {
    static let sample = """
    // SimpleText — aperçu
    import Foundation

    struct Clip {
        var name: String
        var gain: Float = 0.5

        func describe() -> String {
            "\\(name) à \\(gain) dB"   // interpolation
        }
    }
    """

    /// Returns true if `image` contains at least one non-black pixel (Screen Recording denied returns solid black).
    private static func hasVisiblePixels(_ image: CGImage) -> Bool {
        let w = min(image.width, 64), h = min(image.height, 64)
        guard w > 0, h > 0 else { return false }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        for i in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[i] > 2 || pixels[i + 1] > 2 || pixels[i + 2] > 2 { return true }
        }
        return false
    }

    /// What the window server shows (title bar included); falls back to view cache + TextKit 2 fragment
    /// drawing when the window is off screen or Screen Recording permission returns a blank image.
    static func render(_ window: NSWindow) -> Data? {
        let windowID = CGWindowID(window.windowNumber)
        if let image = CGWindowListCreateImage(.null, .optionIncludingWindow, windowID, [.boundsIgnoreFraming, .bestResolution]),
           image.width > 1, hasVisiblePixels(image) {
            return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        }
        guard let view = window.contentView,
              view.bounds.width > 1, view.bounds.height > 1,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        // TextKit 2 fragments live in viewport sublayers not painted by cacheDisplay; composite them directly via TextKit 2.
        if let editor = window.contentViewController as? EditorViewController,
           let textView = editor.textView,
           let layoutManager = textView.textLayoutManager,
           let contentManager = layoutManager.textContentManager,
           let nsCtx = NSGraphicsContext(bitmapImageRep: rep) {
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = nsCtx
            let ctx = nsCtx.cgContext
            let scrollFrame = editor.scrollView.frame
            let scrollOrigin = editor.scrollView.contentView.bounds.origin
            let origin = textView.textContainerOrigin
            ctx.saveGState()
            ctx.clip(to: scrollFrame)
            ctx.translateBy(x: scrollFrame.minX, y: scrollFrame.maxY)
            ctx.scaleBy(x: 1, y: -1)
            let topPoint = CGPoint(x: 0, y: max(0, scrollOrigin.y - origin.y))
            let start = layoutManager.textLayoutFragment(for: topPoint)?.rangeInElement.location
                ?? contentManager.documentRange.location
            layoutManager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
                let f = fragment.layoutFragmentFrame
                let pt = CGPoint(x: f.minX + origin.x - scrollOrigin.x, y: f.minY + origin.y - scrollOrigin.y)
                if pt.y > scrollFrame.height { return false }
                fragment.draw(at: pt, in: ctx)
                return true
            }
            ctx.restoreGState()
            NSGraphicsContext.current = previous
        }
        return rep.representation(using: .png, properties: [:])
    }

    static func run(output: String, input: String?, viewName: String? = nil) {
        let controller = NSDocumentController.shared
        let environment = ProcessInfo.processInfo.environment
        let delay = Double(environment["SIMPLETEXT_SNAPSHOT_DELAY"] ?? "") ?? 0.6
        let requestedWindow = viewName ?? environment["SIMPLETEXT_SNAPSHOT_WINDOW"]
        let finish: (NSDocument?) -> Void = { document in
            // --view / SIMPLETEXT_SNAPSHOT_WINDOW=about|shortcuts|settings|help photographs that window instead.
            let delegate = NSApp.delegate as? AppDelegate
            var auxiliary: NSWindow?
            switch requestedWindow?.lowercased() {
            case "about": delegate?.showAbout(nil); auxiliary = AboutWindowController.shared.window
            case "shortcuts": delegate?.showShortcuts(nil); auxiliary = ShortcutsWindowController.shared.window
            case "settings", "preferences": delegate?.showSettings(nil); auxiliary = SettingsWindowController.shared.window
            case "help": delegate?.showHelp(nil); auxiliary = HelpWindowController.shared.window
            case "open":
                // The real ⌘O path; the panel is remote, so only the hook is reported.
                controller.openDocument(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    print("open panel configured by beginOpenPanel: \(DocumentController.panelConfigured)")
                    exit(DocumentController.panelConfigured ? 0 : 5)
                }
                return
            default: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                // SIMPLETEXT_SNAPSHOT_MENU=Fichier opens that menu for an instant (the app takes the
                // focus for it) and lists its items instead: menus cannot be photographed.
                if let title = environment["SIMPLETEXT_SNAPSHOT_MENU"] {
                    let menu = NSApp.mainMenu?.items.first { $0.title == title }?.submenu
                    if let menu, let view = NSApp.windows.first?.contentView {
                        NSApp.activate(ignoringOtherApps: true)
                        let close = Timer(timeInterval: 0.4, repeats: false) { _ in menu.cancelTrackingWithoutAnimation() }
                        RunLoop.main.add(close, forMode: .common)
                        menu.popUp(positioning: nil, at: .zero, in: view)
                    }
                    for item in menu?.items ?? [] {
                        print(item.isSeparatorItem ? "—" : item.title + (item.submenu.map { " ▸ \($0.items.count)" } ?? ""))
                    }
                    exit(0)
                }
                guard let window = auxiliary ?? document?.windowControllers.first?.window ?? NSApp.windows.first,
                      let view = window.contentView else {
                    fputs("snapshot error: no window\n", stderr)
                    exit(2)
                }
                (window.contentViewController as? EditorViewController)?.highlighter.flush()
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
                guard let png = render(window) else { exit(3) }
                let url = URL(fileURLWithPath: (output as NSString).expandingTildeInPath)
                do {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try png.write(to: url, options: .atomic)
                    print("snapshot written to \(url.path) (\(png.count) bytes)")
                    exit(0)
                } catch {
                    fputs("snapshot error: \(error)\n", stderr)
                    exit(1)
                }
            }
        }
        let windowSize = (viewName?.lowercased() == "compact") ? NSSize(width: 900, height: 600) : NSSize(width: 1180, height: 740)
        if let input, !input.isEmpty {
            let url = URL(fileURLWithPath: (input as NSString).expandingTildeInPath)
            controller.openDocument(withContentsOf: url, display: true) { document, _, error in
                if let error {
                    fputs("snapshot error: \(error.localizedDescription)\n", stderr)
                    exit(1)
                }
                (document as? TextDocument)?.windowControllers.first?.window?.setContentSize(windowSize)
                finish(document)
            }
        } else {
            let document = try? controller.openUntitledDocumentAndDisplay(true) as? TextDocument
            document?.replaceText(with: sample)
            document?.windowControllers.first?.window?.setContentSize(windowSize)
            finish(document)
        }
    }
}
