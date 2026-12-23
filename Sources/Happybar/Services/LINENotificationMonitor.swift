import AppKit
import ApplicationServices
import Combine
import Foundation
import os

private let lineLog = Logger(subsystem: "com.dompsk.happybar", category: "line-notify")

struct LINEMessageNotification: Identifiable, Equatable {
    let id: UUID
    let sender: String
    let preview: String
    let receivedAt: Date

    init(id: UUID = UUID(), sender: String, preview: String, receivedAt: Date = Date()) {
        self.id = id
        self.sender = sender
        self.preview = preview
        self.receivedAt = receivedAt
    }
}

/// Watches macOS Notification Center (`com.apple.notificationcenterui`) AND LINE's own
/// small floating notification popups (`jp.naver.line.mac`) via Accessibility APIs, with a
/// periodic window scan fallback so messages are caught even when macOS reuses a
/// persistent Notification Center window instead of firing `kAXWindowCreatedNotification`.
@MainActor
final class LINENotificationMonitor: ObservableObject {
    static let shared = LINENotificationMonitor()

    static let lineBundleID = "jp.naver.line.mac"
    private static let notificationCenterBundleID = "com.apple.notificationcenterui"

    @Published private(set) var isAccessibilityGranted: Bool = AXIsProcessTrusted()
    @Published private(set) var isNotificationCenterAttached: Bool = false
    @Published private(set) var lastDetectedAt: Date?

    nonisolated(unsafe) private var ncObserver: AXObserver?
    nonisolated(unsafe) private var ncPID: pid_t = 0
    nonisolated(unsafe) private var ncAppElement: AXUIElement?

    nonisolated(unsafe) private var lineObserver: AXObserver?
    nonisolated(unsafe) private var linePID: pid_t = 0
    nonisolated(unsafe) private var lineAppElement: AXUIElement?

    nonisolated(unsafe) private var pollTimer: Timer?
    private var ncReceivesChanges = false
    private var lineReceivesChanges = false
    private var delayedScanTask: Task<Void, Never>?

    /// Fingerprints currently visible on screen so a static banner never re-triggers.
    private var visibleFingerprints = Set<String>()
    private var lastFingerprint: String = ""
    private var lastEventAt: Date = .distantPast
    private var isEnabled: Bool = false

    private init() {}

    deinit {
        pollTimer?.invalidate()
        if let ncObserver, let ncAppElement {
            AXObserverRemoveNotification(ncObserver, ncAppElement, kAXWindowCreatedNotification as CFString)
            AXObserverRemoveNotification(ncObserver, ncAppElement, kAXLayoutChangedNotification as CFString)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(ncObserver), .defaultMode)
        }
        if let lineObserver, let lineAppElement {
            AXObserverRemoveNotification(lineObserver, lineAppElement, kAXWindowCreatedNotification as CFString)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(lineObserver), .defaultMode)
        }
    }

    func startIfEnabled() {
        setEnabled(SettingsManager.shared.lineNotificationsEnabled)
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            refreshStatusAndAttach()
            startPollTimerIfNeeded()
        } else {
            stop()
        }
    }

    func stop() {
        isEnabled = false
        pollTimer?.invalidate()
        pollTimer = nil
        delayedScanTask?.cancel()
        delayedScanTask = nil
        detachAll()
    }

    func openLINEApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.lineBundleID) else {
            return
        }
        SettingsManager.shared.performHaptic(.generic)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    func sendPreview() {
        AppState.shared.close(force: true, haptic: false)
        let sample = LINEMessageNotification(
            sender: "Alex",
            preview: "เย็นนี้เจอกันกี่โมง? ส่งโลเคชันให้แล้วนะ"
        )
        AppState.shared.triggerLINENotification(sample)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Lifecycle & Polling

    private func startPollTimerIfNeeded() {
        guard pollTimer == nil else { return }
        let observersReady = ncReceivesChanges && (linePID == 0 || lineReceivesChanges)
        let interval: TimeInterval = !isAccessibilityGranted ? 5 : (observersReady ? 3 : 1)
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isEnabled else { return }
                self.pollTimer = nil
                self.refreshStatusAndAttach()
                self.scanCurrentBanners()
                self.startPollTimerIfNeeded()
            }
        }
        t.tolerance = 0.25
        pollTimer = t
    }

    private func refreshStatusAndAttach() {
        let trusted = AXIsProcessTrusted()
        if isAccessibilityGranted != trusted {
            isAccessibilityGranted = trusted
        }
        guard isEnabled, trusted else {
            detachAll()
            return
        }

        // 1. Attach to macOS Notification Center
        if let ncApp = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.notificationCenterBundleID
        ).first {
            let pid = ncApp.processIdentifier
            if ncObserver == nil || ncPID != pid {
                attachNotificationCenter(pid: pid)
            }
        } else {
            detachNotificationCenter()
        }

        // 2. Attach to LINE app (for users who use LINE's built-in popup window)
        if let lineApp = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.lineBundleID
        ).first {
            let pid = lineApp.processIdentifier
            if lineObserver == nil || linePID != pid {
                attachLINEApp(pid: pid)
            }
        } else {
            detachLINEApp()
        }
    }

    private func attachNotificationCenter(pid: pid_t) {
        detachNotificationCenter()

        var newObserver: AXObserver?
        let callback: AXObserverCallback = { _, element, _, _ in
            Task { @MainActor in
                LINENotificationMonitor.shared.scheduleDelayedInspection(of: element, isLINEWindow: false)
            }
        }
        guard AXObserverCreate(pid, callback, &newObserver) == .success, let newObserver else {
            isNotificationCenterAttached = false
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        AXObserverAddNotification(newObserver, appElement, kAXWindowCreatedNotification as CFString, nil)
        ncReceivesChanges = AXObserverAddNotification(newObserver, appElement, kAXLayoutChangedNotification as CFString, nil) == .success
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .defaultMode)

        ncObserver = newObserver
        ncPID = pid
        ncAppElement = appElement
        isNotificationCenterAttached = true
        lineLog.debug("LINENotificationMonitor: attached to NotificationCenter pid=\(pid)")
    }

    private func attachLINEApp(pid: pid_t) {
        detachLINEApp()

        var newObserver: AXObserver?
        let callback: AXObserverCallback = { _, element, _, _ in
            Task { @MainActor in
                LINENotificationMonitor.shared.scheduleDelayedInspection(of: element, isLINEWindow: true)
            }
        }
        guard AXObserverCreate(pid, callback, &newObserver) == .success, let newObserver else {
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        lineReceivesChanges = AXObserverAddNotification(newObserver, appElement, kAXWindowCreatedNotification as CFString, nil) == .success
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .defaultMode)

        lineObserver = newObserver
        linePID = pid
        lineAppElement = appElement
        lineLog.debug("LINENotificationMonitor: attached to LINE pid=\(pid)")
    }

    private func detachAll() {
        detachNotificationCenter()
        detachLINEApp()
        visibleFingerprints.removeAll()
    }

    private func detachNotificationCenter() {
        if let ncObserver, let ncAppElement {
            AXObserverRemoveNotification(ncObserver, ncAppElement, kAXWindowCreatedNotification as CFString)
            AXObserverRemoveNotification(ncObserver, ncAppElement, kAXLayoutChangedNotification as CFString)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(ncObserver), .defaultMode)
        }
        ncReceivesChanges = false
        ncObserver = nil
        ncAppElement = nil
        ncPID = 0
        isNotificationCenterAttached = false
    }

    private func detachLINEApp() {
        if let lineObserver, let lineAppElement {
            AXObserverRemoveNotification(lineObserver, lineAppElement, kAXWindowCreatedNotification as CFString)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(lineObserver), .defaultMode)
        }
        lineReceivesChanges = false
        lineObserver = nil
        lineAppElement = nil
        linePID = 0
    }

    // MARK: - Inspection

    private func scheduleDelayedInspection(of element: AXUIElement, isLINEWindow: Bool) {
        guard isEnabled, SettingsManager.shared.lineNotificationsEnabled else { return }
        // Brief delay lets SwiftUI/AppKit populate static text nodes inside the new banner.
        delayedScanTask?.cancel()
        delayedScanTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard let self, !Task.isCancelled, self.isEnabled else { return }
            if isLINEWindow {
                _ = self.inspectLINEPopupWindow(element)
            } else {
                self.scanCurrentBanners()
            }
        }
    }

    private func scanCurrentBanners() {
        guard isEnabled, SettingsManager.shared.lineNotificationsEnabled, AXIsProcessTrusted() else { return }

        var seenThisPass = Set<String>()

        if let ncAppElement {
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(ncAppElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                for window in windows {
                    if let note = extractNotificationFromWindow(window, trustAsLINEPopup: false) {
                        let fp = "\(note.sender)|\(note.preview)"
                        seenThisPass.insert(fp)
                        if !visibleFingerprints.contains(fp) {
                            emit(note, fingerprint: fp)
                        }
                    }
                }
            }
        }

        if let lineAppElement {
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(lineAppElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                for window in windows {
                    if let note = inspectLINEPopupWindow(window) {
                        seenThisPass.insert("\(note.sender)|\(note.preview)")
                    }
                }
            }
        }

        visibleFingerprints = seenThisPass
    }

    @discardableResult
    private func inspectLINEPopupWindow(_ window: AXUIElement) -> LINEMessageNotification? {
        // Ignore LINE's main chat window — only inspect compact floating popup banners.
        guard let size = windowSize(of: window),
              size.width > 120 && size.width <= 460,
              size.height > 36 && size.height <= 170 else {
            return nil
        }
        guard let note = extractNotificationFromWindow(window, trustAsLINEPopup: true) else {
            return nil
        }
        let fp = "\(note.sender)|\(note.preview)"
        if !visibleFingerprints.contains(fp) {
            emit(note, fingerprint: fp)
        }
        return note
    }

    private func emit(_ notification: LINEMessageNotification, fingerprint: String) {
        let now = Date()
        if fingerprint == lastFingerprint && now.timeIntervalSince(lastEventAt) < 3.0 {
            return
        }
        lastFingerprint = fingerprint
        lastEventAt = now
        lastDetectedAt = now
        AppState.shared.triggerLINENotification(notification)
    }

    // MARK: - AX Tree Extraction

    private func windowSize(of element: AXUIElement) -> CGSize? {
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let axSize = sizeRef else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(axSize as! AXValue, .cgSize, &size) ? size : nil
    }

    private func extractNotificationFromWindow(
        _ root: AXUIElement,
        trustAsLINEPopup: Bool
    ) -> LINEMessageNotification? {
        var collectedTexts: [String] = []
        var sawLINEHint = trustAsLINEPopup
        collectStrings(from: root, depth: 0, maxDepth: 16, texts: &collectedTexts, sawLINE: &sawLINEHint)

        guard sawLINEHint else { return nil }

        let noise: Set<String> = [
            "line", "close", "options", "reply", "show", "more", "clear", "notification center",
            "ตอบกลับ", "ปิด", "ตัวเลือก", "แสดง", "เพิ่มเติม", "ล้าง", "ศูนย์การแจ้งเตือน",
        ]
        let filtered = collectedTexts.filter { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return false }
            let lower = trimmed.lowercased()
            if noise.contains(lower) { return false }
            if lower == "now" || lower == "เมื่อสักครู่" || lower == "ตอนนี้" { return false }
            return true
        }

        guard !filtered.isEmpty else { return nil }

        let sender = String(filtered[0].prefix(60))
        let preview = filtered.count >= 2
            ? String(filtered[1].prefix(120))
            : "มีข้อความใหม่"

        return LINEMessageNotification(sender: sender, preview: preview)
    }

    private func collectStrings(
        from element: AXUIElement,
        depth: Int,
        maxDepth: Int,
        texts: inout [String],
        sawLINE: inout Bool
    ) {
        guard depth <= maxDepth, texts.count < 30 else { return }

        let hintAttrs: [String] = [
            kAXTitleAttribute as String,
            kAXDescriptionAttribute as String,
            kAXValueAttribute as String,
            kAXIdentifierAttribute as String,
            kAXHelpAttribute as String,
        ]

        var role: String?
        var roleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success {
            role = roleRef as? String
        }

        for attr in hintAttrs {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, attr as CFString, &value) == .success,
               let str = value as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let lower = trimmed.lowercased()
                if lower == "line"
                    || lower.contains("jp.naver.line")
                    || lower.hasPrefix("line,")
                    || lower.hasPrefix("line:")
                    || lower.hasPrefix("line ") {
                    sawLINE = true
                }
                if attr != (kAXIdentifierAttribute as String) && attr != (kAXHelpAttribute as String) {
                    // Prefer user-visible text from static text or element title/value
                    if role == (kAXStaticTextRole as String)
                        || attr == (kAXTitleAttribute as String)
                        || attr == (kAXValueAttribute as String) {
                        if !texts.contains(trimmed) {
                            texts.append(trimmed)
                        }
                    }
                }
            }
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children.prefix(32) {
                collectStrings(from: child, depth: depth + 1, maxDepth: maxDepth, texts: &texts, sawLINE: &sawLINE)
            }
        }
    }
}
