import AppKit
import Combine
import Foundation
import HappybarCore

@MainActor
final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()

    @Published var entries: [ClipboardEntry] = []
    @Published var isPaused: Bool = false

    private var history = ClipboardHistory(maxEntries: 20)
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?

    private init() {
        let enabled = SettingsManager.shared.clipboardTrackingEnabled
        isPaused = !enabled
        history = ClipboardHistory(maxEntries: 20)
        entries = history.entries
        captureCurrentIfNeeded()
        if enabled {
            startTimer()
        }
    }

    // MARK: - Tracking control

    func setTrackingEnabled(_ enabled: Bool) {
        SettingsManager.shared.clipboardTrackingEnabled = enabled
        if enabled {
            resumeTracking()
        } else {
            pauseTracking()
        }
    }

    func pauseTracking() {
        isPaused = true
        timer?.invalidate()
        timer = nil
        SettingsManager.shared.clipboardTrackingEnabled = false
    }

    func resumeTracking() {
        isPaused = false
        SettingsManager.shared.clipboardTrackingEnabled = true
        // Reset the baseline so we wait for a new copy instead of capturing
        // the value already present on the pasteboard.
        lastChangeCount = NSPasteboard.general.changeCount
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboard()
            }
        }
        t.tolerance = 0.35
        timer = t
    }

    private func checkPasteboard() {
        guard !isPaused else { return }
        let count = NSPasteboard.general.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        captureCurrent()
    }

    private func captureCurrent() {
        guard !isPaused else { return }
        guard let str = NSPasteboard.general.string(forType: .string) else { return }
        if history.add(str) {
            entries = history.entries
        }
    }

    private func captureCurrentIfNeeded() {
        guard !isPaused else { return }
        guard let str = NSPasteboard.general.string(forType: .string) else { return }
        _ = history.add(str)
        entries = history.entries
        lastChangeCount = NSPasteboard.general.changeCount
    }

    // MARK: - Actions

    func copy(_ entry: ClipboardEntry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        lastChangeCount = NSPasteboard.general.changeCount
        SettingsManager.shared.performHaptic(.generic)
    }

    func remove(_ entry: ClipboardEntry) {
        history.remove(id: entry.id)
        entries = history.entries
    }

    func clear() {
        history.clear()
        entries = history.entries
        SettingsManager.shared.performHaptic(.generic)
    }
}