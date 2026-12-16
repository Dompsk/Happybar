import AppKit
import Combine
import Foundation
import os

@MainActor
final class NowPlayingController: ObservableObject {
    static let shared = NowPlayingController()

    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var isPlaying: Bool = false
    @Published var artwork: NSImage?
    @Published var hasTrack: Bool = false
    @Published var duration: Double = 0
    @Published var elapsedTime: Double = 0
    @Published var bundleIdentifier: String = ""

    private var process: Process?
    private var pipe: Pipe?
    private var buffer = ""
    private var pendingOutput = ""
    private var flushTask: Task<Void, Never>?
    private var progressTimer: Timer?
    private var lastTrackKey: String = ""
    private var wakeObserver: NSObjectProtocol?
    private var restartTask: Task<Void, Never>?
    private var watchdogTimer: Timer?
    private var lastChunkAt = Date()
    private var isShutdown = false

    // Throttle state
    private var pendingTitle: String = ""
    private var pendingArtist: String = ""
    private var pendingPlaying: Bool = false
    private var pendingDuration: Double = 0
    private var pendingElapsed: Double = 0
    private var pendingBundleId: String = ""
    private var pendingArtworkData: String?
    private var lastArtworkData: String?
    private var applyTask: Task<Void, Never>?

    private init() {
        startStreaming()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.restartStreaming()
            }
        }
        startWatchdog()
    }

    deinit {
        process?.terminate()
    }

    /// Terminate the stream child and cancel timers/tasks. Called from
    /// `applicationWillTerminate` so quitting (or SIGTERM) does not leave
    /// orphan `perl … stream` processes behind.
    func shutdown() {
        guard !isShutdown else { return }
        isShutdown = true
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        progressTimer?.invalidate()
        progressTimer = nil
        restartTask?.cancel()
        flushTask?.cancel()
        applyTask?.cancel()
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        pipe = nil
    }

    /// Restart a stalled stream: if a track is marked playing but no chunk
    /// arrived for 2 minutes, or the stream has been totally silent for
    /// 10 minutes (lost MediaRemote registration), restart it. The latter
    /// covers the case where playback started while the stream was dead —
    /// with no chunk ever arriving, `hasTrack` alone would never recover.
    private func startWatchdog() {
        let timer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isShutdown, self.process?.isRunning == true else { return }
                let silentFor = Date().timeIntervalSince(self.lastChunkAt)
                let limit: TimeInterval = self.hasTrack ? 120 : 600
                if silentFor > limit {
                    Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").debug("NowPlaying: stream silent \(Int(silentFor))s (hasTrack=\(self.hasTrack)), restarting")
                    self.restartStreaming()
                }
            }
        }
        timer.tolerance = 5.0
        watchdogTimer = timer
    }

    /// Restart the stream if it has been silent for over a minute.
    /// Called when the panel opens so a dead stream recovers immediately
    /// instead of waiting for the watchdog.
    func refreshIfStale() {
        guard !isShutdown, process?.isRunning == true else { return }
        if Date().timeIntervalSince(lastChunkAt) > 60 {
            restartStreaming()
        }
    }

    private var scriptURL: URL? {
        Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl")
    }

    private var frameworkPath: String? {
        Bundle.main.privateFrameworksPath?.appending("/MediaRemoteAdapter.framework")
    }

    private func updateProgressTimer() {
        if isPlaying && duration > 0 {
            if progressTimer == nil {
                let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.isPlaying, self.duration > 0 else { return }
                        if self.elapsedTime < self.duration {
                            self.elapsedTime = min(self.elapsedTime + 1.0, self.duration)
                        }
                    }
                }
                timer.tolerance = 0.2
                progressTimer = timer
            }
        } else {
            progressTimer?.invalidate()
            progressTimer = nil
        }
    }

    private func restartStreaming() {
        restartTask?.cancel()
        flushTask?.cancel()
        flushTask = nil
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        pipe = nil
        buffer = ""
        pendingOutput = ""
        startStreaming()
    }

    private func scheduleReconnect() {
        restartTask?.cancel()
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.restartStreaming()
        }
    }

    private func startStreaming() {
        guard !isShutdown, let scriptURL, let frameworkPath else {
            if !isShutdown {
                Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").error("NowPlaying: adapter not found in bundle")
            }
            return
        }
        lastChunkAt = Date()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [scriptURL.path, frameworkPath, "stream", "--no-diff", "--debounce=250"]
        let p = Pipe()
        proc.standardOutput = p
        // Drain stderr continuously: an unread pipe fills (64KB) and then
        // blocks the adapter forever, silently stalling the stream.
        let errPipe = Pipe()
        proc.standardError = errPipe
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            if let message = String(data: data, encoding: .utf8), !message.isEmpty {
                Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").debug("NowPlaying adapter stderr: \(message.prefix(300))")
            }
        }
        self.pipe = p
        self.process = proc

        p.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                Task { @MainActor [weak self] in
                    self?.flushPendingOutput()
                    self?.scheduleReconnect()
                }
                return
            }
            if let chunk = String(data: data, encoding: .utf8) {
                Task { @MainActor [weak self] in
                    self?.enqueueOutput(chunk)
                }
            }
        }

        do {
            try proc.run()
        } catch {
            Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").error("NowPlaying: failed to launch adapter: \(error.localizedDescription)")
        }
    }

    private func enqueueOutput(_ chunk: String) {
        lastChunkAt = Date()
        pendingOutput.append(chunk)
        guard flushTask == nil else { return }
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            self?.flushPendingOutput()
        }
    }

    private func flushPendingOutput() {
        let chunk = pendingOutput
        pendingOutput = ""
        flushTask = nil
        if !chunk.isEmpty {
            handleChunk(chunk)
        }
    }

    private func handleChunk(_ chunk: String) {
        buffer.append(chunk)
        while let range = buffer.range(of: "\n") {
            let line = String(buffer[..<range.lowerBound])
            buffer = String(buffer[range.upperBound...])
            if !line.isEmpty {
                parseLine(line)
            }
        }
    }

    private func parseLine(_ line: String) {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let payload: [String: Any]
        if let p = obj["payload"] as? [String: Any] {
            payload = p
        } else {
            payload = obj
        }
        if payload.isEmpty { return }

        pendingTitle = payload["title"] as? String ?? pendingTitle
        pendingArtist = payload["artist"] as? String ?? pendingArtist
        let rate = payload["playbackRate"] as? Double
        pendingPlaying = payload["playing"] as? Bool ?? ((rate ?? (isPlaying ? 1.0 : 0.0)) > 0)
        pendingDuration = payload["duration"] as? Double ?? pendingDuration
        pendingElapsed = payload["elapsedTime"] as? Double ?? pendingElapsed
        pendingBundleId = payload["bundleIdentifier"] as? String ?? pendingBundleId
        pendingArtworkData = payload["artworkData"] as? String

        scheduleApply()
    }

    private func scheduleApply() {
        applyTask?.cancel()
        applyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            self?.applyPending()
        }
    }

    private func applyPending() {
        let newTrackKey = "\(pendingTitle)|\(pendingArtist)"
        let trackChanged = !pendingTitle.isEmpty && newTrackKey != lastTrackKey

        title = pendingTitle
        artist = pendingArtist
        isPlaying = pendingPlaying
        duration = pendingDuration
        elapsedTime = pendingElapsed
        bundleIdentifier = pendingBundleId
        hasTrack = !(title.isEmpty && artist.isEmpty)
        updateProgressTimer()

        if trackChanged {
            lastTrackKey = newTrackKey
            if isPlaying {
                AppState.shared.triggerSneakPeek()
            }
        }

        // Decode artwork only if changed
        if pendingArtworkData != lastArtworkData {
            lastArtworkData = pendingArtworkData
            let b64 = pendingArtworkData
            Task.detached { [weak self] in
                var img: NSImage? = nil
                if let b64, let d = Data(base64Encoded: b64.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    img = NSImage(data: d)
                }
                await MainActor.run {
                    self?.artwork = img
                }
            }
        }
    }

    private func sendCommand(_ cmd: Int) {
        let bundle = bundleIdentifier
        // Route the command to the app that originated the displayed track
        // when we know it. Apple Music and unknown bundles keep the existing
        // untargeted adapter send.
        if !bundle.isEmpty, bundle != "com.apple.Music",
           !bundle.contains(where: { $0.isWhitespace }) {
            let command = UInt32(cmd)
            Task.detached {
                TargetedMediaRemote.shared.send(command: command, bundleIdentifier: bundle)
            }
            return
        }
        guard let scriptURL, let frameworkPath else { return }
        Task.detached {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            proc.arguments = [scriptURL.path, frameworkPath, "send", String(cmd)]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    func togglePlay() {
        SettingsManager.shared.performHaptic(.generic)
        isPlaying.toggle() // Optimistic update for snappy UI
        updateProgressTimer()
        sendCommand(2)
    }

    func play() {
        SettingsManager.shared.performHaptic(.generic)
        isPlaying = true
        updateProgressTimer()
        sendCommand(0)
    }

    func pause() {
        SettingsManager.shared.performHaptic(.generic)
        isPlaying = false
        updateProgressTimer()
        sendCommand(1)
    }

    func nextTrack() {
        SettingsManager.shared.performHaptic(.generic)
        sendCommand(4)
    }

    func previousTrack() {
        SettingsManager.shared.performHaptic(.generic)
        sendCommand(5)
    }
}

/// Sends MediaRemote transport commands to one specific app by bundle id.
///
/// The system MediaRemote framework is loaded once with `dlopen` and the
/// private `MRMediaRemoteSendCommandToApp` symbol is cached after the first
/// resolution. Any failure (framework or symbol unavailable) is a silent
/// no-op: callers must never fall back to an untargeted command for a known
/// non-Music bundle, because that untargeted routing is what hijacks playback
/// to Apple Music.
private final class TargetedMediaRemote: @unchecked Sendable {
    static let shared = TargetedMediaRemote()

    private typealias SendCommandToApp = @convention(c) (UInt32, CFString) -> Void

    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/MediaRemote.framework/Versions/A/MediaRemote"

    private let lock = NSLock()
    // dlopen handles are never closed, so the framework stays loaded for the
    // lifetime of the process; both the handle and the symbol are resolved
    // once and then only read.
    private var frameworkHandle: UnsafeMutableRawPointer?
    private var sendCommandToApp: SendCommandToApp?
    private var didResolve = false

    private init() {}

    func send(command: UInt32, bundleIdentifier: String) {
        lock.lock()
        if !didResolve {
            didResolve = true
            if let handle = dlopen(Self.frameworkPath, RTLD_NOW) {
                frameworkHandle = handle
                if let symbol = dlsym(handle, "MRMediaRemoteSendCommandToApp") {
                    // The private symbol has no Swift declaration; reinterpret
                    // the raw pointer with its documented C signature.
                    sendCommandToApp = unsafeBitCast(symbol, to: SendCommandToApp.self)
                }
            }
        }
        let sendCommandToApp = sendCommandToApp
        lock.unlock()
        // Call outside the lock: the MediaRemote call can block on XPC.
        sendCommandToApp?(command, bundleIdentifier as CFString)
    }
}
