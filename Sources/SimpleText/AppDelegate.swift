import AppKit
import SimpleTextCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var documentController: DocumentController!
    private var snapshotRequest: (output: String, input: String?, viewName: String?)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--version") || args.contains("-v") {
            print(AppVersion.description)
            exit(0)
        }
        if args.contains("--help") || args.contains("-h") {
            print(L(
                """
                SimpleText — Éditeur de texte et de code natif macOS (cie Adrien M)

                Usage :
                  SimpleText [fichier...] [options]

                Options communes :
                  --version, -v                 Affiche la version et quitte
                  --help, -h                    Affiche cette aide et quitte
                  --self-test                   Exécute l'auto-test complet sur documents synthétiques
                  --snapshot <png> [fichier]    Rend la fenêtre en PNG hors écran
                  --view <nom>                  Fenêtre annexe pour --snapshot (about, shortcuts, settings, help)
                  --lang fr|en                  Force la langue de l'exécution
                  -<clé> <valeur>               Force un réglage UserDefaults pour cette exécution
                """,
                """
                SimpleText — Native macOS text and code editor (cie Adrien M)

                Usage:
                  SimpleText [file...] [options]

                Common options:
                  --version, -v                 Print version and exit
                  --help, -h                    Print this help and exit
                  --self-test                   Run end-to-end self-test on synthetic documents
                  --snapshot <png> [file]       Render window to PNG offscreen
                  --view <name>                 Auxiliary window for --snapshot (about, shortcuts, settings, help)
                  --lang fr|en                  Force execution language
                  -<key> <value>                Override a UserDefaults setting for this run
                """
            ))
            exit(0)
        }

        Preferences.register()
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.setActivationPolicy(.regular)
        // The first document controller made becomes `NSDocumentController.shared`.
        documentController = DocumentController()
        NSApp.mainMenu = MainMenu.build(delegate: self)
        NSWindow.allowsAutomaticWindowTabbing = true

        if args.contains("--self-test") {
            SelfTest.runAndExit()
        }

        if let index = args.firstIndex(of: "--snapshot") {
            let output = index + 1 < args.count ? args[index + 1] : "/tmp/simpletext-snapshot.png"
            let viewIdx = args.firstIndex(of: "--view")
            let viewName = viewIdx.flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            let langIdx = args.firstIndex(of: "--lang")
            var skipIndices: Set<Int> = [index, index + 1]
            if let viewIdx { skipIndices.insert(viewIdx); skipIndices.insert(viewIdx + 1) }
            if let langIdx { skipIndices.insert(langIdx); skipIndices.insert(langIdx + 1) }
            var i = 0
            while i < args.count {
                if !skipIndices.contains(i), args[i].hasPrefix("-"), !args[i].hasPrefix("--") {
                    skipIndices.insert(i)
                    skipIndices.insert(i + 1)
                    i += 2
                    continue
                }
                i += 1
            }
            let input = args.enumerated().first { !skipIndices.contains($0.offset) && !$0.element.hasPrefix("-") }?.element
            snapshotRequest = (output, input, viewName)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Run from the repository there is no bundle icon; the Dock shows the drawn one anyway.
        // Only once launched: set earlier, the Dock tile request hangs an unbundled process.
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") == nil { NSApp.applicationIconImage = AppVersion.icon }
        if let snapshotRequest {
            Snapshot.run(output: snapshotRequest.output, input: snapshotRequest.input, viewName: snapshotRequest.viewName)
            return
        }
        SimpleUpdater.shared.presentUpdateUI = {
            UpdateWindowController.shared.show()
        }
        SimpleUpdater.shared.checkForUpdatesOnLaunchIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        snapshotRequest == nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Paths on the command line (`swift run SimpleText notes.md`); the `--snapshot` arguments are not files.
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        var skip = 0
        for name in filenames {
            if skip > 0 { skip -= 1; continue }
            if name == "--snapshot" { skip = 2; continue }
            if name == "--lang" || name == "--view" { skip = 1; continue }
            if name.hasPrefix("--") { continue }
            if name.hasPrefix("-") { skip = 1; continue }   // `-key value`, read by UserDefaults
            let url = URL(fileURLWithPath: name)
            documentController.openDocument(withContentsOf: url, display: true) { _, _, error in
                if let error { NSApp.presentError(error) }
            }
        }
        sender.reply(toOpenOrPrint: .success)
    }

    // MARK: Menu actions

    @objc func showAbout(_ sender: Any?) {
        AboutWindowController.shared.show()
    }

    @objc func checkForUpdates(_ sender: Any?) {
        UpdateWindowController.shared.show()
        Task {
            await SimpleUpdater.shared.checkForUpdates(userInitiated: true)
        }
    }

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.show()
    }

    @objc func showHelp(_ sender: Any?) {
        HelpWindowController.shared.show()
    }

    @objc func showShortcuts(_ sender: Any?) {
        ShortcutsWindowController.shared.show()
    }

    @objc func openSimpleAppsWebsite(_ sender: Any?) {
        if let url = URL(string: "https://adrien-m.net/software") {
            NSWorkspace.shared.open(url)
        }
    }
}
