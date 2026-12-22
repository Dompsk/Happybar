import AppKit
import SwiftUI

struct GeneralSettingsSection: View {
    @ObservedObject var settings: SettingsManager
    @ObservedObject private var lineMonitor = LINENotificationMonitor.shared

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
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Keep Awake",
                    subtitle: "Prevent the display from sleeping while Happybar is running",
                    isOn: $settings.keepAwakeEnabled
                )
            }

            SettingsCard(title: "LINE Notifications") {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show LINE messages in the notch")
                            .font(.system(size: 13, weight: .medium))
                        Text("Requires Accessibility permission and LINE banners enabled in macOS Settings.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Preview") {
                        LINENotificationMonitor.shared.sendPreview()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!settings.lineNotificationsEnabled)
                    Toggle("Show LINE messages in the notch", isOn: $settings.lineNotificationsEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .onChange(of: settings.lineNotificationsEnabled) { _, enabled in
                            LINENotificationMonitor.shared.setEnabled(enabled)
                        }
                }

                if settings.lineNotificationsEnabled {
                    Divider().opacity(0.35)
                    HStack(spacing: 8) {
                        Circle()
                            .fill(lineMonitor.isAccessibilityGranted ? (lineMonitor.isNotificationCenterAttached ? Color.green : Color.orange) : Color.red)
                            .frame(width: 7, height: 7)
                        Text(lineStatusText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !lineMonitor.isAccessibilityGranted {
                            Button("Grant Access") {
                                lineMonitor.openAccessibilitySettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    Divider().opacity(0.35)
                    ToggleRow(
                        title: "Show message preview",
                        subtitle: "Turn off to hide message content when sharing your screen.",
                        isOn: $settings.lineShowMessagePreview
                    )
                    Divider().opacity(0.35)
                    SliderRow(
                        title: "Display duration",
                        valueText: String(format: "%.1fs", settings.lineBannerDuration),
                        value: $settings.lineBannerDuration,
                        range: 2.5...8.0,
                        step: 0.5
                    )
                    Divider().opacity(0.35)
                    ToggleRow(
                        title: "Haptic feedback on new message",
                        subtitle: "Subtle trackpad tap when a LINE banner arrives.",
                        isOn: $settings.linePlayHaptic
                    )
                }
            }
        }
    }

    private var lineStatusText: String {
        if !lineMonitor.isAccessibilityGranted {
            return "Accessibility permission required to read LINE banners"
        }
        if !lineMonitor.isNotificationCenterAttached {
            return "Waiting for macOS Notification Center…"
        }
        if let last = lineMonitor.lastDetectedAt {
            return "Listening · Last detected \(last.formatted(date: .omitted, time: .shortened))"
        }
        return "Listening for LINE & Notification Center banners"
    }
}
