import AppKit
import SwiftUI

struct AppearanceSettingsSection: View {
    @ObservedObject var settings: SettingsManager
    private var theme: HappybarTheme { settings.appTheme }

    var body: some View {
        VStack(spacing: 14) {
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
                        Text("Visible tabs")
                            .font(.system(size: 12.5, weight: .medium))
                        Text("Hide tabs you don't use to reduce clutter.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), alignment: .leading)], alignment: .leading, spacing: 6) {
                            ForEach(settings.orderedTabs) { tab in
                                let visible = settings.isTabVisible(tab)
                                Button {
                                    settings.performHaptic(.alignment)
                                    settings.setTabVisible(tab, visible: !visible)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: tab.icon)
                                            .font(.system(size: 10.5))
                                        Text(tab.rawValue)
                                            .font(theme.font(size: 10.5, weight: visible ? .semibold : .regular))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(visible ? (theme.isTerminal ? theme.accentPrimary : .white) : .secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule().fill(visible ? theme.accentPrimary.opacity(0.22) : Color.white.opacity(0.05))
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            visible ? theme.accentPrimary.opacity(0.65) : Color.white.opacity(0.10),
                                            lineWidth: 0.8
                                        )
                                    )
                                    .contentShape(Capsule())
                                    .opacity(tab == .youtube ? 0.6 : 1.0)
                                }
                                .buttonStyle(.plain)
                                .disabled(tab == .youtube)
                            }
                        }
                    }
                    Divider().opacity(0.35)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tab order")
                            .font(.system(size: 12.5, weight: .medium))
                        let tabs = settings.visibleTabs
                        ForEach(tabs) { tab in
                            HStack {
                                HStack {
                                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                                    Label(tab.rawValue, systemImage: tab.icon)
                                }
                                .draggable("happybar-tab:" + tab.rawValue)
                                .help("Drag to reorder")
                                Spacer()
                                Picker("Position for " + tab.rawValue, selection: Binding(
                                    get: { settings.visibleTabs.firstIndex(of: tab) ?? 0 },
                                    set: { settings.moveVisibleTab(tab, to: $0) }
                                )) {
                                    ForEach(tabs.indices, id: \.self) { index in
                                        Text(String(index + 1)).tag(index)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 56)
                            }
                            .contentShape(Rectangle())
                            .dropDestination(for: String.self) { items, _ in
                                guard let value = items.first, value.hasPrefix("happybar-tab:"),
                                      let source = AppTab(rawValue: String(value.dropFirst("happybar-tab:".count))),
                                      let destination = settings.visibleTabs.firstIndex(of: tab) else { return false }
                                settings.moveVisibleTab(source, to: destination)
                                return true
                            }
                        }
                    }
                    Divider().opacity(0.35)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Apply glass on tabs")
                            .font(.system(size: 12.5, weight: .medium))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), alignment: .leading)], alignment: .leading, spacing: 6) {
                            ForEach(settings.orderedTabs) { tab in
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
        }
    }
}
