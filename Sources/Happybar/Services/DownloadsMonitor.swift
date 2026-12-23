import Foundation
import HappybarCore

@MainActor
final class DownloadsMonitor: ObservableObject {
    static let shared = DownloadsMonitor()

    @Published var recentImages: [DownloadItem] = []
    @Published var recentFiles: [DownloadItem] = []
    @Published var lastError: String? = nil

    private nonisolated static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp", "raw"
    ]

    private var watcherSource: DispatchSourceFileSystemObject?
    private var debounceTask: Task<Void, Never>?
    private var fallbackTimer: Timer?
    private var started = false
    private var scanning = false
    private var needsRescan = false
    private var lastScan = Date.distantPast

    private init() {}

    /// Lazily start scanning/watching. Called when the Files tab first
    /// appears, NOT at app launch: touching the Downloads folder at launch
    /// triggers a macOS TCC permission prompt on every update (the binary
    /// signature changes per build), even if the user never opens Files.
    func startIfNeeded() {
        guard !started else { return }
        started = true
        refresh()
        // Lightweight fallback check every 90s with generous tolerance in case of edge-case FS events
        let timer = Timer.scheduledTimer(withTimeInterval: 90.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.watcherSource == nil || Date().timeIntervalSince(self.lastScan) >= 600 else { return }
                self.refresh()
            }
        }
        timer.tolerance = 5.0
        fallbackTimer = timer
    }

    private func startWatchingDownloads() {
        guard watcherSource == nil else { return }
        guard let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
            return
        }
        let fd = open(downloadsURL.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            let replaced = !source.data.intersection([.delete, .rename]).isEmpty
            if replaced { source.cancel() }
            Task { @MainActor [weak self] in
                if replaced { self?.watcherSource = nil }
                self?.scheduleRefresh()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        watcherSource = source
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
        if started && watcherSource == nil {
            startWatchingDownloads()
        }
        guard !scanning else { needsRescan = true; return }
        scanning = true
        lastScan = Date()
        Task.detached(priority: .utility) {
            let (imgs, fls, error) = Self.scanDownloads()
            await MainActor.run {
                self.scanning = false
                if self.needsRescan {
                    self.needsRescan = false
                    self.refresh()
                }
                if self.recentImages != imgs {
                    self.recentImages = imgs
                }
                if self.recentFiles != fls {
                    self.recentFiles = fls
                }
                self.lastError = error
                // Persisted so the collapsed notch badge can show the count
                // without starting this monitor (and its TCC-gated scan) at launch.
                UserDefaults.standard.set(imgs.count + fls.count, forKey: "downloadsBadgeCount")
            }
        }
    }

    private nonisolated static func scanDownloads() -> ([DownloadItem], [DownloadItem], String?) {
        guard let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
            return ([], [], "Downloads folder not found.")
        }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: downloadsURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return ([], [], "Could not read Downloads folder.")
        }

        // Read resource values once per file instead of repeatedly inside sort comparator
        var entries: [(url: URL, date: Date, size: Int64)] = []
        entries.reserveCapacity(contents.count)

        for url in contents {
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isDirectory != true else {
                continue
            }
            let date = values.contentModificationDate ?? .distantPast
            let size = Int64(values.fileSize ?? 0)
            entries.append((url, date, size))
        }

        entries.sort { $0.date > $1.date }

        var imgs: [DownloadItem] = []
        var fls: [DownloadItem] = []
        imgs.reserveCapacity(10)
        fls.reserveCapacity(15)

        for entry in entries {
            let isImg = imageExtensions.contains(entry.url.pathExtension.lowercased())
            if isImg {
                if imgs.count < 10 {
                    imgs.append(DownloadItem(
                        url: entry.url,
                        name: entry.url.lastPathComponent,
                        isImage: true,
                        modifiedDate: entry.date,
                        size: entry.size
                    ))
                }
            } else {
                if fls.count < 15 {
                    fls.append(DownloadItem(
                        url: entry.url,
                        name: entry.url.lastPathComponent,
                        isImage: false,
                        modifiedDate: entry.date,
                        size: entry.size
                    ))
                }
            }
            if imgs.count >= 10 && fls.count >= 15 {
                break
            }
        }

        return (imgs, fls, nil)
    }
}
