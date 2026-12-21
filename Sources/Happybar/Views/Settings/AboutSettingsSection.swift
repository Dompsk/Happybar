import AppKit
import SwiftUI

@MainActor
final class DeviceCheckState: ObservableObject {
    @Published var info = DeviceInfo.current
    @Published var checkedAt = Date()

    func recheck() {
        info = DeviceInfo.current
        checkedAt = Date()
    }
}

struct AboutSettingsSection: View {
    @ObservedObject var settings: SettingsManager
    @ObservedObject var deviceCheck: DeviceCheckState

    private func deviceRow(label: String, value: String) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private func actionButton(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Text(title)
                .frame(maxWidth: .infinity)
                .foregroundStyle(role == .destructive ? Color.red : Color.primary)
        }
        .buttonStyle(.bordered)
    }

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "This Mac") {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                    deviceRow(label: "Device", value: deviceCheck.info.kind.rawValue)
                    deviceRow(label: "Model", value: deviceCheck.info.modelIdentifier)
                    deviceRow(label: "Chip", value: deviceCheck.info.chip)
                    deviceRow(label: "Architecture", value: deviceCheck.info.architecture)
                    deviceRow(label: "macOS", value: deviceCheck.info.osVersion)
                    deviceRow(label: "Display", value: deviceCheck.info.displayDescription)
                }
                .font(.callout)

                Divider()
                HStack(spacing: 10) {
                    Button("Re-check") {
                        deviceCheck.recheck()
                        settings.performHaptic(.generic)
                    }
                    .buttonStyle(.bordered)

                    Button("Copy Report") {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(deviceCheck.info.reportText, forType: .string)
                        settings.performHaptic(.generic)
                    }
                    .buttonStyle(.bordered)

                    Spacer(minLength: 4)

                    Text("Checked \(deviceCheck.checkedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .help(deviceCheck.checkedAt.formatted())
                }
                .controlSize(.small)
            }

            SettingsCard(title: "Quick Actions") {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        actionButton("Open Downloads") {
                            if let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                                NSWorkspace.shared.open(folder)
                            }
                        }
                        actionButton("Show App in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        }
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        actionButton("Reset Defaults", action: resetDefaults)
                        actionButton("Uninstall Happybar…", role: .destructive, action: uninstallHappybar)
                    }
                }
            }
        }
    }

    private func resetDefaults() {
        settings.aiActivityEnabled = true
        settings.recordAIActivityHistory = true
        settings.showNotchOSD = true
        settings.animateAIMascots = true
        settings.showAIQuota = true
        settings.hiddenAIProviders = ""
        settings.aiBannerStyle = .compact
        settings.openOnHover = true
        settings.hoverOpenDelay = 0.12
        settings.hoverCloseDelay = 0.45
        settings.enableHaptics = true
        settings.showMenuBarIcon = true
        settings.showBatteryInHeader = true
        settings.hideInFullscreen = false
        settings.showLiveActivity = true
        settings.showSneakPeek = true
        settings.showAlbumArtGlow = true
        settings.visualizerColorMode = .rainbow
        settings.appTheme = .pureBlack
        settings.themeBorderGlow = true
        settings.notchGlassEnabled = false
        settings.notchGlassOpacity = 0.70
        settings.notchGlassHeight = 0.55
        settings.notchGlassRimHighlight = true
        settings.notchGlassDisabledTabs = ""
        settings.enableGlobalShortcut = true
        settings.performHaptic(.generic)
    }

    private func uninstallHappybar() {
        let alert = NSAlert()
        alert.messageText = "Uninstall Happybar?"
        alert.informativeText = "This will remove Happybar (at \(Bundle.main.bundleURL.path)) and delete its local data, preferences and login item. This action cannot be undone."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            // Remove the login item now; the detached script
            // below runs after this process exits so deleted
            // preferences are not rewritten on termination.
            SettingsManager.shared.unregisterLaunchAtLogin()

            let targetPath = Bundle.main.bundleURL.path
            let logPath = FileManager.default.temporaryDirectory
                .appendingPathComponent("happybar_uninstall_\(UUID().uuidString).log").path
            let script = """
            sleep 1
            TARGET="$1"
            LOG="$2"
            echo "uninstall started: $TARGET" > "$LOG"
            rm -rf "$TARGET" 2>>"$LOG"
            if [ -e "$TARGET" ]; then
              echo "FAILED to remove $TARGET" >> "$LOG"
              /usr/bin/osascript -e 'display dialog "Happybar could not be removed automatically (permission denied). Please remove it manually from Finder." buttons {"OK"} default button "OK"' >/dev/null 2>&1
              exit 1
            fi
            /usr/bin/defaults delete com.dompsk.happybar >/dev/null 2>&1 || true
            rm -rf "$HOME/Library/Application Support/Happybar" \\
                   "$HOME/Library/Caches/com.dompsk.happybar" \\
                   "$HOME/Library/Saved Application State/com.dompsk.happybar.savedState" \\
                   "$HOME/Library/Preferences/com.dompsk.happybar.plist" \\
                   "$HOME/Library/Containers/com.dompsk.happybar"
            echo "done" >> "$LOG"
            """
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/bin/zsh")
            task.arguments = ["-c", script, "--", targetPath, logPath]
            try? task.run()
            NSApp.terminate(nil)
        }
    }
}
