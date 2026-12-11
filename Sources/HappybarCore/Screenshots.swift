import Foundation

/// Pure logic for recognising macOS screenshot files (⌘⇧3 / ⌘⇧4 / ⌘⇧5).
///
/// Screenshot names are localised, e.g.:
/// - `Screenshot 2026-12-11 at 10.00.00.png`
/// - `Screen Shot 2026-12-11 at 10.00.00.png`
/// - `ภาพถ่ายหน้าจอ 2569-12-11 เวลา 00.23.51.png` (Thai locale)
public enum ScreenshotDetection {
    public static let defaultLimit = 15

    private static let namePrefixes = [
        "screenshot",
        "screen shot",
        "screen capture",
        "ภาพถ่ายหน้าจอ",
        "ภาพหน้าจอ",
        "แคปหน้าจอ"
    ]

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp"
    ]

    // ⌘⇧5 screen recordings are saved as movies, e.g.:
    // - `Screen Recording 2026-12-11 at 11.10.31.mov`
    // - `การบันทึกหน้าจอ 2569-12-11 เวลา 11.10.31.mov` (Thai locale)
    private static let recordingPrefixes = [
        "screen recording",
        "การบันทึกหน้าจอ",
        "บันทึกหน้าจอ",
        "บันทึกวิดีโอหน้าจอ"
    ]

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]

    public static func isScreenshot(_ url: URL) -> Bool {
        guard imageExtensions.contains(url.pathExtension.lowercased()) else { return false }
        let name = url.lastPathComponent.lowercased()
        return namePrefixes.contains { name.hasPrefix($0) }
    }

    public static func isScreenRecording(_ url: URL) -> Bool {
        guard videoExtensions.contains(url.pathExtension.lowercased()) else { return false }
        let name = url.lastPathComponent.lowercased()
        return recordingPrefixes.contains { name.hasPrefix($0) }
    }

    /// Newest-first, capped at `limit` (15 by default).
    public static func latest(from items: [DownloadItem], limit: Int = defaultLimit) -> [DownloadItem] {
        items
            .filter { isScreenshot($0.url) }
            .sorted { $0.modifiedDate > $1.modifiedDate }
            .prefix(max(0, limit))
            .map { $0 }
    }

    /// Newest-first screen recordings, capped at `limit` (3 by default).
    public static func latestRecordings(from items: [DownloadItem], limit: Int = 3) -> [DownloadItem] {
        items
            .filter { isScreenRecording($0.url) }
            .sorted { $0.modifiedDate > $1.modifiedDate }
            .prefix(max(0, limit))
            .map { $0 }
    }

    /// Resolve the macOS screenshot folder from the `com.apple.screencapture`
    /// `location` preference (e.g. `~/Capture`), falling back to Desktop.
    public static func expandedLocation(_ rawLocation: String?, desktopURL: URL) -> URL {
        guard let rawLocation else { return desktopURL }
        let trimmed = rawLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return desktopURL }
        return URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath, isDirectory: true)
    }
}
