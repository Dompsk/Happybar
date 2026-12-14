import SwiftUI

private final class MediaHoverState: ObservableObject {
    @Published var isHovered = false
    @Published var isPressed = false
}

struct YouTubeView: View {
    @StateObject private var np = NowPlayingController.shared
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var artHover = MediaHoverState()
    @StateObject private var miniPlayer = MiniPlayerManager.shared
    @AppStorage("youtubeShowCalendar") private var showCalendar: Bool = true

    var body: some View {
        HStack(spacing: 16) {
            // Left: Media / YouTube Player
            HStack(spacing: 14) {
                // Album art with boringNotch-style ambient glow & scale
                ZStack {
                    if let img = np.artwork {
                        if settings.showAlbumArtGlow {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 84, height: 84)
                                .blur(radius: 16)
                                .opacity(np.isPlaying ? 0.55 : 0.2)
                                .scaleEffect(1.08)
                        }
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                            )
                            .scaleEffect(np.isPlaying ? (artHover.isHovered ? 1.04 : 1.0) : 0.92)
                            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
                            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: np.isPlaying)
                            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: artHover.isHovered)
                    } else {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color.clear)
                            .frame(width: 84, height: 84)
                            .overlay(
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.white.opacity(0.35))
                            )
                    }
                }
                .onHover { artHover.isHovered = $0 }
                .onTapGesture {
                    if np.hasTrack { np.togglePlay() }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(np.hasTrack ? (np.title.isEmpty ? "Unknown" : np.title) : "No media playing")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(np.hasTrack ? (np.artist.isEmpty ? "—" : np.artist) : "Play YouTube or Music")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if np.hasTrack {
                            AudioVisualizerView(
                                isPlaying: np.isPlaying,
                                colorMode: settings.visualizerColorMode,
                                barCount: 4
                            )
                        }
                    }

                    // Progress bar
                    if np.hasTrack && np.duration > 0 {
                        VStack(spacing: 3) {
                            GeometryReader { geo in
                                let ratio = CGFloat(max(0, min(np.elapsedTime / np.duration, 1)))
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.14))
                                        .frame(height: 3.5)
                                    Capsule()
                                        .fill(Color.white.opacity(0.9))
                                        .frame(width: max(4, geo.size.width * ratio), height: 3.5)
                                        .animation(.linear(duration: 0.9), value: np.elapsedTime)
                                }
                            }
                            .frame(height: 3.5)

                            HStack {
                                Text(formatTime(np.elapsedTime))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.5))
                                Spacer()
                                Text(formatTime(np.duration))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }

                    // Media controls + Mini Player (PiP) button
                    HStack(spacing: 14) {
                        MediaControlButton(systemName: "backward.fill", size: 14) {
                            np.previousTrack()
                        }
                        MediaControlButton(
                            systemName: np.isPlaying ? "pause.fill" : "play.fill",
                            size: 18,
                            isPrimary: true
                        ) {
                            np.togglePlay()
                        }
                        MediaControlButton(systemName: "forward.fill", size: 14) {
                            np.nextTrack()
                        }

                        Spacer(minLength: 4)

                        MediaControlButton(
                            systemName: showCalendar ? "calendar" : "calendar.badge.plus",
                            size: 13,
                            isActive: showCalendar
                        ) {
                            SettingsManager.shared.performHaptic(.alignment)
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                                showCalendar.toggle()
                            }
                        }
                        .help(showCalendar ? "Hide calendar" : "Show calendar")

                        MediaControlButton(
                            systemName: miniPlayer.isOpen ? "pip.exit" : "pip.enter",
                            size: 13.5,
                            isActive: miniPlayer.isOpen
                        ) {
                            miniPlayer.toggleFromNowPlaying()
                        }
                        .help(miniPlayer.isOpen ? "Close Mini Player" : "Open Mini Player (PiP)")
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)

            // Subtle vertical divider (only when calendar is shown)
            if showCalendar {
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 1)
                    .padding(.vertical, 6)
            }

            // Right: boringNotch-style Calendar Widget (collapsible via calendar button in controls)
            if showCalendar {
                CalendarWidgetView()
                    .frame(width: 230)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    private func formatTime(_ t: Double) -> String {
        let clamped = max(0, Int(t))
        let m = clamped / 60
        let s = clamped % 60
        return String(format: "%d:%02d", m, s)
    }
}

private struct MediaControlButton: View {
    let systemName: String
    let size: CGFloat
    var isPrimary: Bool = false
    var isActive: Bool = false
    let action: () -> Void

    @StateObject private var state = MediaHoverState()

    var body: some View {
        Button {
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isActive ? .blue : .white.opacity(isPrimary ? 1.0 : (state.isHovered ? 1.0 : 0.8)))
                .frame(width: isPrimary ? 40 : 32, height: isPrimary ? 40 : 32)
                .background(
                    Circle()
                        .fill(Color.clear)
                )
                .contentShape(Circle())
                .scaleEffect(state.isHovered ? 1.08 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.7), value: state.isHovered)
        }
        .buttonStyle(NotchPressButtonStyle())
        .accessibilityLabel(systemName)
        .onHover { state.isHovered = $0 }
    }
}
