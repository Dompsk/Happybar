import AppKit
import ImageIO
import QuickLookThumbnailing
import SwiftUI
import HappybarCore

@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 64
        c.totalCostLimit = 10 * 1024 * 1024 // 10 MB cap
        return c
    }()

    func image(forKey key: String) -> NSImage? {
        cache.object(forKey: key as NSString)
    }

    func setImage(_ image: NSImage, forKey key: String) {
        let cost = max(1, Int(image.size.width * image.size.height * 4))
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    nonisolated static func downsampleImage(at url: URL, maxPixelSize: CGFloat = 128) -> NSImage? {
        let sourceOpts: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOpts as CFDictionary) else {
            return nil
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}

@MainActor
final class ThumbnailLoader: ObservableObject {
    @Published var image: NSImage?
    private var loadedKey: String?
    private var requestID: UUID?
    private var videoRequest: QLThumbnailGenerator.Request?
    nonisolated(unsafe) private var loadTask: Task<Void, Never>?

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "avi", "mkv", "webm"]

    deinit {
        loadTask?.cancel()
    }

    func cancel() {
        requestID = nil
        if let videoRequest { QLThumbnailGenerator.shared.cancel(videoRequest) }
        videoRequest = nil
        loadTask?.cancel()
        loadTask = nil
    }

    func load(item: DownloadItem) {
        let key = "\(item.url.path)|\(item.modifiedDate.timeIntervalSince1970)|\(item.size)"
        if loadedKey == key, image != nil { return }
        cancel()
        let id = UUID()
        requestID = id
        loadedKey = nil
        image = nil

        if let cached = ThumbnailCache.shared.image(forKey: key) {
            loadedKey = key
            self.image = cached
            return
        }

        if item.isImage {
            let url = item.url
            loadTask = Task.detached(priority: .userInitiated) { [weak self] in
                let delays: [UInt64] = [0, 350, 700, 1200]
                var thumb: NSImage? = nil
                for delayMs in delays {
                    if Task.isCancelled { return }
                    if delayMs > 0 {
                        try? await Task.sleep(for: .milliseconds(delayMs))
                        if Task.isCancelled { return }
                    }
                    thumb = ThumbnailCache.downsampleImage(at: url, maxPixelSize: 128)
                    if thumb != nil { break }
                }
                if Task.isCancelled { return }
                await MainActor.run { [weak self] in
                    guard let self, self.requestID == id else { return }
                    if let thumb {
                        self.loadedKey = key
                        ThumbnailCache.shared.setImage(thumb, forKey: key)
                    }
                    self.image = thumb
                }
            }
        } else if Self.videoExtensions.contains(item.url.pathExtension.lowercased()) {
            // Screen recordings & movies: generate a real first-frame thumbnail
            // via QuickLook (falls back to the generic file icon on failure).
            let url = item.url
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: 160, height: 160),
                scale: 2,
                representationTypes: [.thumbnail, .lowQualityThumbnail]
            )
            videoRequest = request
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] thumbnail, _ in
                // QLThumbnailRepresentation is not Sendable: extract image data
                // here (on the callback queue) and only send Data to the main actor.
                let imageData = thumbnail?.nsImage.tiffRepresentation
                Task { @MainActor [weak self] in
                    guard let self, self.requestID == id else { return }
                    self.videoRequest = nil
                    self.loadedKey = key
                    if let imageData, let image = NSImage(data: imageData) {
                        ThumbnailCache.shared.setImage(image, forKey: key)
                        self.image = image
                    } else {
                        let icon = NSWorkspace.shared.icon(forFile: url.path)
                        icon.size = NSSize(width: 64, height: 64)
                        ThumbnailCache.shared.setImage(icon, forKey: key)
                        self.image = icon
                    }
                }
            }
        } else {
            let icon = NSWorkspace.shared.icon(forFile: item.url.path)
            icon.size = NSSize(width: 64, height: 64)
            ThumbnailCache.shared.setImage(icon, forKey: key)
            loadedKey = key
            self.image = icon
        }
    }
}

struct FileThumbnail: View {
    let item: DownloadItem
    var size: CGFloat = 52
    @StateObject private var loader = ThumbnailLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                if item.isImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                        )
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size, height: size)
                }
            } else {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(Color.clear)
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: item.isImage ? "photo" : "doc.fill")
                            .font(.system(size: size * 0.4))
                            .foregroundStyle(.white.opacity(0.4))
                    )
            }
        }
        .onAppear { loader.load(item: item) }
        .onChange(of: item) { _, newItem in loader.load(item: newItem) }
        .onDisappear { loader.cancel() }
    }
}
