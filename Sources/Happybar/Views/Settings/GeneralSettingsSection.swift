import AppKit
import SwiftUI

struct GeneralSettingsSection: View {
    @ObservedObject var settings: SettingsManager

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Notch Interaction") {
                ToggleRow(
                    title: "Open on mouse hover",
                    subtitle: "Expand when the pointer reaches the notch.",
                    isOn: $settings.openOnHover
                )
                Divider().opacity(0.35)
                SliderRow(
                    title: "Hover open delay",
                    valueText: String(format: "%.2fs", settings.hoverOpenDelay),
                    value: $settings.hoverOpenDelay,
                    range: 0.0...0.5,
                    step: 0.05
                )
                .disabled(!settings.openOnHover)
                .opacity(settings.openOnHover ? 1.0 : 0.45)
                Divider().opacity(0.35)
                SliderRow(
                    title: "Auto-close delay",
                    valueText: String(format: "%.2fs", settings.hoverCloseDelay),
                    value: $settings.hoverCloseDelay,
                    range: 0.15...1.5,
                    step: 0.05
                )
            }

            SettingsCard(title: "System") {
                ToggleRow(
                    title: "Haptic feedback",
                    subtitle: "Subtle trackpad tap when opening or pressing controls",
                    isOn: $settings.enableHaptics
                )
                Divider().opacity(0.35)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Boot splash animation")
                            .font(.system(size: 13, weight: .medium))
                        Text("Show the terminal boot card effect when Happybar launches.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Replay") {
                        BootSplashWindowController.shared.show()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Toggle("Boot splash animation", isOn: $settings.showBootSplash)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Show Battery in header",
                    subtitle: "Display battery percentage and charging status",
                    isOn: $settings.showBatteryInHeader
                )
                Divider().opacity(0.35)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Low battery alert")
                            .font(.system(size: 13, weight: .medium))
                        Text("Show a reminder at 40% battery.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Test") {
                        BatteryMonitor.shared.previewLowBatteryAlert()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Toggle("Low battery alert", isOn: $settings.lowBatteryAlertEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Show Menu Bar icon",
                    subtitle: "Quick access menu in the macOS top bar",
                    isOn: $settings.showMenuBarIcon
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Hide in Fullscreen",
                    subtitle: "Automatically hide notch over fullscreen videos and apps",
                    isOn: $settings.hideInFullscreen
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Launch at login",
                    subtitle: "Start Happybar automatically when you log in",
                    isOn: $settings.launchAtLogin
                )
            }
        }
    }
}
