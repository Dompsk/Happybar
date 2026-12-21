import SwiftUI

// MARK: - Reusable Setting Components

struct SettingsCard<Content: View>: View {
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

struct ThemeSwatchButton: View {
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

struct ToggleRow: View {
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

struct SliderRow: View {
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

struct ShortcutRow: View {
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

struct GlassPreviewBadge: View {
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
