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
    /// The pointer is inside the notch, per the outer `onHover`.
    var isHovering = false
    /// The pointer rests on the AI banner's quota column. Hover-open is held
    /// off then so the collapsed banner stays on screen for its tooltip.
    var overQuotaColumn = false
}

struct ContentView: View {
    @AppStorage("downloadsBadgeCount") private var downloadsBadgeCount: Int = 0
    @AppStorage("youtubeShowCalendar") private var youtubeShowCalendar: Bool = true
    @StateObject private var appState = AppState.shared
    @StateObject private var aiActivity = AIActivityMonitor.shared
    @StateObject private var hover = HoverHolder()
    @StateObject private var coordinator = TabCoordinator.shared
    @StateObject private var np = NowPlayingController.shared
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var battery = BatteryMonitor.shared
    @StateObject private var btBattery = BluetoothBatteryMonitor.shared
    @StateObject private var keepAwake = KeepAwakeManager.shared
    @StateObject private var notchMetrics = NotchMetrics.shared

    var openSettingsAction: () -> Void = {}

    private var showLiveActivity: Bool {
        !appState.isExpanded && !showsAIActivityBanner && settings.showLiveActivity && np.hasTrack
    }

    private var hasVisibleAIQuota: Bool {
        guard settings.showAIQuota, let activity = aiActivity.visible else { return false }
        if activity.provider == .opencode, aiActivity.tokens5h != nil { return true }
        if aiActivity.usedPercent != nil { return true }
        if activity.provider == .antigravity, let model = aiActivity.modelName, !model.isEmpty { return true }
        return false
    }

    private var hasNotch: Bool {
        notchMetrics.hasNotch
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
            case .youtube:
                // Narrow the panel when the calendar widget is collapsed so the
                // media area fits snugly; widen again (with the calendar) when shown.
                return youtubeShowCalendar ? 710 : 500
            default: return 680
            }
        }
        if appState.isChargingBannerVisible {
            return 340
        }
        if appState.isLowBatteryBannerVisible {
            return 350
        }
        if aiActivity.visible != nil {
            if settings.aiBannerStyle == .slim {
                if notchMetrics.hasNotch && !usePillMode {
                    // physicalNotchWidth + 12 (6pt edge gap/side) + 2*86 (ears) + 20 (outer padding)
                    return notchMetrics.physicalNotchWidth + 204
                }
                return 236
            }
            return hasVisibleAIQuota ? 300 : 246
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
        notchMetrics.physicalNotchHeight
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
            case .youtube: base = youtubeShowCalendar ? 192 : 170
            default: base = 205
            }
            return base + extraTop
        }
        if appState.isChargingBannerVisible {
            return 64
        }
        if appState.isLowBatteryBannerVisible {
            return 64
        }
        if aiActivity.visible != nil {
            if settings.aiBannerStyle == .slim {
                return usePillMode ? 34 : max(34, screenNotchHeight)
            }
            let topClearance: CGFloat = (hasNotch && !usePillMode) ? max(32, screenNotchHeight) : 22
            return topClearance + 36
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

    private var theme: HappybarTheme { settings.appTheme }

    private var notchAnimation: Animation {
        appState.isExpanded
            ? .spring(response: 0.38, dampingFraction: 0.80, blendDuration: 0)
            : .spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0)
    }

    private var isGlassActive: Bool {
        appState.isExpanded && settings.isGlassEnabled(for: coordinator.currentTab)
    }

    @ViewBuilder
    private var notchShellBackground: some View {
        if isGlassActive {
            // Clarity (0.20 ... 0.95): controls how light the smoked-glass tint is
            // while keeping 100% creamy Gaussian blur underneath (never sharp text bleed).
            let clarity = min(0.95, max(0.20, settings.notchGlassOpacity))
            // Height (0.25 ... 0.85): fraction of notch height from bottom that turns into glass
            let glassHeight = min(0.85, max(0.25, settings.notchGlassHeight))

            let solidTopEnd = max(0.06, 1.0 - glassHeight - 0.14)
            let fadeMid = min(0.90, solidTopEnd + 0.16)
            let glassFullStart = min(0.98, max(fadeMid + 0.08, 1.0 - glassHeight + 0.10))

            // Smoked Liquid Glass scrim (Control Center dark translucency target: 0.18 to 0.42)
            // clarity 0.20 -> 0.42, clarity 0.95 -> 0.18 (blur stays full-strength underneath)
            let lowerTintOpacity = max(0.18, min(0.42, 0.484 - clarity * 0.32))
            let midTintOpacity = min(0.78, lowerTintOpacity + 0.26)
            let glassSheen = 0.035 + clarity * 0.035

            ZStack {
                NotchGlassBackground(
                    usePillMode: usePillMode,
                    topCornerRadius: topCornerRadius,
                    bottomCornerRadius: bottomCornerRadius,
                    clarity: clarity
                )

                // Seamless hardware `#000000` top bezel & ears fading into smoked Liquid Glass below
                currentShape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.00),
                            .init(color: .black, location: solidTopEnd),
                            .init(color: theme.canvas.opacity(midTintOpacity), location: fadeMid),
                            .init(color: theme.canvas.opacity(lowerTintOpacity), location: glassFullStart),
                            .init(color: theme.canvas.opacity(lowerTintOpacity * 0.90), location: 1.00),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // Subtle Control Center frosted glass depth sheen near the lower curve
                currentShape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.00),
                            .init(color: .clear, location: fadeMid),
                            .init(color: Color.white.opacity(glassSheen * 0.45), location: glassFullStart),
                            .init(color: Color.white.opacity(glassSheen), location: 1.00),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        } else {
            currentShape
                .fill(theme.notchBackground)
        }
    }

    @ViewBuilder
    private var notchShellBorder: some View {
        if isGlassActive && settings.notchGlassRimHighlight {
            let glassHeight = min(0.85, max(0.25, settings.notchGlassHeight))
            let rimStart = max(0.12, 1.0 - glassHeight - 0.06)
            let rimMid = min(0.92, rimStart + 0.22)
            let accentCatch = (theme.isTerminal && settings.themeBorderGlow)
                ? theme.accentPrimary.opacity(0.36)
                : Color.white.opacity(0.32)

            // 3D Liquid Glass diagonal specular rim masked out at the top hardware notch
            ZStack {
                currentShape
                    .stroke(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.00),
                                .init(color: .clear, location: rimStart),
                                .init(color: Color.white.opacity(0.14), location: rimMid),
                                .init(color: accentCatch, location: 1.00),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )

                // Subtle diagonal catchlight shimmer like macOS Control Center glass bevels
                currentShape
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.22),
                                Color.white.opacity(0.04),
                                Color.white.opacity(0.18),
                            ],
                            startPoint: .bottomLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.65
                    )
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: rimMid),
                                .init(color: .white, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        } else if theme.isTerminal && settings.themeBorderGlow {
            currentShape
                .stroke(theme.notchBorderGradient, lineWidth: 0.85)
        }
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
                        .onDisappear {
                            hover.isDragTargeted = false
                        }
                        .transition(.opacity)
                }
            }
            .frame(width: notchWidth, height: notchHeight, alignment: .top)
            .background(notchShellBackground)
            .clipShape(currentShape)
            .overlay(notchShellBorder)
            .shadow(
                color: .black.opacity(appState.isExpanded ? 0.30 : 0.22),
                radius: appState.isExpanded ? 22 : 8,
                x: 0,
                y: appState.isExpanded ? 10 : 3
            )
            .contentShape(currentShape)
            .onHover { hovering in
                handleHover(hovering)
            }
            .onReceive(DistributedNotificationCenter.default().publisher(for: Notification.Name("com.dompsk.happybar.ai-activity")).receive(on: RunLoop.main)) {
                aiActivity.receive($0.userInfo)
            }
            .onChange(of: settings.aiActivityEnabled) { aiActivity.applyPreferences() }
            .onChange(of: settings.hiddenAIProviders) { aiActivity.applyPreferences() }
            .animation(notchAnimation, value: aiActivity.visible != nil)
            .animation(notchAnimation, value: appState.isExpanded)
            .animation(.easeInOut(duration: 0.22), value: isGlassActive)
            .animation(.spring(response: 0.36, dampingFraction: 0.82), value: coordinator.currentTab)
            .animation(.spring(response: 0.36, dampingFraction: 0.82), value: youtubeShowCalendar)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: showLiveActivity)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: appState.isSneakPeekVisible)
            .animation(.spring(response: 0.42, dampingFraction: 0.78), value: appState.isLowBatteryBannerVisible)
            .animation(.spring(response: 0.42, dampingFraction: 0.76), value: appState.isChargingBannerVisible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Collapsed State (Not Hovering)

    @ViewBuilder
    private var collapsedContent: some View {
        if showsAIActivityBanner, let activity = aiActivity.visible, settings.aiBannerStyle == .slim {
            AIActivityBanner(activity: activity, percent: aiActivity.usedPercent,
                             onQuotaHover: handleQuotaHover)
                .transition(.opacity)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showsAIActivityBanner {
                        // Keep top hardware notch strip clear so YouTube art never stacks on the AI mascot
                        Color.clear
                    } else if showLiveActivity {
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
                                .foregroundStyle(theme.accentPrimary)
                            Spacer()
                            Text("\(downloadsBadgeCount)")
                                .font(theme.font(size: 11, weight: .semibold))
                                .foregroundStyle(theme.textPrimary.opacity(0.88))
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .frame(height: showsAIActivityBanner
                    ? ((hasNotch && !usePillMode) ? max(32, screenNotchHeight) : 22)
                    : 32)

            // Charging Connected Banner (smooth green glow animation when charger is plugged in)
            if appState.isChargingBannerVisible {
                ChargingBannerView(percentage: appState.chargingBannerPercentage)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if appState.isLowBatteryBannerVisible {
                HStack(spacing: 10) {
                    BatteryIconView(percentage: appState.lowBatteryBannerPercentage, isCharging: false)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("แบตเตอรี่เหลือ \(appState.lowBatteryBannerPercentage)%")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("ใกล้หมดแล้ว ควรเสียบสายชาร์จ")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.orange.opacity(0.9))
                    }
                    Spacer()
                    Button {
                        appState.dismissLowBatteryBanner()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            } else if let activity = aiActivity.visible {
                AIActivityBanner(activity: activity, percent: aiActivity.usedPercent,
                                 onQuotaHover: handleQuotaHover)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if appState.isSneakPeekVisible && np.hasTrack {
                HStack(spacing: 8) {
                    Text(np.title.isEmpty ? "Now Playing" : np.title)
                        .font(theme.font(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    if !np.artist.isEmpty {
                        Text("·")
                            .foregroundStyle(theme.textMuted)
                        Text(np.artist)
                            .font(theme.font(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            }
        }
    }

    // MARK: - Expanded State (Hovering / Pinned)

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header bar with tabs and quick commands (Pin, Settings)
            HStack(spacing: 8) {
                TabSelectionView(compact: coordinator.currentTab == .youtube && !youtubeShowCalendar)

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    // Bluetooth / AirPods battery pill (when connected)
                    if settings.showBatteryInHeader, let bt = btBattery.primaryDevice {
                        HStack(spacing: 3) {
                            Image(systemName: bt.symbolName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(bt.percentage <= 20 ? .red : theme.textPrimary.opacity(0.8))
                            Text("\(bt.percentage)%")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("\(bt.name): \(bt.percentage)%")
                    }

                    // Battery pill (dynamic level & color across 20/40/60/80/100%)
                    if settings.showBatteryInHeader && battery.hasBattery {
                        HStack(spacing: 4) {
                            BatteryIconView(percentage: battery.percentage, isCharging: battery.isCharging)
                            Text("\(battery.percentage)%")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(theme.textPrimary.opacity(0.78))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .fixedSize(horizontal: true, vertical: false)
                        .background(Capsule().fill(Color.clear))
                    }

                    // Keep Awake (Caffeinate) coffee cup toggle
                    HeaderIconButton(
                        systemName: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                        isActive: keepAwake.isActive,
                        activeColor: theme.isTerminal ? theme.accentTertiary : .orange,
                        helpText: keepAwake.isActive ? "Keep Awake: ON (Click to allow sleep)" : "Keep Awake: OFF (Prevent display sleep)"
                    ) {
                        keepAwake.toggle()
                    }

                    // Pin / Lock open button
                    HeaderIconButton(
                        systemName: appState.isPinned ? "pin.fill" : "pin",
                        isActive: appState.isPinned,
                        activeColor: theme.isTerminal ? theme.accentPrimary : .white,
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
                .layoutPriority(1)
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
            .shadow(color: isGlassActive ? .black.opacity(0.42) : .clear, radius: isGlassActive ? 1.8 : 0, x: 0, y: 0.5)
            .padding(.horizontal, 32)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Hover Logic

    private func handleHover(_ hovering: Bool) {
        diagLog.debug("handleHover hovering=\(hovering, privacy: .public) expanded=\(self.appState.isExpanded, privacy: .public) pinned=\(self.appState.isPinned, privacy: .public) openOnHover=\(self.settings.openOnHover, privacy: .public) tab=\(self.coordinator.currentTab.rawValue, privacy: .public) frontmost=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?", privacy: .public)")
        hover.isHovering = hovering
        if hovering {
            hover.collapseWork?.cancel()
            hover.collapseWork = nil

            guard settings.openOnHover, !appState.isExpanded else {
                diagLog.debug("handleHover(in) skip scheduling openWork")
                return
            }
            scheduleHoverOpen()
        } else {
            hover.openWork?.cancel()
            hover.openWork = nil

            guard appState.isExpanded, !appState.isPinned else {
                diagLog.debug("handleHover(out) collapsed or pinned, skip scheduling collapseWork")
                return
            }
            hover.collapseWork?.cancel()
            let closeToken = appState.intentGeneration
            let work = DispatchWorkItem {
                guard !hover.isHovering, appState.isExpanded, !appState.isPinned,
                      appState.intentGeneration == closeToken else {
                    diagLog.debug("hover-close work aborted: state or intent changed since scheduling")
                    return
                }
                diagLog.debug("hover-close work fired")
                appState.close(force: false, haptic: false)
            }
            hover.collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverCloseDelay, execute: work)
        }
    }

    private var showsAIActivityBanner: Bool {
        !appState.isChargingBannerVisible && !appState.isLowBatteryBannerVisible && aiActivity.visible != nil
    }

    /// Schedules hover-open. It is held while the pointer rests on the AI
    /// banner's quota column, because the collapsed banner has to stay on
    /// screen for its tooltip to appear.
    private func scheduleHoverOpen() {
        guard settings.openOnHover, !appState.isExpanded else { return }
        guard !hover.overQuotaColumn else {
            diagLog.debug("hover-open held: pointer on AI quota column")
            return
        }
        hover.openWork?.cancel()
        let openToken = appState.intentGeneration
        let work = DispatchWorkItem {
            guard hover.isHovering, !hover.overQuotaColumn, !appState.isExpanded,
                  appState.intentGeneration == openToken else {
                diagLog.debug("hover-open work aborted: state or intent changed since scheduling")
                return
            }
            diagLog.debug("hover-open work fired")
            appState.open(haptic: true)
        }
        hover.openWork = work
        if settings.hoverOpenDelay <= 0.01 {
            // One run-loop turn, so a quota-column hover reported by the same
            // mouse event can still hold the open.
            DispatchQueue.main.async(execute: work)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverOpenDelay, execute: work)
        }
    }

    private func handleQuotaHover(_ overQuota: Bool) {
        guard hover.overQuotaColumn != overQuota else { return }
        hover.overQuotaColumn = overQuota
        if overQuota {
            hover.openWork?.cancel()
            hover.openWork = nil
        } else if hover.isHovering, showsAIActivityBanner {
            // The pointer left the column for the rest of the notch, which
            // opens on hover as usual. A column that vanished instead (banner
            // timed out, notch expanded) must not open anything.
            scheduleHoverOpen()
        }
    }
}

private final class ButtonHoverState: ObservableObject {
    @Published var isHovered = false
}

private final class ChargingPulseState: ObservableObject {
    @Published var pulse = false
}

private struct ChargingBannerView: View {
    let percentage: Int
    @StateObject private var anim = ChargingPulseState()

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(anim.pulse ? 0.28 : 0.12))
                    .frame(width: 28, height: 28)
                    .scaleEffect(anim.pulse ? 1.18 : 0.92)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.green)
                    .shadow(color: .green.opacity(0.8), radius: anim.pulse ? 6 : 2)
                    .scaleEffect(anim.pulse ? 1.1 : 0.95)
            }
            .animation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true), value: anim.pulse)

            VStack(alignment: .leading, spacing: 1) {
                Text("กำลังชาร์จแบตเตอรี่ \(percentage)%")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text("เชื่อมต่อสายชาร์จเรียบร้อยแล้ว")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.green.opacity(0.9))
            }

            Spacer()

            BatteryIconView(percentage: percentage, isCharging: true)
        }
        .onAppear {
            anim.pulse = true
        }
        .onDisappear {
            anim.pulse = false
        }
    }
}

private struct BatteryIconView: View {
    let percentage: Int
    let isCharging: Bool

    private var clampedLevel: Int {
        max(0, min(100, percentage))
    }

    // 5-tier fill fraction (20%, 40%, 60%, 80%, 100%) so each level looks clearly distinct
    private var fillFraction: CGFloat {
        switch clampedLevel {
        case ...5: return 0.08
        case 6...25: return 0.20
        case 26...45: return 0.40
        case 46...65: return 0.60
        case 66...85: return 0.80
        default: return 1.0
        }
    }

    private var fillColor: Color {
        if isCharging { return .green }
        switch clampedLevel {
        case ...20: return .red
        case 21...40: return .orange
        case 41...60: return .yellow
        case 61...80: return Color(red: 0.45, green: 0.88, blue: 0.55)
        default: return .green
        }
    }

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .stroke(Color.white.opacity(0.5), lineWidth: 1)
                    .frame(width: 20, height: 10)

                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(fillColor)
                    .frame(width: max(2, 16 * fillFraction), height: 6)
                    .padding(.leading, 2)
                    .animation(.easeInOut(duration: 0.25), value: fillFraction)

                if isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .black))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.75), radius: 1, x: 0, y: 0)
                        .frame(width: 20, height: 10)
                }
            }

            // Battery positive terminal nub
            RoundedRectangle(cornerRadius: 0.8, style: .continuous)
                .fill(Color.white.opacity(0.5))
                .frame(width: 1.6, height: 4)
        }
        .accessibilityLabel("Battery \(clampedLevel) percent\(isCharging ? ", charging" : "")")
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let isActive: Bool
    var activeColor: Color = .blue
    let helpText: String
    let action: () -> Void

    @StateObject private var hoverState = ButtonHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive ? activeColor : .white.opacity(hoverState.isHovered ? 0.95 : 0.6))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(Color.clear)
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
