import AppKit

/// The version, build number, and build date stamped into the bundle by `Scripts/bundle.sh`.
enum AppVersion {
    /// The icon from the bundle, or from the repository when run with `swift run` or the tests.
    static let icon: NSImage = {
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") != nil { return NSApp.applicationIconImage }
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return NSImage(contentsOf: repository.appendingPathComponent("Resources/icon.png")) ?? NSApp.applicationIconImage
    }()

    static let name = "SimpleText"
    static let bundleIdentifier = "net.cieadrienm.simpletext"
    /// Fallback version when running unbundled (`swift run` / CLI), matching `VERSION` in `Scripts/bundle.sh`.
    static let fallbackVersion = "0.11.1"

    static var short: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        guard let version, !version.isEmpty, !version.hasPrefix("@") else { return fallbackVersion }
        return version
    }

    static var build: String? {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        guard let build, !build.isEmpty, !build.hasPrefix("@") else { return nil }
        return build
    }

    static var buildDate: String? {
        if let d = Bundle.main.object(forInfoDictionaryKey: "CFBundleBuildDate") as? String,
           !d.isEmpty, !d.hasPrefix("@") {
            return d
        }
        guard let url = Bundle.main.executableURL,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let date = attrs[.modificationDate] as? Date else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df.string(from: date)
    }

    static var buildDateLabel: String {
        switch (build, buildDate) {
        case let (b?, d?): return "Build \(b) · \(d)"
        case let (nil, d?): return d
        case let (b?, nil): return "Build \(b)"
        case (nil, nil): return ""
        }
    }

    /// "v0.11.0 (N)" in a bundle, "dev" otherwise.
    static var shortLabel: String {
        if short == "dev" { return "dev" }
        if let build { return "v\(short) (\(build))" }
        return "v\(short)"
    }

    /// "SimpleText 0.11.0 (42) — 2026-11-09 14:15" for the clipboard and bug reports.
    static var description: String {
        let base: String
        if let build {
            base = "\(name) \(short) (\(build))"
        } else {
            base = "\(name) \(short)"
        }
        if let buildDate {
            return "\(base) — \(buildDate)"
        }
        return base
    }
}
