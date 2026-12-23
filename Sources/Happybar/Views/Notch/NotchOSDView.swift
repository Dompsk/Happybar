import SwiftUI

struct NotchOSDView: View {
    let event: OSDEvent
    let theme: HappybarTheme

    var body: some View {
        switch event {
        case let .volume(level, isMuted):
            meter(isMuted ? "Muted" : "Volume", icon: isMuted ? "speaker.slash" : "speaker.wave.2", level: isMuted ? nil : level)
        case let .brightness(level):
            meter("Brightness", icon: "sun.max", level: level)
        case let .keepAwake(active):
            meter(active ? "Keep Awake On" : "Keep Awake Off", icon: active ? "cup.and.saucer.fill" : "cup.and.saucer")
        case let .timerFinished(label):
            meter("\(label) Finished", icon: "timer")
        }
    }

    private func meter(_ title: String, icon: String, level: Double? = nil) -> some View {
        HStack(spacing: 8) {
            Label(title, systemImage: icon)
                .font(theme.font(size: 11, weight: .semibold))
            if let level {
                ProgressView(value: level)
                    .controlSize(.small)
                    .tint(theme.accentPrimary)
                    .frame(width: 58)
                    .accessibilityHidden(true)
                Text(level, format: .percent.precision(.fractionLength(0)))
                    .font(theme.font(size: 10))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .allowsHitTesting(false)
    }
}
