import AppKit
import SwiftUI

@MainActor
private final class BootSplashState: ObservableObject {
    @Published var step: Int = 0
    @Published var cursorVisible: Bool = true
    @Published var dismissed: Bool = false
    @Published var appeared: Bool = false
    var sequenceTask: Task<Void, Never>?
    var blinkTask: Task<Void, Never>?

    func stopTasks() {
        sequenceTask?.cancel()
        sequenceTask = nil
        blinkTask?.cancel()
        blinkTask = nil
    }
}

struct BootSplashView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsManager.shared
    @StateObject private var state = BootSplashState()

    private var theme: HappybarTheme {
        settings.appTheme == .pureBlack ? .workspaceMono : settings.appTheme
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                // Top bar inside splash with brand badge & Skip Esc pill
                HStack {
                    HStack(spacing: 8) {
                        Text("happybar@\(AppVersion.current)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                        ThemeAccentBar(theme: theme, height: 3)
                            .frame(width: 48)
                    }

                    Spacer()

                    Button {
                        finishSplash()
                    } label: {
                        HStack(spacing: 6) {
                            Text("Skip")
                                .foregroundStyle(theme.textSecondary)
                            Text("Esc")
                                .foregroundStyle(theme.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(theme.surfaceElevated)
                                .cornerRadius(4)
                        }
                        .font(.system(size: 11, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(theme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 999)
                                .stroke(theme.border, lineWidth: 1)
                        )
                        .cornerRadius(999)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.escape, modifiers: [])
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 16)

                // Terminal Boot Card
                VStack(alignment: .leading, spacing: 0) {
                    // Terminal header + 4-color legend
                    HStack(spacing: 10) {
                        Text("~/Happybar  notch-boot")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        HStack(spacing: 10) {
                            legendItem("string", theme.accentPrimary)
                            legendItem("number", theme.accentTertiary)
                            legendItem("bool", theme.accentSecondary)
                            legendItem("layout", theme.accentQuaternary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(theme.surfaceElevated)

                    ThemeAccentBar(theme: theme, height: 2)

                    // Streamed zsh boot log
                    VStack(alignment: .leading, spacing: 6) {
                        if state.step >= 1 {
                            promptLine("check-modules media shelf clipboard calendar trackpad")
                        }
                        if state.step >= 2 {
                            HStack(spacing: 8) {
                                Text("  found")
                                    .foregroundStyle(theme.textMuted)
                                Text("5")
                                    .foregroundStyle(theme.accentTertiary)
                                Text("of 5 notch modules ·")
                                    .foregroundStyle(theme.textMuted)
                                Text("0 vulnerabilities")
                                    .foregroundStyle(theme.accentSecondary)
                            }
                        }
                        if state.step >= 3 {
                            promptLine("happybar --mode notch --live")
                        }
                        if state.step >= 4 {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("  > happybar@\(AppVersion.current) live")
                                    .foregroundStyle(theme.textSecondary)
                                HStack(spacing: 6) {
                                    Text("  SwiftUI 6 (macOS native)")
                                        .foregroundStyle(theme.textPrimary)
                                    Text("· Ready in 98ms")
                                        .foregroundStyle(theme.accentSecondary)
                                }
                            }
                        }
                        if state.step >= 5 {
                            HStack(spacing: 8) {
                                Text("  GET")
                                    .foregroundStyle(theme.accentQuaternary)
                                Text("/api/notch/status")
                                    .foregroundStyle(theme.textPrimary)
                                Text("200")
                                    .foregroundStyle(theme.accentSecondary)
                                Text("in 24ms")
                                    .foregroundStyle(theme.textMuted)
                            }
                        }
                        if state.step >= 6 {
                            syntaxColoredJSON
                                .padding(.top, 4)
                        }

                        // Active prompt with blinking block cursor
                        HStack(spacing: 6) {
                            Text("happybar@macos ~ %")
                                .foregroundStyle(theme.textMuted)
                            Rectangle()
                                .fill(theme.accentPrimary)
                                .frame(width: 8, height: 14)
                                .opacity(state.cursorVisible ? 1 : 0.1)
                        }
                        .padding(.top, 6)
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: 245, alignment: .topLeading)
                }
                .background(theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(theme.borderStrong, lineWidth: 1)
                )
                .cornerRadius(12)
                .padding(.horizontal, 22)

                // Footer
                HStack {
                    Text("macOS Notch Utility · Media / Shelf / Clipboard / Trackpad / AI")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(theme.textMuted)
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 18)
            }
            .frame(width: 660)
            .background(theme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(theme.borderStrong, lineWidth: 1)
            )
            .shadow(color: (theme.isTerminal && settings.themeBorderGlow ? theme.glowColor.opacity(0.28) : Color.black.opacity(0.65)), radius: 28, x: 0, y: 14)
            .scaleEffect(state.appeared ? (state.dismissed ? 1.02 : 1.0) : 0.96)
            .opacity(state.appeared ? (state.dismissed ? 0.0 : 1.0) : 0.0)
        }
        .padding(36)
        .onAppear {
            startSequence()
        }
        .onDisappear {
            state.stopTasks()
        }
    }

    private func legendItem(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.textMuted)
        }
    }

    private func promptLine(_ cmd: String) -> some View {
        HStack(spacing: 6) {
            Text("happybar@macos ~ %")
                .foregroundStyle(theme.textMuted)
            Text(cmd)
                .foregroundStyle(theme.textPrimary)
        }
    }

    private var syntaxColoredJSON: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("  {").foregroundStyle(theme.accentQuaternary)
            jsonRow(key: "\"app\"", value: "\"Happybar\"", color: theme.accentPrimary, trailing: ",")
            jsonRow(key: "\"theme\"", value: "\"\(settings.appTheme.rawValue)\"", color: theme.accentPrimary, trailing: ",")
            jsonRow(key: "\"agents\"", value: "[\"claude\", \"codex\", \"opencode\", \"gemini\"]", color: theme.accentPrimary, trailing: ",")
            jsonRow(key: "\"modules\"", value: "5", color: theme.accentTertiary, trailing: ",")
            jsonRow(key: "\"ready\"", value: "true", color: theme.accentSecondary, trailing: "")
            Text("  }").foregroundStyle(theme.accentQuaternary)
        }
    }

    private func jsonRow(key: String, value: String, color: Color, trailing: String) -> some View {
        HStack(spacing: 0) {
            Text("    \(key): ")
                .foregroundStyle(theme.textSecondary)
            Text(value)
                .foregroundStyle(color)
            Text(trailing)
                .foregroundStyle(theme.textMuted)
        }
    }

    private func startSequence() {
        if reduceMotion {
            state.step = 6
            state.appeared = true
            state.sequenceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                finishSplash()
            }
            return
        }

        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            state.appeared = true
        }

        state.blinkTask = Task { @MainActor in
            while !Task.isCancelled && !state.dismissed {
                try? await Task.sleep(for: .milliseconds(420))
                guard !Task.isCancelled else { return }
                state.cursorVisible.toggle()
            }
        }

        state.sequenceTask = Task { @MainActor in
            let delays: [Int] = [140, 260, 240, 280, 250, 300]
            for (idx, ms) in delays.enumerated() {
                guard !Task.isCancelled, !state.dismissed else { return }
                try? await Task.sleep(for: .milliseconds(ms))
                guard !Task.isCancelled, !state.dismissed else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    state.step = idx + 1
                }
            }

            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            finishSplash()
        }
    }

    private func finishSplash() {
        guard !state.dismissed else { return }
        SettingsManager.shared.performHaptic(.alignment)
        state.stopTasks()
        if reduceMotion {
            state.dismissed = true
            onFinish()
            return
        }
        withAnimation(.easeInOut(duration: 0.30)) {
            state.dismissed = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            onFinish()
        }
    }
}

final class BootSplashWindowController {
    @MainActor static let shared = BootSplashWindowController()

    private var window: NSPanel?

    @MainActor
    func show() {
        if let existing = window {
            existing.orderOut(nil)
            window = nil
        }

        let width: CGFloat = 732
        let height: CGFloat = 480
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame: NSRect
        if let vis = screen?.visibleFrame {
            frame = NSRect(
                x: vis.midX - width / 2,
                y: vis.midY - height / 2,
                width: width,
                height: height
            )
        } else {
            frame = NSRect(x: 200, y: 200, width: width, height: height)
        }

        let panel = NotchPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.level = .mainMenu + 4
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false

        let splash = BootSplashView { [weak self] in
            self?.dismiss()
        }
        panel.contentView = NSHostingView(rootView: splash)
        panel.makeKeyAndOrderFront(nil)
        self.window = panel
    }

    @MainActor
    func dismiss() {
        window?.orderOut(nil)
        window = nil
    }
}
