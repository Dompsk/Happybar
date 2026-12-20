import AppKit
import Combine
import Foundation
import os
import SwiftUI

@MainActor
final class NowPlayingController: ObservableObject {
    static let shared = NowPlayingController()

    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var isPlaying: Bool = false
    @Published var artwork: NSImage?
    @Published var dominantColor: Color?
    @Published var hasTrack: Bool = false
    @Published var duration: Double = 0
    @Published var elapsedTime: Double = 0
    @Published var bundleIdentifier: String = ""
    @Published var sleepTimerRemainingSeconds: Int = 0

    var isSleepTimerActive: Bool { sleepTimerRemainingSeconds > 0 }

    var sourceAppName: String? {
        guard !bundleIdentifier.isEmpty,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return appURL.deletingPathExtension().lastPathComponent
    }

    private var sleepTimer: Timer?

    private var process: Process?
    private var pipe: Pipe?
    private var errPipe: Pipe?
    private var buffer = Data()
    private var pendingOutput = Data()
    private var flushTask: Task<Void, Never>?
    private var progressTimer: Timer?
    private var lastTrackKey: String = ""
    private var wakeObserver: NSObjectProtocol?
    private var restartTask: Task<Void, Never>?
    private var watchdogTimer: Timer?
    private var lastChunkAt = Date()
    private var isShutdown = false
    private var streamGeneration: UInt64 = 0
    private var artworkGeneration: UInt64 = 0
    private var artworkTask: Task<Void, Never>?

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
        streamGeneration &+= 1
        artworkGeneration &+= 1
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        progressTimer?.invalidate()
        progressTimer = nil
        sleepTimer?.invalidate()
        sleepTimer = nil
        restartTask?.cancel()
        restartTask = nil
        flushTask?.cancel()
        flushTask = nil
        applyTask?.cancel()
        applyTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        pipe?.fileHandleForReading.readabilityHandler = nil
        errPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        pipe = nil
        errPipe = nil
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
        streamGeneration &+= 1
        restartTask?.cancel()
        restartTask = nil
        flushTask?.cancel()
        flushTask = nil
        pipe?.fileHandleForReading.readabilityHandler = nil
        errPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        pipe = nil
        errPipe = nil
        buffer.removeAll(keepingCapacity: false)
        pendingOutput.removeAll(keepingCapacity: false)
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
        streamGeneration &+= 1
        let generation = streamGeneration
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
        self.errPipe = errPipe
        self.process = proc

        p.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                Task { @MainActor [weak self] in
                    guard let self, self.streamGeneration == generation, !self.isShutdown else { return }
                    self.flushPendingOutput()
                    self.scheduleReconnect()
                }
                return
            }
            Task { @MainActor [weak self] in
                guard let self, self.streamGeneration == generation, !self.isShutdown else { return }
                self.enqueueOutput(data)
            }
        }

        do {
            try proc.run()
        } catch {
            p.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            self.process = nil
            self.pipe = nil
            self.errPipe = nil
            Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").error("NowPlaying: failed to launch adapter: \(error.localizedDescription)")
            scheduleReconnect()
        }
    }

    private func enqueueOutput(_ chunk: Data) {
        lastChunkAt = Date()
        pendingOutput.append(chunk)
        guard flushTask == nil else { return }
        let generation = streamGeneration
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard let self, !Task.isCancelled, self.streamGeneration == generation else { return }
            self.flushPendingOutput()
        }
    }

    private func flushPendingOutput() {
        let chunk = pendingOutput
        pendingOutput.removeAll(keepingCapacity: true)
        flushTask = nil
        if !chunk.isEmpty {
            handleChunk(chunk)
        }
    }

    private func handleChunk(_ chunk: Data) {
        buffer.append(chunk)
        let maxBufferBytes = 16 * 1024 * 1024
        if buffer.count > maxBufferBytes {
            buffer.removeAll(keepingCapacity: false)
            return
        }
        let newline = UInt8(ascii: "\n")
        while let idx = buffer.firstIndex(of: newline) {
            let lineData = buffer[..<idx]
            buffer.removeSubrange(...idx)
            if !lineData.isEmpty, let line = String(data: lineData, encoding: .utf8) {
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
            artworkTask?.cancel()
            artworkGeneration &+= 1
            let gen = artworkGeneration
            artworkTask = Task.detached(priority: .userInitiated) { [weak self] in
                var img: NSImage? = nil
                var domColor: Color? = nil
                if let b64, let d = Data(base64Encoded: b64.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    img = NSImage(data: d)
                    if let img {
                        domColor = Self.extractDominantColor(from: img)
                    }
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled, self.artworkGeneration == gen else { return }
                    self.artwork = img
                    self.dominantColor = domColor
                }
            }
        }
    }

    private func sendCommand(_ cmd: Int) {
        guard !isShutdown, let scriptURL, let frameworkPath else { return }
        let scriptPath = scriptURL.path
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            proc.arguments = [scriptPath, frameworkPath, "send", String(cmd)]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").error("NowPlaying: failed to send command \(cmd): \(error.localizedDescription)")
            }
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

    func seek(to seconds: Double) {
        guard !isShutdown, duration > 0, let scriptURL, let frameworkPath else { return }
        let clamped = max(0, min(seconds, duration))
        elapsedTime = clamped
        let scriptPath = scriptURL.path
        let posStr = String(format: "%.2f", clamped)
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            proc.arguments = [scriptPath, frameworkPath, "seek", posStr]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                Logger(subsystem: "com.dompsk.happybar", category: "nowplaying").error("NowPlaying: failed to seek to \(posStr): \(error.localizedDescription)")
            }
        }
    }

    func skip(by delta: Double) {
        guard duration > 0 else { return }
        SettingsManager.shared.performHaptic(.alignment)
        seek(to: elapsedTime + delta)
    }

    func openSourceApp() {
        guard !bundleIdentifier.isEmpty,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return
        }
        SettingsManager.shared.performHaptic(.generic)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config)
    }

    func setSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        SettingsManager.shared.performHaptic(.alignment)
        guard minutes > 0 else {
            sleepTimerRemainingSeconds = 0
            return
        }
        sleepTimerRemainingSeconds = minutes * 60
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.sleepTimerRemainingSeconds <= 1 {
                    self.sleepTimerRemainingSeconds = 0
                    self.sleepTimer?.invalidate()
                    self.sleepTimer = nil
                    if self.isPlaying {
                        self.pause()
                    }
                } else {
                    self.sleepTimerRemainingSeconds -= 1
                }
            }
        }
        timer.tolerance = 0.25
        sleepTimer = timer
    }

    private nonisolated static func extractDominantColor(from image: NSImage) -> Color? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let sampleSize = 8
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: sampleSize,
            height: sampleSize,
            bitsPerComponent: 8,
            bytesPerRow: sampleSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var rSum: Double = 0
        var gSum: Double = 0
        var bSum: Double = 0
        var weightSum: Double = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            // Prefer vibrant pixels over near-black or pure white
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let weight = 0.25 + sat * 1.5
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            weightSum += weight
        }
        guard weightSum > 0 else { return nil }
        return Color(red: rSum / weightSum, green: gSum / weightSum, blue: bSum / weightSum)
    }
}
