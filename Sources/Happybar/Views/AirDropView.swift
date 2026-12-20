import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AirDropHolder: ObservableObject {
    @Published var hostView: NSView?
    @Published var droppedURLs: [URL] = []
    @Published var isTargeted: Bool = false
}

struct AirDropView: View {
    @StateObject private var h = AirDropHolder()
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.isTerminal ? theme.surface.opacity(0.6) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(h.isTargeted ? theme.accentPrimary : (theme.isTerminal ? theme.borderStrong : Color.white.opacity(0.12)),
                                    style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    )
                VStack(spacing: 8) {
                    Image(systemName: "airplayaudio")
                        .font(.system(size: 30))
                        .foregroundStyle(h.isTargeted ? theme.accentPrimary : theme.textMuted)
                    Text(h.droppedURLs.isEmpty ? "Drop files here to share" : "\(h.droppedURLs.count) file(s) ready")
                        .font(theme.font(size: 12, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    if !h.droppedURLs.isEmpty {
                        HStack(spacing: 10) {
                            Button("Share / AirDrop") { share() }
                                .buttonStyle(.borderedProminent)
                                .tint(theme.accentPrimary)
                                .controlSize(.small)
                                .accessibilityLabel("Share or AirDrop files")
                            Button("Clear") { h.droppedURLs.removeAll() }
                                .accessibilityLabel("Clear dropped files")
                                .buttonStyle(.plain)
                                .font(theme.font(size: 10.5))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: $h.isTargeted) { providers in
                handleDrop(providers)
                return true
            }
            .background(NSViewHost(view: $h.hostView))
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        let total = providers.count
        guard total > 0 else { return }

        let collector = DropCollector(total: total)
        let holder = h

        for p in providers {
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                Task { @MainActor in
                    if let done = collector.append(url) {
                        holder.droppedURLs = done
                        if !done.isEmpty {
                            share()
                        }
                    }
                }
            }
        }
    }

    private func share() {
        guard !h.droppedURLs.isEmpty, let view = h.hostView else { return }
        let picker = NSSharingServicePicker(items: h.droppedURLs)
        picker.show(relativeTo: .zero, of: view, preferredEdge: .minY)
    }
}

@MainActor
private final class DropCollector {
    private let total: Int
    private var completed = 0
    private var urls: [URL] = []

    init(total: Int) {
        self.total = total
    }

    func append(_ url: URL?) -> [URL]? {
        if let url { urls.append(url) }
        completed += 1
        return completed >= total ? urls : nil
    }
}

private struct NSViewHost: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        let v = NSView(frame: .zero)
        DispatchQueue.main.async {
            if self.view !== v {
                self.view = v
            }
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
