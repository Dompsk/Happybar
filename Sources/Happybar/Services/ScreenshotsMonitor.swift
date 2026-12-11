import Foundation
import HappybarCore

/// Watches the macOS screenshot folder (⌘⇧3 locations, e.g. ~/Desktop or a
/// custom folder from Screenshot settings) and publishes the latest 15 screenshots.
@MainActor
final class ScreenshotsMonitor: ObservableObject {
    static let shared = ScreenshotsMonitor()

    @Published var recentScreenshots: [DownloadItem] = []
    @Published var recentRecordings: [DownloadItem] = []
    @Published var lastError: String? = nil

    private var folderDescriptor: Int32 = -1
    private var watcherSource: DispatchSourceFileSystemObject?
    private var watchedFolderURL: URL?
    private var debounceTask: Task<Void, Never>?
    private var fallbackTimer: Timer?

    static var folderURL: URL {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
        let raw = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        return ScreenshotDetection.expandedLocation(raw, desktopURL: desktop)
    }

    private init() {
        refresh()
        startWatching()
        let timer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        timer.tolerance = 5.0
        fallbackTimer = timer
    }

    /// Attach the filesystem watcher to the current screenshot folder.
    /// Safe to call repeatedly: returns early if already watching that folder,
    /// otherwise cancels the old source (its cancel handler closes the old fd)
    /// and attaches to the new folder.
    private func startWatching() {
        let folder = Self.folderURL
        if folder == watchedFolderURL, watcherSource != nil { return }

        watcherSource?.cancel()
        watcherSource = nil
        watchedFolderURL = nil

        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        folderDescriptor = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in self?.scheduleRefresh() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcherSource = source
        watchedFolderURL = folder
    }

    private func scheduleRefresh() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    func refresh() {
        // If the user changed the screenshot location in Screenshot settings
        // while the app is running, move the watcher to the new folder.
        // (The 30s fallback timer guarantees this runs within 30s even if
        // no event fires in the old folder.)
        if Self.folderURL != watchedFolderURL {
            startWatching()
        }
        let folder = Self.folderURL
        Task.detached(priority: .utility) {
            let (items, recordings, error) = Self.scan(folder: folder)
            await MainActor.run {
                if self.recentScreenshots != items {
                    self.recentScreenshots = items
                }
                if self.recentRecordings != recordings {
                    self.recentRecordings = recordings
                }
                self.lastError = error
            }
        }
    }

    private nonisolated static func scan(folder: URL) -> ([DownloadItem], [DownloadItem], String?) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return ([], [], "Could not read screenshots folder.")
        }

        var items: [DownloadItem] = []
        items.reserveCapacity(min(contents.count, ScreenshotDetection.defaultLimit))
        for url in contents where ScreenshotDetection.isScreenshot(url) || ScreenshotDetection.isScreenRecording(url) {
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isDirectory != true else { continue }
            items.append(DownloadItem(
                url: url,
                name: url.lastPathComponent,
                isImage: ScreenshotDetection.isScreenshot(url),
                modifiedDate: values.contentModificationDate ?? .distantPast,
                size: Int64(values.fileSize ?? 0)
            ))
        }
        return (ScreenshotDetection.latest(from: items),
                ScreenshotDetection.latestRecordings(from: items),
                nil)
    }
}
