import SwiftUI

private final class MediaHoverState: ObservableObject {
    @Published var isHovered = false
    @Published var isPressed = false
}

private final class YouTubeControlState: ObservableObject {
    @Published var isScrubbing = false
    @Published var scrubHover = false
    @Published var scrubTime: Double = 0
    @Published var showVolumePopover = false
    @Published var showSleepMenu = false
    @Published var titleHovered = false
}

struct YouTubeView: View {
    @StateObject private var np = NowPlayingController.shared
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var artHover = MediaHoverState()
    @StateObject private var miniPlayer = MiniPlayerManager.shared
    @StateObject private var volume = SystemVolumeController.shared
    @StateObject private var ctrl = YouTubeControlState()
    @AppStorage("youtubeShowCalendar") private var showCalendar: Bool = true

    private var theme: HappybarTheme { settings.appTheme }

    @AppStorage("mediaShowsRemainingTime") private var showsRemainingTime = false

    private var artworkSize: CGFloat { showCalendar || np.artwork == nil ? 84 : 100 }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Left: Media / YouTube Player
            HStack(alignment: .top, spacing: showCalendar ? 14 : 10) {
                // Album art with boringNotch-style ambient glow & scale
                ZStack {
                    if let img = np.artwork {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: artworkSize, height: artworkSize)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                            )
                            .background {
                                if settings.showAlbumArtGlow {
                                    ZStack {
                                        if let dom = np.dominantColor {
                                            Circle()
                                                .fill(dom.opacity(np.isPlaying ? 0.55 : 0.22))
                                                .frame(width: artworkSize + 8, height: artworkSize + 8)
                                                .blur(radius: 22)
                                        }
                                        Image(nsImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: artworkSize, height: artworkSize)
                                            .blur(radius: 16)
                                            .opacity(np.isPlaying ? 0.50 : 0.18)
                                            .scaleEffect(1.08)
                                    }
                                }
                            }
                            .scaleEffect(np.isPlaying ? (artHover.isHovered ? 1.04 : 1.0) : 0.92)
                            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
                            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: np.isPlaying)
                            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: artHover.isHovered)
                    } else {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color.clear)
                            .frame(width: artworkSize, height: artworkSize)
                            .overlay(
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.white.opacity(0.35))
                            )
                    }
                }
                .padding(.top, 0)
                .onHover { artHover.isHovered = $0 }
                .onTapGesture {
                    if np.hasTrack { np.togglePlay() }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(np.hasTrack ? (np.title.isEmpty ? "Unknown" : np.title) : "No media playing")
                                    .font(theme.font(size: 13.5, weight: .semibold))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                if np.hasTrack && !np.bundleIdentifier.isEmpty && ctrl.titleHovered {
                                    Image(systemName: "arrow.up.forward")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(theme.accentPrimary)
                                }
                            }
                            Text(np.hasTrack ? (np.artist.isEmpty ? "—" : np.artist) : "Play YouTube or Music")
                                .font(theme.font(size: 11))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                        .onHover { ctrl.titleHovered = $0 }
                        .onTapGesture {
                            if np.hasTrack && !np.bundleIdentifier.isEmpty {
                                np.openSourceApp()
                            }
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

                    // Interactive Seek Bar (click or drag to scrub)
                    if np.hasTrack && np.duration > 0 {
                        let displayedTime = ctrl.isScrubbing ? ctrl.scrubTime : np.elapsedTime
                        let barHeight: CGFloat = (ctrl.isScrubbing || ctrl.scrubHover) ? 5.5 : 3.5
                        VStack(spacing: 2) {
                            GeometryReader { geo in
                                let ratio = CGFloat(max(0, min(displayedTime / np.duration, 1)))
                                ZStack(alignment: .leading) {
                                    Color.clear
                                    Capsule()
                                        .fill(theme.isTerminal ? theme.border : Color.white.opacity(0.14))
                                        .frame(height: barHeight)
                                    Capsule()
                                        .fill(theme.isTerminal ? theme.accentPrimary : Color.white.opacity(0.92))
                                        .frame(width: max(4, geo.size.width * ratio), height: barHeight)
                                        .animation(ctrl.isScrubbing ? nil : .linear(duration: 0.9), value: displayedTime)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            let fraction = max(0, min(value.location.x / max(1, geo.size.width), 1))
                                            ctrl.isScrubbing = true
                                            ctrl.scrubTime = Double(fraction) * np.duration
                                        }
                                        .onEnded { value in
                                            let fraction = max(0, min(value.location.x / max(1, geo.size.width), 1))
                                            let target = Double(fraction) * np.duration
                                            ctrl.isScrubbing = false
                                            np.seek(to: target)
                                        }
                                )
                            }
                            .frame(height: 10)
                            .onHover { ctrl.scrubHover = $0 }
                            .animation(.easeOut(duration: 0.14), value: ctrl.scrubHover || ctrl.isScrubbing)

                            HStack {
                                Text(formatTime(displayedTime))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(ctrl.isScrubbing ? theme.accentPrimary : .white.opacity(0.5))
                                Spacer()
                                Button {
                                    showsRemainingTime.toggle()
                                } label: {
                                    Text(showsRemainingTime ? "−" + formatTime(max(0, np.duration - displayedTime)) : formatTime(np.duration))
                                }
                                    .buttonStyle(.plain)
                                    .help(showsRemainingTime ? "Show total duration" : "Show time remaining")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }

                    // Media controls + Skip + Volume + Sleep Timer + Calendar + Mini Player (PiP)
                    HStack(spacing: showCalendar ? 6 : 2) {
                        MediaControlButton(systemName: "backward.fill", size: 13) {
                            np.previousTrack()
                        }
                        MediaControlButton(
                            systemName: np.isPlaying ? "pause.fill" : "play.fill",
                            size: 17,
                            isPrimary: true
                        ) {
                            np.togglePlay()
                        }
                        MediaControlButton(systemName: "forward.fill", size: 13) {
                            np.nextTrack()
                        }

                        Spacer(minLength: 2)

                        // Volume Popover Button
                        MediaControlButton(
                            systemName: volumeIconName,
                            size: 12.5,
                            isActive: ctrl.showVolumePopover || volume.isMuted
                        ) {
                            volume.refresh()
                            ctrl.showVolumePopover.toggle()
                        }
                        .help(volume.isMuted ? "Volume: Muted" : "Volume: \(Int((volume.volume * 100).rounded()))%")
                        .popover(isPresented: $ctrl.showVolumePopover, arrowEdge: .bottom) {
                            HStack(spacing: 8) {
                                Button {
                                    volume.toggleMute()
                                } label: {
                                    Image(systemName: volumeIconName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(volume.isMuted ? .red : theme.accentPrimary)
                                        .frame(width: 22, height: 22)
                                }
                                .buttonStyle(.plain)

                                Slider(
                                    value: Binding(
                                        get: { volume.isMuted ? 0 : volume.volume },
                                        set: { volume.setVolume($0) }
                                    ),
                                    in: 0...1
                                )
                                .frame(width: 110)

                                Text("\(Int(((volume.isMuted ? 0 : volume.volume) * 100).rounded()))%")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, alignment: .trailing)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }


                        MediaControlButton(
                            systemName: showCalendar ? "calendar" : "calendar.badge.plus",
                            size: 12.5,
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
                            size: 12.5,
                            isActive: miniPlayer.isOpen
                        ) {
                            miniPlayer.toggleFromNowPlaying()
                        }
                        .help(miniPlayer.isOpen ? "Close Mini Player" : "Open Mini Player (PiP)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)

            // Subtle vertical divider (only when calendar is shown)
            if showCalendar {
                Rectangle()
                    .fill(theme.isTerminal ? theme.border : Color.white.opacity(0.1))
                    .frame(width: 1)
                    .padding(.vertical, 6)
            }

            // Right: boringNotch-style Calendar Widget (collapsible via calendar button in controls)
            if showCalendar {
                CalendarWidgetView()
                    .frame(width: 224)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 0)
        .padding(.bottom, 6)
    }

    private var volumeIconName: String {
        if volume.isMuted || volume.volume <= 0.01 { return "speaker.slash.fill" }
        if volume.volume < 0.4 { return "speaker.wave.1.fill" }
        if volume.volume < 0.75 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func formatSleepShort(_ secs: Int) -> String {
        let m = (secs + 59) / 60
        return "\(m)m"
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
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        let theme = settings.appTheme
        Button {
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isActive ? theme.accentPrimary : theme.textPrimary.opacity(isPrimary ? 1.0 : (state.isHovered ? 1.0 : 0.8)))
                .frame(width: isPrimary ? 32 : 26, height: isPrimary ? 30 : 26)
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
