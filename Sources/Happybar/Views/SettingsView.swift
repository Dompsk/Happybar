import AppKit
import ApplicationServices
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case media = "Media & Live"
    case macbook = "MacBook"
    case shortcuts = "Shortcuts"
    case about = "About"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .media: return "waveform"
        case .macbook: return "laptopcomputer"
        case .shortcuts: return "command"
        case .about: return "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .general: return .blue
        case .media: return .pink
        case .macbook: return .green
        case .shortcuts: return .purple
        case .about: return .orange
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Notch behavior, timing, and startup"
        case .media: return "YouTube Live Activity, sneak peek & visualizer"
        case .macbook: return "Trackpad edge slide, keyboard light & corner actions"
        case .shortcuts: return "Global hotkeys and quick commands"
        case .about: return "Version info and maintenance"
        }
    }
}

private final class SettingsNavState: ObservableObject {
    @Published var selected: SettingsSection = .general
}

private final class DeviceCheckState: ObservableObject {
    @Published var info = DeviceInfo.current
    @Published var checkedAt = Date()

    func recheck() {
        info = DeviceInfo.current
        checkedAt = Date()
    }
}

@MainActor
private final class AccessibilityStatusMonitor: ObservableObject {
    @Published var isTrusted: Bool = AXIsProcessTrusted()
    private var timer: Timer?

    init() {
        startPollingIfNeeded()
    }

    func refresh() {
        let nowTrusted = AXIsProcessTrusted()
        if nowTrusted != isTrusted {
            withAnimation(.easeInOut(duration: 0.25)) {
                isTrusted = nowTrusted
            }
        }
        if nowTrusted {
            stopPolling()
        } else {
            startPollingIfNeeded()
        }
    }

    private func startPollingIfNeeded() {
        guard !isTrusted, timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        t.tolerance = 0.25
        timer = t
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }
}

struct SettingsView: View {
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var nav = SettingsNavState()
    @StateObject private var deviceCheck = DeviceCheckState()
    @StateObject private var trackpad = TrackpadController.shared
    @StateObject private var axStatus = AccessibilityStatusMonitor()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().background(Color.white.opacity(0.08))
            detailPane
        }
        .frame(width: 650, height: 450)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.blue, Color.purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: "rectangle.topthird.inset.filled")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Happybar")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("Notch Utility")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 16)
            .padding(.bottom, 12)

            ForEach(SettingsSection.allCases) { section in
                let isSelected = nav.selected == section
                Button {
                    nav.selected = section
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(section.tint.opacity(isSelected ? 1.0 : 0.2))
                                .frame(width: 24, height: 24)
                            Image(systemName: section.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : section.tint)
                        }
                        Text(section.rawValue)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? Color.white.opacity(0.1) : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Text("v\(AppVersion.current)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
        }
        .padding(.horizontal, 10)
        .frame(width: 185)
        .background(Color.black.opacity(0.18))
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(nav.selected.rawValue)
                        .font(.system(size: 20, weight: .bold))
                    Text(nav.selected.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 2)

                switch nav.selected {
                case .general:
                    generalContent
                case .media:
                    mediaContent
                case .macbook:
                    macbookContent
                case .shortcuts:
                    shortcutsContent
                case .about:
                    aboutContent
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - General

    private var generalContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Notch Interaction") {
                ToggleRow(
                    title: "Open on mouse hover",
                    subtitle: "Automatically expand when moving cursor to the notch",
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

            SettingsCard(title: "Display Mode") {
        Picker("UI Mode", selection: $settings.notchUIMode) {
            ForEach(NotchUIMode.allCases) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        Text("Auto detects whether this Mac has a notch and switches between notch and pill UI.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
    }

    SettingsCard(title: "Appearance & System") {
                ToggleRow(
                    title: "Haptic feedback",
                    subtitle: "Subtle trackpad tap when opening or pressing controls",
                    isOn: $settings.enableHaptics
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Show Battery in header",
                    subtitle: "Display battery percentage and charging status",
                    isOn: $settings.showBatteryInHeader
                )
                Divider().opacity(0.35)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Low battery Notch alert (40%)")
                            .font(.system(size: 13, weight: .medium))
                        Text("Pop up a gentle reminder from the notch when battery drops to 40%")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Test") {
                        BatteryMonitor.shared.previewLowBatteryAlert()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Toggle("", isOn: $settings.lowBatteryAlertEnabled)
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

    // MARK: - Media & Live Activity

    private var mediaContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "When Not Hovering") {
                ToggleRow(
                    title: "Live Activity in collapsed notch",
                    subtitle: "Show mini album art & audio visualizer while YouTube/Music plays",
                    isOn: $settings.showLiveActivity
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Sneak Peek on track change",
                    subtitle: "Briefly display the new song title for 3 seconds",
                    isOn: $settings.showSneakPeek
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Album art ambient glow",
                    subtitle: "Soft colored glow behind artwork in the Media tab",
                    isOn: $settings.showAlbumArtGlow
                )
            }

            SettingsCard(title: "Audio Visualizer Style") {
                HStack(spacing: 14) {
                    Picker("", selection: $settings.visualizerColorMode) {
                        ForEach(VisualizerColorMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    HStack(spacing: 8) {
                        AudioVisualizerView(
                            isPlaying: true,
                            colorMode: settings.visualizerColorMode,
                            barCount: 5
                        )
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black))
                }
            }
        }
    }

    // MARK: - MacBook (Trackpad Edge Slide & Hardware Controls)

    private var macbookContent: some View {
        VStack(spacing: 14) {
            if !axStatus.isTrusted {
                SettingsCard(title: "Accessibility Required") {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ต้องอนุญาตสิทธิ์ Accessibility ให้ Happybar ก่อน")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("ระบบต้องการสิทธิ์นี้เพื่อปรับแสง/เสียง/ไฟคีย์บอร์ดจากการเลื่อนขอบ Trackpad (หากเคยเปิดไว้แล้วให้ลบแล้วเพิ่มใหม่หลังอัปเดต)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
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
                    axStatus.refresh()
                }

            SettingsCard(title: "Trackpad Edge Gestures (MacbookHub)") {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Enable Trackpad Gestures")
                                .font(.system(size: 13, weight: .medium))
                            Circle()
                                .fill(trackpad.isRunning ? Color.green : Color.gray.opacity(0.5))
                                .frame(width: 7, height: 7)
                            Text(trackpad.isRunning ? "Active" : "Off")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(trackpad.isRunning ? .green : .secondary)
                        }
                        Text("Slide along MacBook trackpad edges for Brightness, Volume, Keyboard Backlight & Media")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $trackpad.isEnabled)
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
                    title: "Bottom Center Double-Tap → Play / Pause",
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
                    Picker("", selection: $trackpad.haptics) {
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
                    subtitle: "Keep pointer in place during edge slide (requires Accessibility)",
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

    private func quickHardwareControl(icon: String, label: String, onDown: @escaping () -> Void, onUp: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            HStack(spacing: 6) {
                Button(action: onDown) {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 32, height: 24)
                }
                .buttonStyle(.bordered)
                Button(action: onUp) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 32, height: 24)
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private func cornerPickerRow(_ title: String, corner: Corner) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
            Spacer()
            Picker("", selection: Binding(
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

    // MARK: - Shortcuts

    private var shortcutsContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Global Hotkeys") {
                ToggleRow(
                    title: "Enable global keyboard shortcuts",
                    subtitle: "Control Happybar from any app",
                    isOn: $settings.enableGlobalShortcut
                )
            }

            SettingsCard(title: "Permissions") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility")
                            .font(.system(size: 13, weight: .medium))
                        Text(axStatus.isTrusted ? "Granted — global shortcuts can be used from other apps." : "Not granted — open System Settings to enable global shortcuts.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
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
                ShortcutRow(title: "Toggle Notch Open / Close", keys: ["⌥", "Space"])
                Divider().opacity(0.35)
                ShortcutRow(title: "YouTube & Media", keys: ["⌥", "1"])
                Divider().opacity(0.35)
                ShortcutRow(title: "File Shelf", keys: ["⌥", "2"])
                Divider().opacity(0.35)
                ShortcutRow(title: "Clipboard History", keys: ["⌥", "3"])
                Divider().opacity(0.35)
                ShortcutRow(title: "Recent Downloads", keys: ["⌥", "4"])
                Divider().opacity(0.35)
                ShortcutRow(title: "AirDrop", keys: ["⌥", "5"])
                Divider().opacity(0.35)
                ShortcutRow(title: "Open Settings", keys: ["⌘", ","])
                Divider().opacity(0.35)
                ShortcutRow(title: "Close Notch", keys: ["Esc"])
            }
        }
    }

    // MARK: - About

    private func deviceRow(label: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }

    private var aboutContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Happybar") {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.blue, Color.purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 48, height: 48)
                        Image(systemName: "rectangle.topthird.inset.filled")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Happybar \(AppVersion.current)")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Notch utility for macOS — Media, File Shelf, Clipboard & Downloads.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsCard(title: "This Mac") {
                deviceRow(label: "Device", value: deviceCheck.info.kind.rawValue)
                Divider().opacity(0.35)
                deviceRow(label: "Model", value: deviceCheck.info.modelIdentifier)
                Divider().opacity(0.35)
                deviceRow(label: "Chip", value: deviceCheck.info.chip)
                Divider().opacity(0.35)
                deviceRow(label: "Architecture", value: deviceCheck.info.architecture)
                Divider().opacity(0.35)
                deviceRow(label: "macOS", value: deviceCheck.info.osVersion)
                Divider().opacity(0.35)
                deviceRow(label: "Display", value: deviceCheck.info.displayDescription)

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

                    Spacer()

                    Text("Checked \(deviceCheck.checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
                .padding(.top, 2)
            }

            SettingsCard(title: "Quick Actions") {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("Open Downloads Folder") {
                            let url = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                            if let url { NSWorkspace.shared.open(url) }
                        }
                        .buttonStyle(.bordered)

                        Button("Show App in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack(spacing: 10) {
                        Button("Check for Updates") {
                            UpdateChecker.shared.checkForUpdates(userInitiated: true)
                        }
                        .buttonStyle(.bordered)

                        Button("Uninstall Happybar") {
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
                                let script = """
                                sleep 1
                                LOG=/tmp/happybar_uninstall.log
                                TARGET="\(targetPath)"
                                echo "uninstall started: $TARGET" > $LOG
                                rm -rf "$TARGET" 2>>$LOG
                                if [ -e "$TARGET" ]; then
                                  echo "FAILED to remove $TARGET" >> $LOG
                                  /usr/bin/osascript -e 'display dialog "Happybar could not be removed automatically (permission denied). Please remove it manually from Finder." buttons {"OK"} default button "OK"' >/dev/null 2>&1
                                  exit 1
                                fi
                                /usr/bin/defaults delete com.dompsk.happybar >/dev/null 2>&1 || true
                                rm -rf "$HOME/Library/Application Support/Happybar" \\
                                       "$HOME/Library/Caches/com.dompsk.happybar" \\
                                       "$HOME/Library/Saved Application State/com.dompsk.happybar.savedState" \\
                                       "$HOME/Library/Preferences/com.dompsk.happybar.plist" \\
                                       "$HOME/Library/Containers/com.dompsk.happybar"
                                echo "done" >> $LOG
                                """
                                let task = Process()
                                task.executableURL = URL(fileURLWithPath: "/bin/zsh")
                                task.arguments = ["-c", script]
                                try? task.run()
                                NSApp.terminate(nil)
                            }
                        }
                        .buttonStyle(.bordered)
                        .foregroundStyle(.red)
                    }

                    HStack(spacing: 10) {
                        Button("Reset Defaults") {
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
                        settings.enableGlobalShortcut = true
                        settings.performHaptic(.generic)
                    }
                    .buttonStyle(.bordered)
                }
                }
            }
        }
    }
}

// MARK: - Reusable Setting Components

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                    )
            )
        }
    }
}

private struct ToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

private struct SliderRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer()
            Slider(value: $value, in: range, step: step)
                .frame(width: 150)
            Text(valueText)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }
}

private struct ShortcutRow: View {
    let title: String
    let keys: [String]

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
            Spacer()
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.1))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(Color.white.opacity(0.14), lineWidth: 0.7)
                                )
                        )
                }
            }
        }
    }
}
