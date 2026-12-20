import AppKit
import SwiftUI
import UniformTypeIdentifiers
import HappybarCore

private final class ShelfDropState: ObservableObject {
    @Published var isTargeted = false
}

struct ShelfView: View {
    @StateObject private var shelf = ShelfStore.shared
    @StateObject private var dropState = ShelfDropState()
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("File Shelf")
                    .font(theme.font(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Drag files here to hold temporarily")
                    .font(theme.font(size: 10.5))
                    .foregroundStyle(theme.textMuted)
                Spacer()
                if !shelf.items.isEmpty {
                    Button {
                        shelf.clear()
                        SettingsManager.shared.performHaptic(.generic)
                    } label: {
                        Text("Clear")
                            .font(theme.font(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                }
            }

            if let error = shelf.lastError {
                Text(error)
                    .font(theme.font(size: 10.5))
                    .foregroundStyle(.orange)
            }

            if shelf.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(dropState.isTargeted ? theme.accentPrimary : theme.textMuted)
                    Text("Drop files here to stash them")
                        .font(theme.font(size: 12, weight: .medium))
                        .foregroundStyle(theme.textPrimary.opacity(0.82))
                    Text("Drag them out anytime into chats, browser, or Finder")
                        .font(theme.font(size: 10))
                        .foregroundStyle(theme.textMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.isTerminal ? theme.surface.opacity(0.6) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    dropState.isTargeted ? theme.accentPrimary : (theme.isTerminal ? theme.borderStrong : Color.white.opacity(0.12)),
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
                                SettingsManager.shared.performHaptic(.generic)
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.isTerminal ? theme.surface.opacity(0.6) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(dropState.isTargeted ? theme.accentPrimary : (theme.isTerminal ? theme.border : Color.white.opacity(0.08)), lineWidth: 1)
                        )
                )
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropState.isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    ShelfStore.shared.add(urls: [url])
                    SettingsManager.shared.performHaptic(.alignment)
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
                if let url = item.url {
                    Image(nsImage: CachedIcon.icon(for: url))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.orange)
                        .frame(width: 44, height: 44)
                }
                Text(item.displayName)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(item.isAvailable ? 0.85 : 0.55))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 68)
                if !item.isAvailable {
                    Text("Unavailable")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.orange.opacity(0.85))
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onTapGesture {
                if let url = item.url { NSWorkspace.shared.open(url) }
            }
            .accessibilityLabel(item.displayName)
            .onDrag {
                if let url = item.url {
                    return NSItemProvider(contentsOf: url) ?? NSItemProvider()
                }
                return NSItemProvider()
            }

            Button { onRemove() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
                    .background(Circle().fill(Color.clear))
            }
            .buttonStyle(.plain)
            .offset(x: 4, y: -4)
        }
    }
}

// MARK: - Icon cache

private final class CachedIcon {
    @MainActor static let cache = NSCache<NSString, NSImage>()

    @MainActor static func icon(for url: URL) -> NSImage {
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        cache.setObject(icon, forKey: key)
        return icon
    }
}