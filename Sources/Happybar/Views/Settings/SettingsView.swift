import AppKit
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case media = "Media & OSD"
    case ai = "AI Activity"
    case macbook = "MacBook & Shortcuts"
    case about = "About"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .appearance: return "paintbrush"
        case .media: return "waveform"
        case .ai: return "sparkle.magnifyingglass"
        case .macbook: return "laptopcomputer"
        case .about: return "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .general: return .blue
        case .appearance: return .purple
        case .media: return .pink
        case .ai: return .mint
        case .macbook: return .green
        case .about: return .orange
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Notch behavior, timing, and startup"
        case .appearance: return "Theme, Apple Glass, and display mode"
        case .media: return "Playback, timers, and notch feedback"
        case .ai: return "Agent notifications in the notch"
        case .macbook: return "Trackpad controls, hardware, and hotkeys"
        case .about: return "Version info and maintenance"
        }
    }
}

private final class SettingsNavState: ObservableObject {
    @Published var selected: SettingsSection = .general
    @Published var showsShortcuts = false
}

struct SettingsView: View {
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var nav = SettingsNavState()
    @StateObject private var deviceCheck = DeviceCheckState()
    @StateObject private var trackpad = TrackpadController.shared
    @ObservedObject var axStatus: AccessibilityStatusMonitor

    private var theme: HappybarTheme { settings.appTheme }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().background(theme.isTerminal ? theme.border : Color.white.opacity(0.08))
            detailPane
        }
        .frame(width: 650, height: 470)
        .background(theme.isTerminal ? theme.canvas : Color(NSColor.windowBackgroundColor))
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
                    GeneralSettingsSection(settings: settings)
                case .appearance:
                    AppearanceSettingsSection(settings: settings)
                case .media:
                    MediaSettingsSection(settings: settings)
                case .ai:
                    AISettingsSection(settings: settings)
                case .macbook:
                    Picker("MacBook controls", selection: $nav.showsShortcuts) {
                        Text("Trackpad").tag(false)
                        Text("Shortcuts").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if nav.showsShortcuts {
                        ShortcutsSettingsSection(settings: settings, axStatus: axStatus)
                    } else {
                        MacBookSettingsSection(trackpad: trackpad, axStatus: axStatus)
                    }
                case .about:
                    AboutSettingsSection(settings: settings, deviceCheck: deviceCheck)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}
