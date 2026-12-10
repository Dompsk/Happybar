import Foundation

/// Single source of truth for the app version.
///
/// Priority:
/// 1. `CFBundleShortVersionString` in Info.plist (set by `Scripts/install.sh` from the repo `VERSION` file)
/// 2. Bundled `VERSION` resource copied into the app bundle by `install.sh`
/// 3. `"0.0.0"` fallback
///
/// No view should hard-code a version literal any more — use `AppVersion.current`.
enum AppVersion {
    static var current: String {
        if let value = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            let cleaned = cleaned(value)
            if !cleaned.isEmpty { return cleaned }
        }
        if let url = Bundle.main.url(forResource: "VERSION", withExtension: nil),
           let raw = try? String(contentsOf: url, encoding: .utf8) {
            let cleaned = cleaned(raw)
            if !cleaned.isEmpty { return cleaned }
        }
        return "0.0.0"
    }

    /// Asset file name attached to every GitHub Release.
    /// Must match `Scripts/release.sh` (`/tmp/Happybar-$VERSION.zip`).
    static func assetFileName(for version: String) -> String {
        "Happybar-\(version).zip"
    }

    static func releaseURL(for version: String) -> URL? {
        URL(string: "https://github.com/Dompsk/Happybar/releases/tag/v\(version)")
    }

    static func assetURL(for version: String) -> URL? {
        URL(string: "https://github.com/Dompsk/Happybar/releases/download/v\(version)/\(assetFileName(for: version))")
    }

    static func cleaned(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }
}
