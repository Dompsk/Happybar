import SwiftUI

struct AudioVisualizerView: View {
    let isPlaying: Bool
    var colorMode: VisualizerColorMode = .rainbow
    var barCount: Int = 4
    @ObservedObject private var settings = SettingsManager.shared

    private let rainbowColors: [Color] = [
        Color(red: 1.0, green: 0.35, blue: 0.45),
        Color(red: 1.0, green: 0.68, blue: 0.25),
        Color(red: 0.35, green: 0.85, blue: 0.65),
        Color(red: 0.40, green: 0.65, blue: 1.0),
        Color(red: 0.78, green: 0.45, blue: 1.0),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let height = barHeight(for: index, time: t)
                    Capsule()
                        .fill(barColor(for: index))
                        .frame(width: 2.5, height: height)
                        .animation(.easeInOut(duration: 0.14), value: isPlaying)
                }
            }
            .frame(height: 16)
        }
    }

    private func barHeight(for index: Int, time: Double) -> CGFloat {
        guard isPlaying else { return 3.5 }
        let speed = 5.2 + Double(index) * 1.35
        let offset = Double(index) * 1.15
        let wave = (sin(time * speed + offset) + cos(time * (speed * 0.6) - offset)) * 0.25 + 0.5
        return 4.0 + CGFloat(max(0, min(1, wave))) * 11.0
    }

    private func barColor(for index: Int) -> Color {
        switch colorMode {
        case .rainbow:
            return rainbowColors[index % rainbowColors.count]
        case .accent:
            return settings.appTheme.isTerminal ? settings.appTheme.accentPrimary : .accentColor
        case .theme:
            let colors = settings.appTheme.accentBarColors
            return colors[index % colors.count]
        case .white:
            return settings.appTheme.isTerminal ? settings.appTheme.textPrimary.opacity(0.9) : .white.opacity(0.9)
        }
    }
}
