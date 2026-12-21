import AppKit
import SwiftUI
import ApplicationServices

struct ShortcutsSettingsSection: View {
    @ObservedObject var settings: SettingsManager
    @ObservedObject var axStatus: AccessibilityStatusMonitor

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Global Hotkeys") {
                ToggleRow(
                    title: "Enable global keyboard shortcuts",
                    subtitle: "Control Happybar from any app",
                    isOn: $settings.enableGlobalShortcut
                )
            }

            SettingsCard(title: "Permissions") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Accessibility")
                        .font(.system(size: 13, weight: .medium))
                    Text(axStatus.isTrusted ? "Granted. Shortcuts work across apps." : "Allow Happybar in System Settings to use shortcuts across apps.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button("Request Permission") {
                        // Key is kAXTrustedCheckOptionPrompt's value (global is
                        // not concurrency-safe to reference under Swift 6).
                        let options = ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary
                        _ = AXIsProcessTrustedWithOptions(options)
                    }
                    .buttonStyle(.bordered)
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }

            SettingsCard(title: "Command Reference") {
                VStack(spacing: 6) {
                    ShortcutRow(title: "Toggle notch", keys: ["⌥", "Space"])
                    ShortcutRow(title: "YouTube & Media", keys: ["⌥", "1"])
                    ShortcutRow(title: "Recent Downloads", keys: ["⌥", "2"])
                    ShortcutRow(title: "File Shelf", keys: ["⌥", "3"])
                    ShortcutRow(title: "Clipboard History", keys: ["⌥", "4"])
                    ShortcutRow(title: "AirDrop", keys: ["⌥", "5"])
                    ShortcutRow(title: "Open Settings", keys: ["⌘", ","])
                    ShortcutRow(title: "Close Notch", keys: ["Esc"])
                }
            }
        }
    }
}
