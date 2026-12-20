import AppKit
import ApplicationServices
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case media = "Media & Live"
    case ai = "AI Activity"
    case macbook = "MacBook"
    case shortcuts = "Shortcuts"
    case about = "About"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .media: return "waveform"
        case .ai: return "sparkle.magnifyingglass"
        case .macbook: return "laptopcomputer"
        case .shortcuts: return "command"
        case .about: return "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .general: return .blue
        case .media: return .pink
        case .ai: return .mint
        case .macbook: return .green
        case .shortcuts: return .purple
        case .about: return .orange
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Notch behavior, timing, and startup"
        case .media: return "YouTube Live Activity, sneak peek & visualizer"
        case .ai: return "Agent notifications in the notch"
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
    nonisolated(unsafe) private var timer: Timer?

    init() {
        startPollingIfNeeded()
    }

    deinit {
        timer?.invalidate()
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

    func stopPolling() {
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

    private var theme: HappybarTheme { settings.appTheme }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().background(theme.isTerminal ? theme.border : Color.white.opacity(0.08))
            detailPane
        }
        .frame(width: 650, height: 470)
        .background(theme.isTerminal ? theme.canvas : Color(NSColor.windowBackgroundColor))
        .onAppear { axStatus.refresh() }
        .onDisappear { axStatus.stopPolling() }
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
                        .font(theme.font(size: 14, weight: .bold))
                        .foregroundStyle(theme.isTerminal ? theme.textPrimary : .primary)
                    Text(theme.isTerminal ? theme.rawValue : "Notch Utility")
                        .font(theme.font(size: 10.5))
                        .foregroundStyle(theme.isTerminal ? theme.accentPrimary : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 16)
            .padding(.bottom, 12)

            ForEach(SettingsSection.allCases) { section in
                let isSelected = nav.selected == section
                let sectionTint = theme.isTerminal ? theme.accentPrimary : section.tint
                Button {
                    nav.selected = section
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(sectionTint.opacity(isSelected ? 1.0 : 0.2))
                                .frame(width: 24, height: 24)
                            Image(systemName: section.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(isSelected ? (theme.isTerminal ? theme.canvas : .white) : sectionTint)
                        }
                        Text(section.rawValue)
                            .font(theme.font(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? (theme.isTerminal ? theme.textPrimary : .primary) : (theme.isTerminal ? theme.textSecondary : .secondary))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? (theme.isTerminal ? theme.surfaceElevated : Color.white.opacity(0.1)) : Color.clear)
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
        .frame(width: 196)
        .background(theme.isTerminal ? theme.surface : Color.black.opacity(0.18))
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(nav.selected.rawValue)
                            .font(.system(size: 20, weight: .bold))
                        if nav.selected == .about {
                            Text("Happybar · Version \(AppVersion.current)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(nav.selected.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if nav.selected == .about {
                        Spacer()
                        Button("Check for Updates") {
                            UpdateChecker.shared.checkForUpdates(userInitiated: true)
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.bottom, 2)

                switch nav.selected {
                case .general:
                    generalContent
                case .media:
                    mediaContent
                case .ai:
                    aiContent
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

    private var aiContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Notifications") {
                Toggle(isOn: $settings.aiActivityEnabled) {
                    Text("Show AI activity in the notch").frame(maxWidth: .infinity, alignment: .leading)
                }
                Toggle(isOn: $settings.claudeDesktopActivityEnabled) {
                    Text("Claude desktop app activity").frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: settings.claudeDesktopActivityEnabled) { _, newValue in
                    ClaudeDesktopMonitor.shared.setEnabled(newValue)
                }
                Divider()
                Toggle(isOn: $settings.animateAIMascots) {
                    Text("Animate mascots").frame(maxWidth: .infinity, alignment: .leading)
                }
                    .disabled(!settings.aiActivityEnabled)
                Toggle(isOn: $settings.showAIQuota) {
                    Text("Show five-hour quota").frame(maxWidth: .infinity, alignment: .leading)
                }
                    .disabled(!settings.aiActivityEnabled)
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Banner style")
                            .font(.system(size: 13, weight: .medium))
                        Text("Compact drops neatly below the notch; Slim stays inline with the menu bar.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Banner style", selection: $settings.aiBannerStyle) {
                        ForEach(AIBannerStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 140)
                }
                .disabled(!settings.aiActivityEnabled)
            }

            SettingsCard(title: "Agents") {
                ForEach(AIProvider.allCases, id: \.self) { provider in
                    HStack {
                        Text(provider.name)
                        Spacer()
                        Button("Preview") { AIActivityMonitor.shared.playPreview(provider) }
                            .controlSize(.small)
                            .disabled(!settings.showsAIProvider(provider))
                            .accessibilityLabel("Preview \(provider.name) activity")
                        Toggle("Show \(provider.name)", isOn: Binding(
                            get: { settings.showsAIProvider(provider) },
                            set: { settings.setAIProvider(provider, visible: $0) }
                        ))
                        .labelsHidden()
                    }
                }
            }
            .disabled(!settings.aiActivityEnabled)
        }
        .toggleStyle(.switch)
    }

    // MARK: - General

    private var generalContent: some View {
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

            SettingsCard(title: "Theme") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(HappybarTheme.allCases) { preset in
                        ThemeSwatchButton(
                            preset: preset,
                            isSelected: settings.appTheme == preset
                        ) {
                            settings.performHaptic(.alignment)
                            withAnimation(.easeInOut(duration: 0.22)) {
                                settings.appTheme = preset
                            }
                        }
                    }
                }
                if settings.appTheme.isTerminal {
                    Divider().opacity(0.35)
                    ToggleRow(
                        title: "Subtle bottom accent border",
                        subtitle: "Soft theme-tinted hairline along the bottom edge of the notch.",
                        isOn: $settings.themeBorderGlow
                    )
                }
            }

            SettingsCard(title: "Apple Glass") {
                HStack(alignment: .center, spacing: 12) {
                    GlassPreviewBadge(
                        theme: settings.appTheme,
                        isEnabled: settings.notchGlassEnabled,
                        clarity: settings.notchGlassOpacity,
                        glassHeight: settings.notchGlassHeight,
                        rimHighlight: settings.notchGlassRimHighlight
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Translucent lower glass")
                            .font(.system(size: 13, weight: .medium))
                        Text("Seamless solid black at the top notch, fading into frosted Apple Glass below. Works with any theme.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Translucent lower glass", isOn: $settings.notchGlassEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                if settings.notchGlassEnabled {
                    Divider().opacity(0.35)
                    SliderRow(
                        title: "Smoked glass tint",
                        valueText: "\(Int((settings.notchGlassOpacity * 100).rounded()))%",
                        value: $settings.notchGlassOpacity,
                        range: 0.20...0.95,
                        step: 0.05
                    )
                    Divider().opacity(0.35)
                    SliderRow(
                        title: "Glass height",
                        valueText: "\(Int((settings.notchGlassHeight * 100).rounded()))%",
                        value: $settings.notchGlassHeight,
                        range: 0.25...0.85,
                        step: 0.05
                    )
                    Divider().opacity(0.35)
                    ToggleRow(
                        title: "Specular glass rim",
                        subtitle: "Soft light reflection along the lower curved glass edge.",
                        isOn: $settings.notchGlassRimHighlight
                    )
                    Divider().opacity(0.35)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Apply glass on tabs")
                            .font(.system(size: 12.5, weight: .medium))
                        HStack(spacing: 6) {
                            ForEach(AppTab.allCases) { tab in
                                let active = settings.isGlassEnabled(for: tab)
                                Button {
                                    settings.performHaptic(.alignment)
                                    settings.setGlassEnabled(!active, for: tab)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: tab.icon)
                                            .font(.system(size: 10.5))
                                        Text(tab.rawValue)
                                            .font(theme.font(size: 10.5, weight: active ? .semibold : .regular))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(active ? (theme.isTerminal ? theme.accentPrimary : .white) : .secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule().fill(active ? theme.accentPrimary.opacity(0.22) : Color.white.opacity(0.05))
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            active ? theme.accentPrimary.opacity(0.65) : Color.white.opacity(0.10),
                                            lineWidth: 0.8
                                        )
                                    )
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            SettingsCard(title: "Display Mode") {
                Picker("Display mode", selection: $settings.notchUIMode) {
                    ForEach(NotchUIMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Auto uses the notch when available and a pill on other displays.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            SettingsCard(title: "Appearance & System") {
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

    // MARK: - Media & Live Activity

    private var mediaContent: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Playback Appearance") {
                ToggleRow(
                    title: "Live Activity",
                    subtitle: "Show artwork and the visualizer in the collapsed notch.",
                    isOn: $settings.showLiveActivity
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Track change banner",
                    subtitle: "Show the new title for three seconds.",
                    isOn: $settings.showSneakPeek
                )
                Divider().opacity(0.35)
                ToggleRow(
                    title: "Album art glow",
                    subtitle: "Soft colored glow behind artwork in the Media tab",
                    isOn: $settings.showAlbumArtGlow
                )
            }

            SettingsCard(title: "Audio Visualizer Style") {
                HStack(spacing: 14) {
                    Picker("Visualizer style", selection: $settings.visualizerColorMode) {
                        ForEach(VisualizerColorMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    AudioVisualizerView(
                        isPlaying: true,
                        colorMode: settings.visualizerColorMode,
                        barCount: 5
                    )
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
                    axStatus.refresh()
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

    // MARK: - About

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

    private var aboutContent: some View {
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

// MARK: - Reusable Setting Components

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        let theme = settings.appTheme
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(theme.font(size: 10.5, weight: .semibold))
                .foregroundStyle(theme.isTerminal ? theme.textSecondary : .secondary)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.isTerminal ? theme.surface : Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(theme.isTerminal ? theme.border : Color.white.opacity(0.08), lineWidth: 0.8)
                    )
            )
        }
    }
}

private struct ThemeSwatchButton: View {
    let preset: HappybarTheme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                // Mini preview card showing seamless black-top gradient + 4-color accent bar
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(preset.notchBackground)
                        .frame(width: 34, height: 22)
                        .overlay(
                            VStack(spacing: 2.5) {
                                ThemeAccentBar(theme: preset, height: 2)
                                    .padding(.horizontal, 4)
                                HStack(spacing: 2) {
                                    Circle().fill(preset.accentPrimary).frame(width: 4, height: 4)
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(preset.textSecondary.opacity(0.65))
                                        .frame(width: 14, height: 2.5)
                                }
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(preset.isTerminal ? preset.borderStrong : Color.white.opacity(0.2), lineWidth: 0.8)
                        )
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(preset.rawValue)
                        .font(preset.font(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(preset.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(preset.accentPrimary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? preset.accentPrimary.opacity(0.14) : Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                isSelected ? preset.accentPrimary.opacity(0.75) : Color.white.opacity(0.08),
                                lineWidth: isSelected ? 1.2 : 0.8
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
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
            Toggle(title, isOn: $isOn)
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
                .accessibilityLabel(title)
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

private struct GlassPreviewBadge: View {
    let theme: HappybarTheme
    let isEnabled: Bool
    let clarity: Double
    let glassHeight: Double
    let rimHighlight: Bool

    var body: some View {
        let lowerTintOpacity = isEnabled ? max(0.05, 0.74 - clarity * 0.74) : 1.0
        let solidTopEnd = isEnabled ? max(0.08, 1.0 - glassHeight - 0.14) : 1.0
        let glassStart = isEnabled ? min(0.98, max(solidTopEnd + 0.18, 1.0 - glassHeight + 0.08)) : 1.0
        ZStack(alignment: .top) {
            // Simulated desktop wallpaper orbs behind the mini notch so glass translucency is visible
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            theme.accentPrimary.opacity(0.65),
                            theme.accentQuaternary.opacity(0.55),
                            theme.accentSecondary.opacity(0.55),
                        ],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )

            // Mini notch silhouette: solid black top fading into frosted glass at `glassHeight`
            UnevenRoundedRectangle(
                topLeadingRadius: 2,
                bottomLeadingRadius: 9,
                bottomTrailingRadius: 9,
                topTrailingRadius: 2,
                style: .continuous
            )
            .fill(.ultraThinMaterial)
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 2,
                    bottomLeadingRadius: 9,
                    bottomTrailingRadius: 9,
                    topTrailingRadius: 2,
                    style: .continuous
                )
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: solidTopEnd),
                            .init(color: theme.canvas.opacity(lowerTintOpacity), location: glassStart),
                            .init(color: theme.canvas.opacity(lowerTintOpacity), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            )
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 2,
                    bottomLeadingRadius: 9,
                    bottomTrailingRadius: 9,
                    topTrailingRadius: 2,
                    style: .continuous
                )
                .stroke(
                    LinearGradient(
                        colors: [
                            .clear,
                            (isEnabled && rimHighlight) ? Color.white.opacity(0.38) : Color.white.opacity(0.10),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
            )
            .padding(.horizontal, 5)
            .padding(.bottom, 5)
        }
        .frame(width: 46, height: 32)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
        )
    }
}
