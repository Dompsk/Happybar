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

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(h.isTargeted ? Color.accentColor.opacity(0.15) : Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(h.isTargeted ? Color.accentColor : Color.white.opacity(0.12),
                                    style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    )
                VStack(spacing: 8) {
                    Image(systemName: "airplayaudio")
                        .font(.system(size: 30))
                        .foregroundStyle(h.isTargeted ? .accentColor : .white.opacity(0.45))
                    Text(h.droppedURLs.isEmpty ? "Drop files here to share" : "\(h.droppedURLs.count) file(s) ready")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                    if !h.droppedURLs.isEmpty {
                        HStack(spacing: 10) {
                            Button("Share / AirDrop") { share() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .accessibilityLabel("Share or AirDrop files")
                            Button("Clear") { h.droppedURLs.removeAll() }
                                .accessibilityLabel("Clear dropped files")
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.6))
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
