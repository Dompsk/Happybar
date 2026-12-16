import Foundation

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

    private struct Watch {
        let fd: Int32
        let source: DispatchSourceFileSystemObject
    }

    private var watches: [Watch] = []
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
        openSources()
    }

    /// Enable/disable watching. Disabling stops sources+timer and resets state.
    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }
        self.enabled = enabled
        if enabled {
            if started {
                // Restart cleanly (no duplicate sources).
                stopSources()
                resetState()
                openSources()
            } else {
                startIfNeeded()
            }
        } else {
            stopSources()
            resetState()
        }
    }

    // MARK: - Watch sources

    private func openSources() {
        guard watches.isEmpty else { return }
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude")
        let dirs = [
            base.appendingPathComponent("IndexedDB/https_claude.ai_0.indexeddb.leveldb"),
            base.appendingPathComponent("Local Storage/leveldb"),
        ]
        for dir in dirs {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            openSource(for: dir)
        }
    }

    private func openSource(for directory: URL) {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleWriteEvent()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        watches.append(Watch(fd: fd, source: source))
    }

    private func stopSources() {
        for watch in watches {
            watch.source.cancel()
        }
        watches.removeAll()
    }

    // MARK: - State machine

    private func handleWriteEvent() {
        guard enabled else { return }
        let now = Date()
        lastWrite = now
        writeCount += 1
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

        // Candidate window: activate when sustained, or drop when it goes stale.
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
