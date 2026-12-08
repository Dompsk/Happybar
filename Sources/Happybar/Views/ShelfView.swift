import AppKit
import SwiftUI
import UniformTypeIdentifiers

private final class ShelfDropState: ObservableObject {
    @Published var isTargeted = false
}

struct ShelfView: View {
    @StateObject private var shelf = ShelfManager.shared
    @StateObject private var dropState = ShelfDropState()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("File Shelf")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Text("Drag files here to hold temporarily")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                if !shelf.items.isEmpty {
                    Button {
                        shelf.clear()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                }
            }

            if shelf.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(dropState.isTargeted ? .blue : .white.opacity(0.4))
                    Text("Drop files here to stash them")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Drag them out anytime into chats, browser, or Finder")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(dropState.isTargeted ? 0.12 : 0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    dropState.isTargeted ? Color.blue : Color.white.opacity(0.12),
                                    style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                                )
                        )
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(shelf.items) { item in
                            ShelfItemCard(item: item) {
                                shelf.remove(item)
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(dropState.isTargeted ? 0.1 : 0.03))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(dropState.isTargeted ? Color.blue : Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropState.isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in
                        ShelfManager.shared.add(urls: [url])
                    }
                }
            }
        }
        return true
    }
}

private struct ShelfItemCard: View {
    let item: ShelfItem
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 6) {
                Image(nsImage: iconForFile(item.url))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                Text(item.name)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 68)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
            .onTapGesture { NSWorkspace.shared.open(item.url) }

            Button {
                onRemove()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
                    .background(Circle().fill(Color.black.opacity(0.7)))
            }
            .buttonStyle(.plain)
            .offset(x: 4, y: -4)
        }
    }

    private func iconForFile(_ url: URL) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        return icon
    }
}
