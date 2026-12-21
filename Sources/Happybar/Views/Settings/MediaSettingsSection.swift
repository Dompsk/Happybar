import AppKit
import SwiftUI

struct MediaSettingsSection: View {
    @ObservedObject var settings: SettingsManager

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Notch Feedback") {
                ToggleRow(title: "Show notch feedback",
                          subtitle: "Show volume, brightness, Keep Awake, and timer alerts",
                          isOn: $settings.showNotchOSD)
            }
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
}
