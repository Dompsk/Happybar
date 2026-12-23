import Combine
import Foundation
import os
import ServiceManagement
import SwiftUI

enum NotchUIMode: String, CaseIterable, Identifiable {
    case auto = "Auto"
    case notch = "Notch"
    case pill = "Pill"

    var id: String { rawValue }
}

enum VisualizerColorMode: String, CaseIterable, Identifiable {
    case theme = "Theme"
    case accent = "Accent"
    case rainbow = "Rainbow"
    case white = "White"

    var id: String { rawValue }
}

enum AIBannerStyle: String, CaseIterable, Identifiable {
    case compact = "Compact"
    case slim = "Slim"

    var id: String { rawValue }
}

@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    // General
    @AppStorage("openOnHover") var openOnHover: Bool = true
    @AppStorage("hoverOpenDelay") var hoverOpenDelay: Double = 0.12
    @AppStorage("hoverCloseDelay") var hoverCloseDelay: Double = 0.45
    @AppStorage("enableHaptics") var enableHaptics: Bool = true
    @AppStorage("showBootSplash") var showBootSplash: Bool = true
    @AppStorage("showMenuBarIcon") var showMenuBarIcon: Bool = true
    @AppStorage("showBatteryInHeader") var showBatteryInHeader: Bool = true
    @AppStorage("lowBatteryAlertEnabled") var lowBatteryAlertEnabled: Bool = true
    @AppStorage("lowBatteryThreshold") var lowBatteryThreshold: Int = 40
    @AppStorage("hideInFullscreen") var hideInFullscreen: Bool = false
    @AppStorage("notchUIMode") var notchUIModeRaw: String = NotchUIMode.auto.rawValue
    @AppStorage("appTheme") var appThemeRaw: String = HappybarTheme.pureBlack.rawValue
    @AppStorage("themeBorderGlow") var themeBorderGlow: Bool = true

    // Apple Glass translucent lower-notch backdrop (independent of Theme)
    @AppStorage("notchGlassEnabled") var notchGlassEnabled: Bool = false
    @AppStorage("notchGlassOpacity") var notchGlassOpacity: Double = 0.70
    @AppStorage("notchGlassHeight") var notchGlassHeight: Double = 0.55
    @AppStorage("notchGlassRimHighlight") var notchGlassRimHighlight: Bool = true
    @AppStorage("notchGlassDisabledTabs") var notchGlassDisabledTabs: String = ""

    func isGlassEnabled(for tab: AppTab) -> Bool {
        guard notchGlassEnabled else { return false }
        return !notchGlassDisabledTabs.split(separator: ",").contains(Substring(tab.rawValue))
    }

    func setGlassEnabled(_ enabled: Bool, for tab: AppTab) {
        var disabled = Set(notchGlassDisabledTabs.split(separator: ",").map(String.init))
        if enabled { disabled.remove(tab.rawValue) } else { disabled.insert(tab.rawValue) }
        notchGlassDisabledTabs = disabled.sorted().joined(separator: ",")
        objectWillChange.send()
    }

    var appTheme: HappybarTheme {
        get { HappybarTheme(rawValue: appThemeRaw) ?? .pureBlack }
        set {
            appThemeRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    var notchUIMode: NotchUIMode {
        get { NotchUIMode(rawValue: notchUIModeRaw) ?? .auto }
        set {
            notchUIModeRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                Logger(subsystem: "com.dompsk.happybar", category: "settings").error("LaunchAtLogin error: \(error.localizedDescription)")
            }
            objectWillChange.send()
        }
    }

    // Media & Live Activity (when not hovering)
    @AppStorage("showNotchOSD") var showNotchOSD = true
    @AppStorage("showLiveActivity") var showLiveActivity: Bool = true
    @AppStorage("showSneakPeek") var showSneakPeek: Bool = true
    @AppStorage("showAlbumArtGlow") var showAlbumArtGlow: Bool = true
    @AppStorage("visualizerColorMode") var visualizerColorModeRaw: String = VisualizerColorMode.rainbow.rawValue

    var visualizerColorMode: VisualizerColorMode {
        get { VisualizerColorMode(rawValue: visualizerColorModeRaw) ?? .rainbow }
        set {
            visualizerColorModeRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    // AI activity
    @AppStorage("recordAIActivityHistory") var recordAIActivityHistory = true
    @AppStorage("aiActivityEnabled") var aiActivityEnabled = true
    @AppStorage("claudeDesktopActivityEnabled") var claudeDesktopActivityEnabled = true
    @AppStorage("animateAIMascots") var animateAIMascots = true
    @AppStorage("quotaAlertThreshold") var quotaAlertThreshold = 0
    @AppStorage("showAIQuota") var showAIQuota = true
    @AppStorage("hiddenAIProviders") var hiddenAIProviders = ""
    @AppStorage("aiBannerStyle") var aiBannerStyleRaw: String = AIBannerStyle.compact.rawValue

    var aiBannerStyle: AIBannerStyle {
        get { AIBannerStyle(rawValue: aiBannerStyleRaw) ?? .compact }
        set {
            aiBannerStyleRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    func showsAIProvider(_ provider: AIProvider) -> Bool {
        !hiddenAIProviders.split(separator: ",").contains(Substring(provider.rawValue))
    }

    func setAIProvider(_ provider: AIProvider, visible: Bool) {
        var hidden = Set(hiddenAIProviders.split(separator: ",").map(String.init))
        if visible { hidden.remove(provider.rawValue) } else { hidden.insert(provider.rawValue) }
        hiddenAIProviders = hidden.sorted().joined(separator: ",")
    }

    // Shortcuts
    @AppStorage("enableGlobalShortcut") var enableGlobalShortcut: Bool = true

    @AppStorage("tabOrder") private var tabOrder = ""

    var orderedTabs: [AppTab] {
        let saved = tabOrder.split(separator: ",").compactMap { AppTab(rawValue: String($0)) }
        var seen = Set<AppTab>()
        return (saved + AppTab.allCases).filter { seen.insert($0).inserted }
    }

    var visibleTabs: [AppTab] { orderedTabs.filter(isTabVisible) }

    func moveVisibleTab(_ tab: AppTab, to index: Int) {
        var visible = visibleTabs
        guard let old = visible.firstIndex(of: tab), visible.indices.contains(index), old != index else { return }
        visible.remove(at: old)
        visible.insert(tab, at: index)
        var reordered = visible.makeIterator()
        let order = orderedTabs.map { item in
            isTabVisible(item) ? (reordered.next() ?? item) : item
        }
        tabOrder = order.map(\.rawValue).joined(separator: ",")
    }

    // Tab visibility (comma-separated hidden tab raw values)
    @AppStorage("hiddenTabs") var hiddenTabs: String = "" {
        didSet {
            guard hiddenTabs != oldValue else { return }
            if !isTabVisible(TabCoordinator.shared.currentTab) {
                TabCoordinator.shared.currentTab = visibleTabs.first ?? .youtube
            }
        }
    }

    func isTabVisible(_ tab: AppTab) -> Bool {
        !hiddenTabs.split(separator: ",").map(String.init).contains(tab.rawValue)
    }

    func setTabVisible(_ tab: AppTab, visible: Bool) {
        var hidden = Set(hiddenTabs.split(separator: ",").map(String.init))
        if visible {
            hidden.remove(tab.rawValue)
        } else {
            hidden.insert(tab.rawValue)
        }
        // Always keep at least YouTube visible.
        if hidden.count >= AppTab.allCases.count {
            hidden.remove(AppTab.youtube.rawValue)
        }
        hiddenTabs = hidden.sorted().joined(separator: ",")
    }

    // Clipboard
    @AppStorage("clipboardTrackingEnabled") var clipboardTrackingEnabled: Bool = true

    // Keep Awake (prevent display sleep)
    @AppStorage("keepAwakeEnabled") var keepAwakeEnabled: Bool = false {
        didSet {
            guard keepAwakeEnabled != oldValue else { return }
            if keepAwakeEnabled {
                KeepAwakeManager.shared.activate(showOSD: true)
            } else {
                KeepAwakeManager.shared.deactivate(showOSD: true)
            }
        }
    }

    // Convenience aliases for Keep Awake state (persisted under the same key).
    var keepAwake: Bool {
        get { keepAwakeEnabled }
        set { keepAwakeEnabled = newValue }
    }
    var keepAwakeOn: Bool {
        get { keepAwakeEnabled }
        set { keepAwakeEnabled = newValue }
    }
    var keepAwakeMode: Bool {
        get { keepAwakeEnabled }
        set { keepAwakeEnabled = newValue }
    }
    var preventSleep: Bool {
        get { keepAwakeEnabled }
        set { keepAwakeEnabled = newValue }
    }
    var keepDisplayAwake: Bool {
        get { keepAwakeEnabled }
        set { keepAwakeEnabled = newValue }
    }

    // LINE Notifications
    @AppStorage("lineNotificationsEnabled") var lineNotificationsEnabled: Bool = true
    @AppStorage("lineShowMessagePreview") var lineShowMessagePreview: Bool = true
    @AppStorage("lineBannerDuration") var lineBannerDuration: Double = 4.5
    @AppStorage("linePlayHaptic") var linePlayHaptic: Bool = true

    private init() {}

    /// Best-effort removal of the Launch at Login item (used by Uninstall).
    /// Does not throw: uninstall proceeds even if this fails.
    func unregisterLaunchAtLogin() {
        do {
            try SMAppService.mainApp.unregister()
        } catch {
            Logger(subsystem: "com.dompsk.happybar", category: "settings").debug("LaunchAtLogin unregister skipped: \(error.localizedDescription)")
        }
        objectWillChange.send()
    }

    func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
        guard enableHaptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
    }
}
