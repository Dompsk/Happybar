import AppKit
import SwiftUI
import ApplicationServices

struct MacBookSettingsSection: View {
    @ObservedObject var trackpad: TrackpadController
    @ObservedObject var axStatus: AccessibilityStatusMonitor

    var body: some View {
        VStack(spacing: 14) {
            if !axStatus.isTrusted {
                SettingsCard(title: "Accessibility Required") {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("อนุญาตให้ Happybar ใช้ Accessibility", systemImage: "exclamationmark.triangle")
                            .font(.headline)
                        Text("ใช้สำหรับปรับแสง เสียง และไฟคีย์บอร์ดจากขอบแทร็กแพด หากเปิดสิทธิ์ไว้แล้วแต่ใช้ไม่ได้หลังอัปเดต ให้ลบ Happybar แล้วเพิ่มใหม่")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Settings") {
                            let options = ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary
                            _ = AXIsProcessTrustedWithOptions(options)
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Visual interactive StageView from MacbookHub (Brightness / Keyboard Light / Volume)
            StageView(levelStore: trackpad.levelStore)
                .onAppear {
                    trackpad.levelStore.refresh()
                }

            SettingsCard(title: "Trackpad Gestures") {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Enable edge gestures")
                                .font(.system(size: 13, weight: .medium))
                            Circle()
                                .fill(trackpad.isRunning ? Color.green : Color.gray.opacity(0.5))
                                .frame(width: 7, height: 7)
                            Text(trackpad.isRunning ? "Active" : "Off")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(trackpad.isRunning ? .green : .secondary)
                        }
                        Text("Use the trackpad edges for brightness, volume, keyboard light and playback.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Enable edge gestures", isOn: $trackpad.isEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }

            SettingsCard(title: "Trackpad Edges") {
                ToggleRow(
                    title: trackpad.swapSides ? "Left Edge → Volume" : "Left Edge → Brightness",
                    subtitle: "Slide finger up/down along the left edge",
                    isOn: $trackpad.leftEdgeEnabled
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: trackpad.swapSides ? "Right Edge → Brightness" : "Right Edge → Volume",
                    subtitle: "Slide finger up/down along the right edge",
                    isOn: $trackpad.rightEdgeEnabled
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Top Edge → Keyboard Backlight",
                    subtitle: "Slide finger left/right along the top edge",
                    isOn: $trackpad.topEdgeEnabled
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Bottom Edge → Next / Prev Track",
                    subtitle: "Swipe left/right along the bottom edge",
                    isOn: $trackpad.bottomEdgeEnabled
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Play or pause",
                    subtitle: "Double-tap the middle of the bottom edge",
                    isOn: $trackpad.bottomCentrePlayPause
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Swap Left & Right Sides",
                    subtitle: "Switch Brightness and Volume edges",
                    isOn: $trackpad.swapSides
                )
            }
            .disabled(!trackpad.isEnabled)
            .opacity(trackpad.isEnabled ? 1.0 : 0.45)

            SettingsCard(title: "Feel & Precision") {
                SliderRow(
                    title: "Slide sensitivity",
                    valueText: String(format: "%.1fx", trackpad.sensitivity),
                    value: $trackpad.sensitivity,
                    range: 0.4...2.0,
                    step: 0.1
                )
                Divider().opacity(0.35)
                SliderRow(
                    title: "Edge zone width",
                    valueText: "\(Int(round(trackpad.edgeWidth * 100)))%",
                    value: $trackpad.edgeWidth,
                    range: 0.03...0.10,
                    step: 0.01
                )
                Divider().opacity(0.35)
                HStack {
                    Text("Trackpad haptic ticks")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("Trackpad haptic ticks", selection: $trackpad.haptics) {
                        ForEach(HapticStrength.allCases) { level in
                            Text(level.label).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Freeze cursor while sliding",
                    subtitle: "Keep the pointer in place during edge slides",
                    isOn: $trackpad.pointerHold
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Precise fine steps (¼ step)",
                    subtitle: "Always use Shift+Option fine adjustments",
                    isOn: $trackpad.preciseSliding
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Require Fn or Option key",
                    subtitle: "Prevent accidental edge slides while typing",
                    isOn: $trackpad.requireModifier
                )
            }
            .disabled(!trackpad.isEnabled)
            .opacity(trackpad.isEnabled ? 1.0 : 0.45)

            SettingsCard(title: "Corner Double-Tap Actions") {
                cornerPickerRow("Top-Left Corner", corner: .topLeft)
                Divider().opacity(0.35)
                cornerPickerRow("Top-Right Corner", corner: .topRight)
                Divider().opacity(0.35)
                cornerPickerRow("Bottom-Left Corner", corner: .bottomLeft)
                Divider().opacity(0.35)
                cornerPickerRow("Bottom-Right Corner", corner: .bottomRight)
            }
            .disabled(!trackpad.isEnabled)
            .opacity(trackpad.isEnabled ? 1.0 : 0.45)
        }
    }

    private func cornerPickerRow(_ title: String, corner: Corner) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
            Spacer()
            Picker(title, selection: Binding(
                get: { trackpad.cornerAction(for: corner) },
                set: { trackpad.setCornerAction($0, for: corner) }
            )) {
                ForEach(CornerAction.allCases) { action in
                    Text(action.label).tag(action)
                }
            }
            .labelsHidden()
            .frame(width: 190)
        }
    }
}
