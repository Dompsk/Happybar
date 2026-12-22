import AppKit
import ApplicationServices
import Combine
import os
import SwiftUI

private let diagLog = Logger(subsystem: "com.dompsk.happybar", category: "diag")

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: NotchPanel?
    private var settingsWindow: NSWindow?
    private lazy var accessibilityStatus = AccessibilityStatusMonitor()
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var axPollTimer: Timer?

    // Fixed panel size large enough for expanded states + generous shadow bleed so shadows never clip
    private let panelWidth: CGFloat = 920
    private let panelHeight: CGFloat = 580

    func applicationDidFinishLaunching(_ notification: Notification) {
        diagLog.debug("launch AXtrusted=\(AXIsProcessTrusted(), privacy: .public) enableGlobalShortcut=\(SettingsManager.shared.enableGlobalShortcut, privacy: .public) openOnHover=\(SettingsManager.shared.openOnHover, privacy: .public) hoverOpenDelay=\(SettingsManager.shared.hoverOpenDelay, privacy: .public) hoverCloseDelay=\(SettingsManager.shared.hoverCloseDelay, privacy: .public) hideInFullscreen=\(SettingsManager.shared.hideInFullscreen, privacy: .public) notchUIMode=\(SettingsManager.shared.notchUIModeRaw, privacy: .public)")
        NSApp.setActivationPolicy(.accessory)

        setupNotchPanel()
        setupStatusItem()
        setupKeyboardMonitors()
        ensureAccessibilityTrust()
        observeScreenChanges()
        observeSettings()
        TrackpadController.shared.startIfEnabled()
        LINENotificationMonitor.shared.startIfEnabled()
        // Restore persisted Keep Awake state (if enabled in Settings).
        _ = KeepAwakeManager.shared
        ClaudeDesktopMonitor.shared.setEnabled(SettingsManager.shared.claudeDesktopActivityEnabled)
        if SettingsManager.shared.claudeDesktopActivityEnabled {
            ClaudeDesktopMonitor.shared.startIfNeeded()
        }
        installTerminationSignals()
        UpdateChecker.shared.checkForUpdates()
        if SettingsManager.shared.showBootSplash {
            BootSplashWindowController.shared.show()
        }

        // Close any auto-created SwiftUI window, but never the notch, Mini Player, or status bar windows.
        for window in NSApp.windows where window !== panel
            && !(window is MiniPlayerPanel)
            && window.title != "Happybar Settings"
            && !window.className.contains("StatusBar")
        {
            window.orderOut(nil)
            window.close()
        }

        // Release text-field focus when the notch collapses so an invisible
        // collapsed panel never intercepts keyboard input.
        AppState.shared.$isExpanded
            .removeDuplicates()
            .sink { [weak self] expanded in
                guard !expanded, let panel = self?.panel, panel.isKeyWindow else { return }
                panel.makeFirstResponder(nil)
                panel.resignKey()
            }
            .store(in: &cancellables)
    }

    func applicationWillTerminate(_ notification: Notification) {
        axPollTimer?.invalidate()
        axPollTimer = nil
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        // Stop the MediaRemote stream child process so it is not orphaned
        // (SIGTERM/kill loses the singleton deinit, leaving perl streamers behind).
        NowPlayingController.shared.shutdown()
        KeepAwakeManager.shared.releaseAssertion()
        TrackpadController.shared.stop()
        LINENotificationMonitor.shared.stop()
    }

    private var terminationSources: [DispatchSourceSignal] = []

    /// SIGTERM/SIGINT (e.g. `pkill Happybar`) bypass applicationWillTerminate,
    /// so clean up the stream child, caffeinate, and trackpad freeze explicitly before exiting.
    private func installTerminationSignals() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                NowPlayingController.shared.shutdown()
                KeepAwakeManager.shared.releaseAssertion()
                LINENotificationMonitor.shared.stop()
                TrackpadController.shared.stop()
                exit(0)
            }
            source.resume()
            terminationSources.append(source)
        }
    }

    // MARK: - Notch Panel

    private func setupNotchPanel() {
        let panel = NotchPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = .clear
        panel.isMovable = false
        panel.level = .mainMenu + 3
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true
        applyFullscreenBehavior(to: panel)

        let rootView = ContentView(openSettingsAction: { [weak self] in
            self?.openSettings()
        })
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight)
        panel.contentView = hostingView

        positionPanel(panel)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func applyFullscreenBehavior(to panel: NSPanel) {
        let desired: NSWindow.CollectionBehavior = SettingsManager.shared.hideInFullscreen
            ? [.stationary, .canJoinAllSpaces, .ignoresCycle]
            : [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
        if panel.collectionBehavior != desired {
            panel.collectionBehavior = desired
        }
    }

    private func positionPanel(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let x = screen.frame.midX - panelWidth / 2
        let y: CGFloat
        if usePillMode(for: screen) {
            y = screen.visibleFrame.maxY - panelHeight
        } else {
            y = screen.frame.maxY - panelHeight
        }
        let targetFrame = NSRect(x: x, y: y, width: panelWidth, height: panelHeight)
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }

    private func usePillMode(for screen: NSScreen) -> Bool {
        let mode = SettingsManager.shared.notchUIMode
        let hasNotch = screen.safeAreaInsets.top > 0
        switch mode {
        case .pill: return true
        case .notch: return false
        case .auto: return !hasNotch
        }
    }

    private func observeScreenChanges() {
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, let panel = self.panel else { return }
                self.positionPanel(panel)
            }
            .store(in: &cancellables)
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusItem() {
        guard SettingsManager.shared.showMenuBarIcon else { return }
        if statusItem != nil { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Happybar")
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Toggle Notch (⌥Space)", action: #selector(menuToggleNotch), keyEquivalent: "")
        menu.addItem(.separator())

        let mediaMenu = NSMenu()
        mediaMenu.addItem(withTitle: "Play / Pause", action: #selector(menuPlayPause), keyEquivalent: "")
        mediaMenu.addItem(withTitle: "Next Track", action: #selector(menuNextTrack), keyEquivalent: "")
        mediaMenu.addItem(withTitle: "Previous Track", action: #selector(menuPrevTrack), keyEquivalent: "")
        let mediaItem = NSMenuItem(title: "Media Controls", action: nil, keyEquivalent: "")
        mediaItem.submenu = mediaMenu
        menu.addItem(mediaItem)

        let tabsMenu = NSMenu()
        tabsMenu.addItem(withTitle: "YouTube / Media (⌥1)", action: #selector(menuTabYouTube), keyEquivalent: "")
        tabsMenu.addItem(withTitle: "Recent Files (⌥2)", action: #selector(menuTabFiles), keyEquivalent: "")
        tabsMenu.addItem(withTitle: "File Shelf (⌥3)", action: #selector(menuTabShelf), keyEquivalent: "")
        tabsMenu.addItem(withTitle: "Clipboard History (⌥4)", action: #selector(menuTabClipboard), keyEquivalent: "")
        tabsMenu.addItem(withTitle: "AirDrop (⌥5)", action: #selector(menuTabAirDrop), keyEquivalent: "")
        let tabsItem = NSMenuItem(title: "Switch Tab", action: nil, keyEquivalent: "")
        tabsItem.submenu = tabsMenu
        menu.addItem(tabsItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Replay Boot Effect", action: #selector(menuReplayBoot), keyEquivalent: "")
        menu.addItem(withTitle: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Happybar", action: #selector(menuQuit), keyEquivalent: "q")

        for item in menu.items {
            item.target = self
        }
        for item in mediaMenu.items {
            item.target = self
        }
        for item in tabsMenu.items {
            item.target = self
        }

        item.menu = menu
        self.statusItem = item
    }

    private func observeSettings() {
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if let panel = self.panel {
                    self.applyFullscreenBehavior(to: panel)
                    self.positionPanel(panel)
                }
                if SettingsManager.shared.showMenuBarIcon {
                    if self.statusItem == nil { self.setupStatusItem() }
                } else {
                    if let item = self.statusItem {
                        NSStatusBar.system.removeStatusItem(item)
                        self.statusItem = nil
                    }
                }
                ClaudeDesktopMonitor.shared.setEnabled(SettingsManager.shared.claudeDesktopActivityEnabled)
            }
            .store(in: &cancellables)
    }

    // MARK: - Settings Window

    func openSettings() {
        accessibilityStatus.refresh()
        if let win = settingsWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 650, height: 450),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Happybar Settings"
        win.titlebarAppearsTransparent = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.isReleasedWhenClosed = false
        win.center()
        win.contentView = NSHostingView(rootView: SettingsView(axStatus: accessibilityStatus))
        win.delegate = self
        settingsWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        accessibilityStatus.stopPolling()
    }

    // MARK: - Keyboard Shortcuts & Commands

    /// Global keyboard shortcuts silently receive nothing until the process
    /// is trusted for Accessibility. Unsigned/rebuilt binaries lose that
    /// trust on every install, so prompt once at launch and poll until the
    /// user grants it — then re-register the monitors, because event taps
    /// created while untrusted stay silent even after trust is granted.
    private func ensureAccessibilityTrust() {
        guard !AXIsProcessTrusted() else { return }
        diagLog.debug("Accessibility not trusted at launch; prompting user")
        // Key is kAXTrustedCheckOptionPrompt's value, spelled out because the
        // global itself is not concurrency-safe to reference under Swift 6.
        let options = ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        axPollTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, AXIsProcessTrusted() else { return }
                self.axPollTimer?.invalidate()
                self.axPollTimer = nil
                diagLog.debug("Accessibility granted after launch; re-registering keyboard monitors")
                self.reregisterKeyboardMonitors()
            }
        }
        timer.tolerance = 1.0
        axPollTimer = timer
    }

    private func reregisterKeyboardMonitors() {
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        setupKeyboardMonitors()
    }

    private func setupKeyboardMonitors() {
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleKeyEvent(event, isGlobal: true)
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleKeyEvent(event, isGlobal: false) == true {
                return nil
            }
            return event
        }
    }

    @discardableResult
    private func handleKeyEvent(_ event: NSEvent, isGlobal: Bool) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        // Containment, not equality: Caps Lock / Shift / Fn add extra bits to
        // `flags`, and an exact `flags == .option` match silently drops the
        // shortcut whenever any of them happened to be active.
        let optionShortcut = flags.contains(.option) && !flags.contains(.command) && !flags.contains(.control)
        let commandShortcut = flags.contains(.command) && !flags.contains(.option) && !flags.contains(.control)

        if flags.contains(.option) || event.keyCode == 53 || (flags.contains(.command) && event.charactersIgnoringModifiers == ",") {
            diagLog.debug("keyEvent candidate keyCode=\(event.keyCode, privacy: .public) flagsRaw=\(flags.rawValue, privacy: .public) isGlobal=\(isGlobal, privacy: .public) enableGlobalShortcut=\(SettingsManager.shared.enableGlobalShortcut, privacy: .public) expanded=\(AppState.shared.isExpanded, privacy: .public) tab=\(TabCoordinator.shared.currentTab.rawValue, privacy: .public) frontmost=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?", privacy: .public)")
        }

        if SettingsManager.shared.enableGlobalShortcut && optionShortcut {
            switch event.keyCode {
            case 49: // Option + Space -> Toggle Notch
                AppState.shared.toggle()
                return true
            case 18: // Option + 1 -> YouTube
                TabCoordinator.shared.currentTab = .youtube
                AppState.shared.open(haptic: true)
                return true
            case 19: // Option + 2 -> Files
                TabCoordinator.shared.currentTab = .files
                AppState.shared.open(haptic: true)
                return true
            case 20: // Option + 3 -> Shelf
                TabCoordinator.shared.currentTab = .shelf
                AppState.shared.open(haptic: true)
                return true
            case 21: // Option + 4 -> Clipboard
                TabCoordinator.shared.currentTab = .clipboard
                AppState.shared.open(haptic: true)
                panel?.makeKey()
                return true
            case 23: // Option + 5 -> AirDrop
                TabCoordinator.shared.currentTab = .airdrop
                AppState.shared.open(haptic: true)
                return true
            default:
                break
            }
        }

        if !isGlobal {
            if commandShortcut && event.charactersIgnoringModifiers == "," {
                openSettings()
                return true
            }
            if let panel, (event.window ?? NSApp.keyWindow) === panel,
               AppState.shared.isExpanded, TabCoordinator.shared.currentTab == .clipboard {
                if commandShortcut && event.charactersIgnoringModifiers?.lowercased() == "f" {
                    NotificationCenter.default.post(name: .clipboardFind, object: nil)
                    return true
                }
                if event.keyCode == 53 {
                    NotificationCenter.default.post(name: .clipboardEscape, object: nil)
                    return true
                }
            }
            if event.keyCode == 53 && AppState.shared.isExpanded { // Esc
                AppState.shared.close(force: true, haptic: true)
                return true
            }
        }

        return false
    }

    // MARK: - Menu Actions

    @objc private func menuToggleNotch() { AppState.shared.toggle() }
    @objc private func menuPlayPause() { NowPlayingController.shared.togglePlay() }
    @objc private func menuNextTrack() { NowPlayingController.shared.nextTrack() }
    @objc private func menuPrevTrack() { NowPlayingController.shared.previousTrack() }

    @objc private func menuTabYouTube() {
        TabCoordinator.shared.currentTab = .youtube
        AppState.shared.open(haptic: true)
    }

    @objc private func menuTabShelf() {
        TabCoordinator.shared.currentTab = .shelf
        AppState.shared.open(haptic: true)
    }

    @objc private func menuTabClipboard() {
        TabCoordinator.shared.currentTab = .clipboard
        AppState.shared.open(haptic: true)
    }

    @objc private func menuTabAirDrop() {
        TabCoordinator.shared.currentTab = .airdrop
        AppState.shared.open(haptic: true)
    }

    @objc private func menuTabFiles() {
        TabCoordinator.shared.currentTab = .files
        AppState.shared.open(haptic: true)
    }

    @objc private func menuReplayBoot() { BootSplashWindowController.shared.show() }
    @objc private func menuOpenSettings() { openSettings() }
    @objc private func menuQuit() {
        KeepAwakeManager.shared.releaseAssertion()
        NSApp.terminate(nil)
    }
}
