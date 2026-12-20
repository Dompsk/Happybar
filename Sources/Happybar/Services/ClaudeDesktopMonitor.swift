import Foundation

private let claudeDesktopFSEventCallback: FSEventStreamCallback = { _, info, numEvents, eventPaths, eventFlags, _ in
    guard let info else { return }
    let monitor = Unmanaged<ClaudeDesktopMonitor>.fromOpaque(info).takeUnretainedValue()
    let paths = unsafeBitCast(eventPaths, to: NSArray.self) as? [String] ?? []
    var qualifyingCount = 0
    for i in 0..<numEvents {
        let flags = eventFlags[i]
        let isDir = flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsDir) != 0
        let isFile = flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile) != 0
        let changed = flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified) != 0
            || flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated) != 0
            || flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved) != 0
            || flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed) != 0
            || flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemXattrMod) != 0
            || flags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemInodeMetaMod) != 0
        guard (isFile || !isDir), changed else { continue }
        // Ignore the watched root directory path itself if it ever appears.
        if paths.indices.contains(i) {
            let path = paths[i]
            if monitor.isWatchedRoot(path) { continue }
        }
        qualifyingCount += 1
        if qualifyingCount >= 10 { break }
    }
    guard qualifyingCount > 0 else { return }
    Task { @MainActor in
        monitor.handleWriteEvents(count: qualifyingCount)
    }
}

/// Watches Claude desktop app's local storage for sustained writes and posts
/// coarse synthetic AI activity events. Metadata/filesystem events only — never
/// reads file contents.
@MainActor
final class ClaudeDesktopMonitor {
    static let shared = ClaudeDesktopMonitor()

    private static let candidateSpan: TimeInterval = 2.5
    private static let candidateMinWrites = 3
    private static let quietInterval: TimeInterval = 4.0
    private static let repostInterval: TimeInterval = 2.0
    private static let streamLatency: CFTimeInterval = 0.3

    private var stream: FSEventStreamRef?
    private let streamQueue = DispatchQueue(label: "com.dompsk.happybar.claude-desktop-fsevents", qos: .utility)
    private var evaluationTimer: Timer?
    private var started = false
    private var enabled = true

    // State machine (only meaningful while a candidate/active window is open)
    private var candidateSince: Date?
    private var lastWrite: Date?
    private var writeCount = 0
    private var isActive = false
    private var lastPost: Date?

    private init() {}

    /// Start watching when enabled. Idempotent.
    func startIfNeeded() {
        guard !started else { return }
        started = true
        guard enabled else { return }
        openStream()
    }

    /// Enable/disable watching. Disabling stops sources+timer and resets state.
    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }
        self.enabled = enabled
        if enabled {
            if started {
                // Restart cleanly (no duplicate stream).
                stopStream()
                resetState()
                openStream()
            } else {
                startIfNeeded()
            }
        } else {
            let wasActive = isActive
            stopStream()
            resetState()
            if wasActive {
                post(phase: "done")
            }
        }
    }

    fileprivate nonisolated func isWatchedRoot(_ path: String) -> Bool {
        // Compare normalized paths without requiring MainActor state.
        let normalized = (path as NSString).standardizingPath
        let base = (NSHomeDirectory() as NSString).appendingPathComponent("Library/Application Support/Claude")
        let roots = [
            (base as NSString).appendingPathComponent("IndexedDB/https_claude.ai_0.indexeddb.leveldb"),
            (base as NSString).appendingPathComponent("Local Storage/leveldb"),
        ].map { ($0 as NSString).standardizingPath }
        return roots.contains(normalized)
    }

    // MARK: - FSEvent stream

    private func openStream() {
        guard stream == nil else { return }
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude")
        let dirs = [
            base.appendingPathComponent("IndexedDB/https_claude.ai_0.indexeddb.leveldb"),
            base.appendingPathComponent("Local Storage/leveldb"),
        ]
        var paths: [String] = []
        for dir in dirs {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            paths.append(dir.standardizedFileURL.path)
        }
        guard !paths.isEmpty else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes |
            kFSEventStreamCreateFlagFileEvents |
            kFSEventStreamCreateFlagNoDefer
        )
        guard let stream = FSEventStreamCreate(
            nil,
            claudeDesktopFSEventCallback,
            &context,
            paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            Self.streamLatency,
            flags
        ) else {
            return
        }
        FSEventStreamSetDispatchQueue(stream, streamQueue)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return
        }
        self.stream = stream
    }

    private func stopStream() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    // MARK: - State machine

    fileprivate func handleWriteEvents(count: Int) {
        guard enabled else { return }
        let now = Date()
        lastWrite = now
        writeCount += count
        if candidateSince == nil {
            candidateSince = now
        }
        startEvaluationTimerIfNeeded()
    }

    private func startEvaluationTimerIfNeeded() {
        guard evaluationTimer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluate()
            }
        }
        timer.tolerance = 0.2
        evaluationTimer = timer
    }

    private func stopEvaluationTimer() {
        evaluationTimer?.invalidate()
        evaluationTimer = nil
    }

    private func evaluate() {
        guard candidateSince != nil || isActive else {
            stopEvaluationTimer()
            return
        }
        let now = Date()
        guard let lastWrite, let candidateSince else {
            resetToIdle()
            return
        }

        if isActive {
            if now.timeIntervalSince(lastWrite) >= Self.quietInterval {
                post(phase: "done")
                resetToIdle()
            } else if let lastPost, now.timeIntervalSince(lastPost) >= Self.repostInterval {
                post(phase: "start")
                self.lastPost = now
            }
            return
        }

        // Candidate window: activate when sustained, or drop when it goes quiet.
        let span = lastWrite.timeIntervalSince(candidateSince)
        if span >= Self.candidateSpan && writeCount >= Self.candidateMinWrites {
            isActive = true
            post(phase: "start")
            lastPost = now
        } else if now.timeIntervalSince(lastWrite) >= Self.quietInterval {
            // Never qualified and writes have gone quiet — stop the timer so we
            // don't keep waking up while idle.
            resetToIdle()
        }
    }

    private func resetToIdle() {
        stopEvaluationTimer()
        candidateSince = nil
        lastWrite = nil
        writeCount = 0
        isActive = false
        lastPost = nil
    }

    private func resetState() {
        resetToIdle()
    }

    private func post(phase: String) {
        AIActivityMonitor.shared.receive([
            "provider": "claude",
            "session": "claude-desktop",
            "phase": phase,
            "tool": "",
        ])
    }
}
