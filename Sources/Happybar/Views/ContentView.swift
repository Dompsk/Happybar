import AppKit
import Combine
import os
import SwiftUI
import UniformTypeIdentifiers
import HappybarCore

private let diagLog = Logger(subsystem: "com.dompsk.happybar", category: "diag")

final class HoverHolder: ObservableObject {
    var openWork: DispatchWorkItem?
    var collapseWork: DispatchWorkItem?
    @Published var isDragTargeted: Bool = false
}

struct ContentView: View {
    @AppStorage("downloadsBadgeCount") private var downloadsBadgeCount: Int = 0
    @StateObject private var appState = AppState.shared
    @StateObject private var hover = HoverHolder()
    @StateObject private var coordinator = TabCoordinator.shared
    @StateObject private var np = NowPlayingController.shared
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var battery = BatteryMonitor.shared

    var openSettingsAction: () -> Void = {}

    private var showLiveActivity: Bool {
        !appState.isExpanded && settings.showLiveActivity && np.hasTrack
    }

    private var hasNotch: Bool {
        (NSScreen.main ?? NSScreen.screens.first)?.safeAreaInsets.top ?? 0 > 0
    }

    private var usePillMode: Bool {
        switch settings.notchUIMode {
        case .pill: return true
        case .notch: return false
        case .auto: return !hasNotch
        }
    }

    private var notchWidth: CGFloat {
        if appState.isExpanded {
            switch coordinator.currentTab {
            case .files: return 740
            case .youtube: return 710
            default: return 660
            }
        }
        if appState.isSneakPeekVisible && np.hasTrack {
            return 380
        }
        if showLiveActivity {
            return 276
        }
        return 190
    }

    private var screenNotchHeight: CGFloat {
        (NSScreen.main ?? NSScreen.screens.first)?.safeAreaInsets.top ?? 0
    }

    private var expandedTopPadding: CGFloat {
        if usePillMode { return 12 }
        return screenNotchHeight > 0 ? screenNotchHeight + 8 : 14
    }

    private var notchHeight: CGFloat {
        let extraTop: CGFloat = screenNotchHeight > 0 ? (screenNotchHeight - 6) : 0
        if appState.isExpanded {
            let base: CGFloat
            switch coordinator.currentTab {
            case .files: base = 440
            case .clipboard: base = 290
            default: base = 215
            }
            return base + extraTop
        }
        if appState.isSneakPeekVisible && np.hasTrack {
            return 58
        }
        if usePillMode { return 32 }
        return max(32, screenNotchHeight)
    }

    private var topCornerRadius: CGFloat {
        if usePillMode {
            return appState.isExpanded ? 19 : 16
        }
        return appState.isExpanded ? 19 : 6
    }

    private var bottomCornerRadius: CGFloat {
        appState.isExpanded ? 24 : 14
    }

    private var currentShape: AnyShape {
        if usePillMode {
            return AnyShape(UnevenRoundedRectangle(
                topLeadingRadius: topCornerRadius,
                bottomLeadingRadius: bottomCornerRadius,
                bottomTrailingRadius: bottomCornerRadius,
                topTrailingRadius: topCornerRadius,
                style: .continuous
            ))
        }
        return AnyShape(NotchShape(topCornerRadius: topCornerRadius, bottomCornerRadius: bottomCornerRadius))
    }

    private var notchAnimation: Animation {
        appState.isExpanded
            ? .spring(response: 0.38, dampingFraction: 0.80, blendDuration: 0)
            : .spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear

            VStack(spacing: 0) {
                if appState.isExpanded {
                    expandedContent
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else {
                    collapsedContent
                        .contentShape(Rectangle())
                        .onTapGesture {
                            diagLog.debug("collapsed notch tapped")
                            appState.open(haptic: true)
                        }
                        .onDrop(of: [.fileURL], isTargeted: $hover.isDragTargeted) { providers in
                            for provider in providers where provider.canLoadObject(ofClass: URL.self) {
                                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                                    guard let url else { return }
                                    Task { @MainActor in
                                        ShelfStore.shared.add(urls: [url])
                                    }
                                }
                            }
                            coordinator.currentTab = .shelf
                            appState.open(haptic: true)
                            return true
                        }
                        .onChange(of: hover.isDragTargeted) { _, targeted in
                            if targeted && !appState.isExpanded {
                                coordinator.currentTab = .shelf
                                appState.open(haptic: true)
                            }
                        }
                        .transition(.opacity)
                }
            }
            .frame(width: notchWidth, height: notchHeight, alignment: .top)
            .background(
                currentShape
                    .fill(Color.black)
                    .shadow(
                        color: .black.opacity(appState.isExpanded ? 0.55 : 0.32),
                        radius: appState.isExpanded ? 18 : 6,
                        x: 0,
                        y: appState.isExpanded ? 8 : 2
                    )
            )
            .clipShape(currentShape)
            .overlay(
                currentShape
                    .stroke(Color.white.opacity(appState.isExpanded ? 0.12 : 0.06), lineWidth: 0.8)
            )
            .contentShape(currentShape)
            .onHover { hovering in
                handleHover(hovering)
            }
            .animation(notchAnimation, value: appState.isExpanded)
            .animation(.spring(response: 0.36, dampingFraction: 0.82), value: coordinator.currentTab)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: showLiveActivity)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: appState.isSneakPeekVisible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Collapsed State (Not Hovering)

    @ViewBuilder
    private var collapsedContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if showLiveActivity {
                    // Left side: mini album artwork (click to play/pause or hover to expand)
                    HStack(spacing: 6) {
                        if let img = np.artwork {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 20, height: 20)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .scaleEffect(np.isPlaying ? 1.0 : 0.88)
                                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: np.isPlaying)
                        } else {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .padding(.leading, 14)

                    Spacer(minLength: 140)

                    // Right side: live audio visualizer
                    AudioVisualizerView(
                        isPlaying: np.isPlaying,
                        colorMode: settings.visualizerColorMode,
                        barCount: 4
                    )
                    .padding(.trailing, 14)
                } else {
                    // Idle pill (no active media)
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.blue)
                        Spacer()
                        Text("\(downloadsBadgeCount)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 16)
                }
            }
            .frame(height: 32)

            // Sneak Peek strip when a new track starts playing while not hovering
            if appState.isSneakPeekVisible && np.hasTrack {
                HStack(spacing: 8) {
                    Text(np.title.isEmpty ? "Now Playing" : np.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !np.artist.isEmpty {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.4))
                        Text(np.artist)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: - Expanded State (Hovering / Pinned)

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header bar with tabs and quick commands (Pin, Settings)
            HStack(spacing: 10) {
                TabSelectionView()

                Spacer()

                HStack(spacing: 6) {
                    // Battery pill
                    if settings.showBatteryInHeader && battery.hasBattery {
                        HStack(spacing: 3) {
                            Image(systemName: battery.isCharging ? "battery.100.bolt" : "battery.100")
                                .font(.system(size: 11))
                                .foregroundStyle(battery.isCharging ? .green : (battery.percentage <= 20 ? .red : .white.opacity(0.75)))
                            Text("\(battery.percentage)%")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                    }

                    // Pin / Lock open button
                    HeaderIconButton(
                        systemName: appState.isPinned ? "pin.fill" : "pin",
                        isActive: appState.isPinned,
                        helpText: appState.isPinned ? "Unpin Notch" : "Pin Notch Open"
                    ) {
                        SettingsManager.shared.performHaptic(.generic)
                        appState.isPinned.toggle()
                    }

                    // Settings button
                    HeaderIconButton(
                        systemName: "gearshape.fill",
                        isActive: false,
                        helpText: "Settings (⌘,)"
                    ) {
                        SettingsManager.shared.performHaptic(.generic)
                        openSettingsAction()
                    }
                }
            }
            .padding(.top, expandedTopPadding)
            .padding(.horizontal, 32)

            // Active Tab Content
            Group {
                switch coordinator.currentTab {
                case .youtube:
                    YouTubeView()
                case .shelf:
                    ShelfView()
                case .clipboard:
                    ClipboardView()
                case .airdrop:
                    AirDropView()
                case .files:
                    DownloadsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 32)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Hover Logic

    private func handleHover(_ hovering: Bool) {
        diagLog.debug("handleHover hovering=\(hovering, privacy: .public) expanded=\(self.appState.isExpanded, privacy: .public) pinned=\(self.appState.isPinned, privacy: .public) openOnHover=\(self.settings.openOnHover, privacy: .public) tab=\(self.coordinator.currentTab.rawValue, privacy: .public) frontmost=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?", privacy: .public)")
        if hovering {
            hover.collapseWork?.cancel()
            hover.collapseWork = nil

            guard settings.openOnHover, !appState.isExpanded else {
                diagLog.debug("handleHover(in) skip scheduling openWork")
                return
            }
            hover.openWork?.cancel()
            let openToken = appState.intentGeneration
            let work = DispatchWorkItem {
                guard appState.intentGeneration == openToken else {
                    diagLog.debug("hover-open work aborted: intent changed since scheduling")
                    return
                }
                diagLog.debug("hover-open work fired")
                appState.open(haptic: true)
            }
            hover.openWork = work
            if settings.hoverOpenDelay <= 0.01 {
                work.perform()
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverOpenDelay, execute: work)
            }
        } else {
            hover.openWork?.cancel()
            hover.openWork = nil

            guard !appState.isPinned else {
                diagLog.debug("handleHover(out) pinned, skip scheduling collapseWork")
                return
            }
            hover.collapseWork?.cancel()
            let closeToken = appState.intentGeneration
            let work = DispatchWorkItem {
                guard appState.intentGeneration == closeToken else {
                    diagLog.debug("hover-close work aborted: intent changed since scheduling")
                    return
                }
                diagLog.debug("hover-close work fired")
                appState.close(force: false, haptic: false)
            }
            hover.collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverCloseDelay, execute: work)
        }
    }
}

private final class ButtonHoverState: ObservableObject {
    @Published var isHovered = false
}

private struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    let helpText: String
    let action: () -> Void

    @StateObject private var hoverState = ButtonHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive ? .blue : .white.opacity(hoverState.isHovered ? 0.95 : 0.6))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isActive ? 0.16 : (hoverState.isHovered ? 0.12 : 0.06)))
                )
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressButtonStyle())
        .help(helpText)
        .accessibilityLabel(helpText)
        .onHover { hoverState.isHovered = $0 }
    }
}

struct NotchPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.16, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Authentic boringNotch Animatable Shape

struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let topR = min(topCornerRadius, rect.height / 2, rect.width / 4)
        let botR = min(bottomCornerRadius, rect.height / 2, rect.width / 2)

        // Start at top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Concave top-left ear curve
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR, y: rect.minY + topR),
            control: CGPoint(x: rect.minX + topR, y: rect.minY)
        )

        // Left edge down to bottom-left corner
        path.addLine(to: CGPoint(x: rect.minX + topR, y: rect.maxY - botR))

        // Bottom-left rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topR + botR, y: rect.maxY),
            control: CGPoint(x: rect.minX + topR, y: rect.maxY)
        )

        // Bottom edge
        path.addLine(to: CGPoint(x: rect.maxX - topR - botR, y: rect.maxY))

        // Bottom-right rounded corner
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR),
            control: CGPoint(x: rect.maxX - topR, y: rect.maxY)
        )

        // Right edge up to top-right ear
        path.addLine(to: CGPoint(x: rect.maxX - topR, y: rect.minY + topR))

        // Concave top-right ear curve
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - topR, y: rect.minY)
        )

        path.closeSubpath()
        return path
    }
}
