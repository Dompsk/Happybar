import Combine
import Foundation
import ServiceManagement
import SwiftUI

enum VisualizerColorMode: String, CaseIterable, Identifiable {
    case accent = "Accent"
    case rainbow = "Rainbow"
    case white = "White"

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
    @AppStorage("showMenuBarIcon") var showMenuBarIcon: Bool = true
    @AppStorage("showBatteryInHeader") var showBatteryInHeader: Bool = true
    @AppStorage("hideInFullscreen") var hideInFullscreen: Bool = false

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
                print("LaunchAtLogin error: \(error)")
            }
            objectWillChange.send()
        }
    }

    // Media & Live Activity (when not hovering)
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

    // Shortcuts
    @AppStorage("enableGlobalShortcut") var enableGlobalShortcut: Bool = true

    private init() {}

    func performHaptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
        guard enableHaptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
    }
}
