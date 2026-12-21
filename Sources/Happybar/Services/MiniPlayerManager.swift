import AppKit
import Combine
import os
import SwiftUI
import WebKit

final class MiniPlayerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class MiniPlayerManager: ObservableObject {
    static let shared = MiniPlayerManager()

    @Published var isOpen: Bool = false
    @Published var currentURL: URL?
    @Published var videoTitle: String = "Mini Player"
    @Published var isAlwaysOnTop: Bool = true {
        didSet {
            panel?.level = isAlwaysOnTop ? .floating : .normal
        }
    }

    private var panel: MiniPlayerPanel?
    private var cornerIndex: Int = 2 // 0: bottom-right, 1: top-right, 2: top-left, 3: bottom-left
    private var detectTask: Task<Void, Never>?
    private var openGeneration: UInt64 = 0

    private init() {}

    func toggleFromNowPlaying() {
        if isOpen, let panel, panel.isVisible {
            close()
            return
        }

        SettingsManager.shared.performHaptic(.alignment)
        let title = NowPlayingController.shared.title
        videoTitle = title.isEmpty ? "Mini Player" : title

        // Capture timing/state up front so the Mini Player can start near the
        // current playback position without pausing the browser during detection.
        let preferredBundleId = NowPlayingController.shared.bundleIdentifier
        let startElapsed = NowPlayingController.shared.currentElapsedTime()
        let startTime = Date()
        let wasPlaying = NowPlayingController.shared.isPlaying
        let duration = NowPlayingController.shared.duration

        // Show the panel immediately (with a loading state) so the tap feels
        // instant instead of waiting for AppleScript/browser detection.
        self.open(url: nil)

        detectTask?.cancel()
        openGeneration &+= 1
        let generation = openGeneration

        // Try to detect the active YouTube URL from running browsers off the cooperative thread pool
        detectTask = Task { @MainActor [weak self] in
            let detectedURL: String? = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = Self.detectBrowserYouTubeURL(preferredBundleId: preferredBundleId)
                    continuation.resume(returning: result)
                }
            }
            guard let self, !Task.isCancelled, self.isOpen, self.openGeneration == generation else { return }

            if let urlStr = detectedURL, let embedURL = Self.makeYouTubeEmbedURL(
                from: urlStr,
                startSeconds: {
                    let raw = wasPlaying
                        ? (startElapsed + Date().timeIntervalSince(startTime))
                        : startElapsed
                    let clamped = duration > 0 ? min(raw, duration) : raw
                    return max(0, Int(clamped))
                }()
            ) {
                // Pause browser playback only once the matching Mini Player
                // URL is ready, minimizing the audible gap.
                if wasPlaying {
                    NowPlayingController.shared.pause()
                }
                self.open(url: embedURL)
            } else if let urlStr = detectedURL, let rawURL = URL(string: urlStr),
                      rawURL.scheme?.lowercased() == "https" {
                self.open(url: rawURL)
            } else if !title.isEmpty, let searchURL = Self.makeYouTubeSearchURL(query: title) {
                self.open(url: searchURL)
            } else if let home = URL(string: "https://m.youtube.com") {
                self.open(url: home)
            }
        }
    }

    func open(url: URL?) {
        if let url, url.scheme?.lowercased() != "https" { return }
        currentURL = url

        if let panel {
            panel.orderFrontRegardless()
            isOpen = true
            return
        }

        let width: CGFloat = 320
        let height: CGFloat = 180
        let screen = NSScreen.main ?? NSScreen.screens.first
        let originX = (screen?.visibleFrame.minX ?? 0) + 24
        let originY = (screen?.visibleFrame.maxY ?? 900) - height - 24

        let p = MiniPlayerPanel(
            contentRect: NSRect(x: originX, y: originY, width: width, height: height),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.level = isAlwaysOnTop ? .floating : .normal
        p.minSize = NSSize(width: 260, height: 150)
        p.aspectRatio = NSSize(width: 16, height: 9)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.contentView = NSHostingView(rootView: MiniPlayerView())
        p.orderFrontRegardless()

        self.panel = p
        self.isOpen = true
    }

    func setSize(width: CGFloat) {
        guard let panel else { return }
        let height = round(width * 9.0 / 16.0)
        var frame = panel.frame
        let deltaY = height - frame.height
        frame.origin.y -= deltaY
        frame.size = NSSize(width: width, height: height)
        panel.animator().setFrame(frame, display: true)
    }

    func snapToNextCorner() {
        guard let panel, let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        cornerIndex = (cornerIndex + 1) % 4
        let vis = screen.visibleFrame
        let margin: CGFloat = 24
        let size = panel.frame.size

        let origin: CGPoint
        switch cornerIndex {
        case 0: // Bottom-right
            origin = CGPoint(x: vis.maxX - size.width - margin, y: vis.minY + margin)
        case 1: // Top-right
            origin = CGPoint(x: vis.maxX - size.width - margin, y: vis.maxY - size.height - margin)
        case 2: // Top-left
            origin = CGPoint(x: vis.minX + margin, y: vis.maxY - size.height - margin)
        default: // Bottom-left
            origin = CGPoint(x: vis.minX + margin, y: vis.minY + margin)
        }

        SettingsManager.shared.performHaptic(.alignment)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(NSRect(origin: origin, size: size), display: true)
        }
    }

    func close() {
        openGeneration &+= 1
        detectTask?.cancel()
        detectTask = nil
        panel?.orderOut(nil)
        currentURL = nil
        isOpen = false
    }

    // MARK: - Browser YouTube URL Detection

    private nonisolated static func detectBrowserYouTubeURL(preferredBundleId: String = "") -> String? {
        let preferredApp: String? = {
            let lower = preferredBundleId.lowercased()
            if lower.contains("chrome") { return "Google Chrome" }
            if lower.contains("safari") { return "Safari" }
            if lower.contains("arc") || lower.contains("thebrowser") { return "Arc" }
            if lower.contains("brave") { return "Brave Browser" }
            return nil
        }()

        let scripts: [(app: String, script: String)] = [
            ("Google Chrome", """
                tell application "System Events"
                    if not (exists process "Google Chrome") then return ""
                end tell
                tell application "Google Chrome"
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts/" then
                                return u
                            end if
                        end repeat
                    end repeat
                    return ""
                end tell
            """),
            ("Safari", """
                tell application "System Events"
                    if not (exists process "Safari") then return ""
                end tell
                tell application "Safari"
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts/" then
                                return u
                            end if
                        end repeat
                    end repeat
                    return ""
                end tell
            """),
            ("Arc", """
                tell application "System Events"
                    if not (exists process "Arc") then return ""
                end tell
                tell application "Arc"
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts/" then
                                return u
                            end if
                        end repeat
                    end repeat
                    return ""
                end tell
            """),
            ("Brave Browser", """
                tell application "System Events"
                    if not (exists process "Brave Browser") then return ""
                end tell
                tell application "Brave Browser"
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts/" then
                                return u
                            end if
                        end repeat
                    end repeat
                    return ""
                end tell
            """)
        ]

        var orderedScripts = scripts
        if let preferredApp {
            orderedScripts.sort { lhs, _ in lhs.app == preferredApp }
        }

        for item in orderedScripts {
            if let result = runAppleScript(item.script), !result.isEmpty {
                return result
            }
        }
        return nil
    }

    private nonisolated static func runAppleScript(_ source: String, timeout: TimeInterval = 4.0) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", source]
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return nil
        }

        let finished = OSAllocatedUnfairLock(initialState: false)
        let pid = proc.processIdentifier
        let timeoutWork = DispatchWorkItem {
            finished.withLock { done in
                if !done && pid > 0 {
                    kill(pid, SIGTERM)
                }
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

        let data = (try? out.fileHandleForReading.readToEnd()) ?? Data()
        proc.waitUntilExit()
        finished.withLock { $0 = true }
        timeoutWork.cancel()

        guard proc.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func makeYouTubeSearchURL(query: String) -> URL? {
        var comps = URLComponents(string: "https://m.youtube.com/results")
        comps?.queryItems = [URLQueryItem(name: "search_query", value: query)]
        return comps?.url
    }

    nonisolated static func makeYouTubeEmbedURL(from urlString: String, startSeconds: Int) -> URL? {
        guard let url = URL(string: urlString) else { return nil }
        var videoID: String?

        if let host = url.host, host.contains("youtu.be") {
            videoID = url.pathComponents.first(where: { $0 != "/" })
        } else if url.path.contains("/shorts/") {
            let comps = url.pathComponents
            if let idx = comps.firstIndex(of: "shorts"), idx + 1 < comps.count {
                let candidate = comps[idx + 1]
                if candidate != "/" {
                    videoID = candidate
                }
            }
        } else if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            videoID = comps.queryItems?.first(where: { $0.name == "v" })?.value
        }

        guard let id = videoID, !id.isEmpty,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            return nil
        }
        let start = max(0, startSeconds)
        return URL(string: "https://www.youtube.com/watch?v=\(id)&t=\(start)s")
    }
}

// MARK: - Mini Player SwiftUI View

private final class MiniPlayerHoverState: ObservableObject {
    @Published var isHovering = false
}

struct MiniPlayerView: View {
    @StateObject private var manager = MiniPlayerManager.shared
    @StateObject private var hover = MiniPlayerHoverState()

    var body: some View {
        ZStack(alignment: .top) {
            Color.black

            if let url = manager.currentURL {
                MiniWebView(url: url)
            } else {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Sleek overlay bar on hover (native drag handle + corner snap + size presets + pin + close)
            if hover.isHovering {
                HStack(spacing: 6) {
                    // Draggable title area (click & drag anywhere here to move the window!)
                    ZStack(alignment: .leading) {
                        WindowDragHandle()
                        HStack(spacing: 6) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                            Text(manager.videoTitle)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .allowsHitTesting(false)
                    }
                    .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24)

                    // Quick move to next screen corner
                    Button {
                        manager.snapToNextCorner()
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .help("Move to next corner")

                    // Size presets: S / M / L
                    HStack(spacing: 4) {
                        sizeButton("S", width: 320)
                        sizeButton("M", width: 420)
                        sizeButton("L", width: 560)
                    }

                    // Always-on-top toggle
                    Button {
                        manager.isAlwaysOnTop.toggle()
                    } label: {
                        Image(systemName: manager.isAlwaysOnTop ? "pin.fill" : "pin")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(manager.isAlwaysOnTop ? .blue : .white.opacity(0.85))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .help("Always on top")

                    // Close button
                    Button {
                        manager.close()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.red.opacity(0.8)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .help("Close Mini Player")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    LinearGradient(
                        colors: [Color.black.opacity(0.88), Color.black.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.16)) {
                hover.isHovering = hovering
            }
        }
    }

    private func sizeButton(_ label: String, width: CGFloat) -> some View {
        Button {
            manager.setSize(width: width)
        } label: {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.black.opacity(0.55)))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressButtonStyle())
    }
}

private struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragHandleNSView {
        DragHandleNSView()
    }

    func updateNSView(_ nsView: DragHandleNSView, context: Context) {}

    final class DragHandleNSView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}

private struct MiniWebView: NSViewRepresentable {
    let url: URL

    private static let theatreModeJS = """
    (function() {
        const styleId = 'happybar-mini-player-style';
        function applyStyle() {
            if (!document.getElementById(styleId) && document.head) {
                const style = document.createElement('style');
                style.id = styleId;
                style.textContent = `
                    html, body {
                        margin: 0 !important;
                        padding: 0 !important;
                        overflow: hidden !important;
                        background: #000 !important;
                    }
                    #masthead-container, #secondary, #below, #comments, #related, ytd-mini-guide-renderer, tp-yt-app-drawer, .ytp-chrome-top {
                        display: none !important;
                    }
                    ytd-watch-flexy #player-container-outer,
                    ytd-watch-flexy #player-container-inner,
                    ytd-watch-flexy #player-container,
                    #movie_player,
                    .html5-video-player {
                        position: fixed !important;
                        inset: 0 !important;
                        width: 100vw !important;
                        height: 100vh !important;
                        max-width: 100vw !important;
                        max-height: 100vh !important;
                        margin: 0 !important;
                        padding: 0 !important;
                        z-index: 2147483647 !important;
                        background: #000 !important;
                    }
                    #movie_player video,
                    .html5-main-video {
                        width: 100vw !important;
                        height: 100vh !important;
                        left: 0 !important;
                        top: 0 !important;
                        object-fit: contain !important;
                    }
                `;
                document.head.appendChild(style);
            }
            const video = document.querySelector('video');
            if (!autoPlayed && video) {
                autoPlayed = true;
                if (video.paused) {
                    video.play().catch(() => {});
                }
            }
        }
        let autoPlayed = false;
        applyStyle();
        document.addEventListener('DOMContentLoaded', applyStyle);
        window.addEventListener('yt-navigate-finish', () => {
            autoPlayed = false;
            applyStyle();
        });
        setInterval(applyStyle, 2000);
    })();
    """

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        let userScript = WKUserScript(
            source: Self.theatreModeJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(userScript)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15"
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedURL != url {
            context.coordinator.lastLoadedURL = url
            webView.load(URLRequest(url: url))
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.configuration.userContentController.removeAllUserScripts()
        webView.loadHTMLString("", baseURL: nil)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(lastLoadedURL: url)
    }

    final class Coordinator {
        var lastLoadedURL: URL?
        init(lastLoadedURL: URL?) { self.lastLoadedURL = lastLoadedURL }
    }
}
