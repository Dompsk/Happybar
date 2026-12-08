import SwiftUI

private final class MediaHoverState: ObservableObject {
    @Published var isHovered = false
    @Published var isPressed = false
}

struct YouTubeView: View {
    @StateObject private var np = NowPlayingController.shared
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var artHover = MediaHoverState()

    var body: some View {
        HStack(spacing: 18) {
            // Album art with boringNotch-style ambient glow & scale
            ZStack {
                if let img = np.artwork {
                    if settings.showAlbumArtGlow {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 92, height: 92)
                            .blur(radius: 18)
                            .opacity(np.isPlaying ? 0.55 : 0.2)
                            .scaleEffect(1.08)
                    }
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 92, height: 92)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                        .scaleEffect(np.isPlaying ? (artHover.isHovered ? 1.04 : 1.0) : 0.92)
                        .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
                        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: np.isPlaying)
                        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: artHover.isHovered)
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 92, height: 92)
                        .overlay(
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 34))
                                .foregroundStyle(.white.opacity(0.35))
                        )
                }
            }
            .onHover { artHover.isHovered = $0 }
            .onTapGesture {
                if np.hasTrack { np.togglePlay() }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(np.hasTrack ? (np.title.isEmpty ? "Unknown" : np.title) : "No media playing")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(np.hasTrack ? (np.artist.isEmpty ? "—" : np.artist) : "Play something in YouTube or Music")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer()
                    if np.hasTrack {
                        AudioVisualizerView(
                            isPlaying: np.isPlaying,
                            colorMode: settings.visualizerColorMode,
                            barCount: 5
                        )
                    }
                }

                // Progress bar
                if np.hasTrack && np.duration > 0 {
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            let ratio = CGFloat(max(0, min(np.elapsedTime / np.duration, 1)))
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.14))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(Color.white.opacity(0.9))
                                    .frame(width: max(4, geo.size.width * ratio), height: 4)
                                    .animation(.linear(duration: 0.9), value: np.elapsedTime)
                            }
                        }
                        .frame(height: 4)

                        HStack {
                            Text(formatTime(np.elapsedTime))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.5))
                            Spacer()
                            Text(formatTime(np.duration))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }

                // Media controls
                HStack(spacing: 22) {
                    MediaControlButton(systemName: "backward.fill", size: 15) {
                        np.previousTrack()
                    }
                    MediaControlButton(
                        systemName: np.isPlaying ? "pause.fill" : "play.fill",
                        size: 20,
                        isPrimary: true
                    ) {
                        np.togglePlay()
                    }
                    MediaControlButton(systemName: "forward.fill", size: 15) {
                        np.nextTrack()
                    }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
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
    let action: () -> Void

    @StateObject private var state = MediaHoverState()

    var body: some View {
        Button {
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white.opacity(isPrimary ? 1.0 : (state.isHovered ? 1.0 : 0.8)))
                .frame(width: isPrimary ? 40 : 32, height: isPrimary ? 40 : 32)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isPrimary ? (state.isHovered ? 0.22 : 0.14) : (state.isHovered ? 0.14 : 0.0)))
                )
                .contentShape(Circle())
                .scaleEffect(state.isHovered ? 1.08 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.7), value: state.isHovered)
        }
        .buttonStyle(NotchPressButtonStyle())
        .onHover { state.isHovered = $0 }
    }
}
