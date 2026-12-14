import AppKit
import Combine
import Foundation

enum ClipboardContent: Equatable {
    case text(String)
    case image(Data) // PNG data
}

struct ClipboardEntry: Identifiable, Equatable {
    let id: UUID
    let content: ClipboardContent
    let date: Date
    var isPinned: Bool
    let thumbnail: NSImage?

    var textValue: String? {
        if case .text(let s) = content { return s }
        return nil
    }

    var isImage: Bool {
        if case .image = content { return true }
        return false
    }

    static func == (lhs: ClipboardEntry, rhs: ClipboardEntry) -> Bool {
        lhs.id == rhs.id && lhs.isPinned == rhs.isPinned && lhs.content == rhs.content
    }
}

@MainActor
final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()

    @Published var entries: [ClipboardEntry] = []

    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let maxEntries = 25
    private let maxImages = 6
    private let pinnedDefaultsKey = "happybar.pinnedClipboardTexts"

    private init() {
        loadPinnedTexts()
        captureCurrent()
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboard()
            }
        }
        t.tolerance = 0.35
        timer = t
    }

    private func loadPinnedTexts() {
        guard let saved = UserDefaults.standard.stringArray(forKey: pinnedDefaultsKey) else { return }
        for text in saved.reversed() {
            entries.insert(
                ClipboardEntry(id: UUID(), content: .text(text), date: Date(), isPinned: true, thumbnail: nil),
                at: 0
            )
        }
    }

    private func savePinnedTexts() {
        let pinned = entries.compactMap { $0.isPinned ? $0.textValue : nil }
        UserDefaults.standard.set(pinned, forKey: pinnedDefaultsKey)
    }

    private func checkPasteboard() {
        let count = NSPasteboard.general.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        captureCurrent()
    }

    private func captureCurrent() {
        let pb = NSPasteboard.general

        // 1. Check image first (screenshots / copied images) when no plain text is present or image types exist
        if let pngData = extractImagePNGData(from: pb) {
            if let existing = entries.first(where: { $0.content == .image(pngData) }) {
                moveToTop(existing)
                return
            }
            let thumb = makeThumbnail(from: pngData)
            let entry = ClipboardEntry(id: UUID(), content: .image(pngData), date: Date(), isPinned: false, thumbnail: thumb)
            insertEntry(entry)
            return
        }

        // 2. Check plain text
        if let str = pb.string(forType: .string) {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }

            if let existing = entries.first(where: { $0.textValue == str }) {
                moveToTop(existing)
                return
            }
            let entry = ClipboardEntry(id: UUID(), content: .text(str), date: Date(), isPinned: false, thumbnail: nil)
            insertEntry(entry)
        }
    }

    private func extractImagePNGData(from pb: NSPasteboard) -> Data? {
        // Avoid treating plain text with RTF/HTML as an image
        if let str = pb.string(forType: .string), !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Only treat as image if pasteboard explicitly has PNG or TIFF image data
            if pb.data(forType: .png) == nil && pb.data(forType: .tiff) == nil {
                return nil
            }
        }
        if let png = pb.data(forType: .png), png.count <= 15 * 1024 * 1024 {
            return png
        }
        if let tiff = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]),
           png.count <= 15 * 1024 * 1024 {
            return png
        }
        return nil
    }

    private func makeThumbnail(from data: Data) -> NSImage? {
        guard let img = NSImage(data: data) else { return nil }
        let maxDim: CGFloat = 96
        let size = img.size
        guard size.width > 0 && size.height > 0 else { return img }
        let scale = min(maxDim / size.width, maxDim / size.height, 1.0)
        let targetSize = NSSize(width: max(1, round(size.width * scale)), height: max(1, round(size.height * scale)))
        let thumb = NSImage(size: targetSize)
        thumb.lockFocus()
        img.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        thumb.unlockFocus()
        return thumb
    }

    private func moveToTop(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
        let updated = ClipboardEntry(
            id: entry.id,
            content: entry.content,
            date: Date(),
            isPinned: entry.isPinned,
            thumbnail: entry.thumbnail
        )
        insertEntry(updated)
    }

    private func insertEntry(_ entry: ClipboardEntry) {
        entries.insert(entry, at: 0)
        sortAndTrim()
    }

    private func sortAndTrim() {
        let pinned = entries.filter { $0.isPinned }
        var unpinned = entries.filter { !$0.isPinned }

        // Cap unpinned images
        var imgCount = pinned.filter { $0.isImage }.count
        unpinned = unpinned.filter { item in
            if item.isImage {
                if imgCount >= maxImages { return false }
                imgCount += 1
            }
            return true
        }

        let allowedUnpinned = max(0, maxEntries - pinned.count)
        if unpinned.count > allowedUnpinned {
            unpinned = Array(unpinned.prefix(allowedUnpinned))
        }
        entries = pinned + unpinned
    }

    func copy(_ entry: ClipboardEntry) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch entry.content {
        case .text(let str):
            pb.setString(str, forType: .string)
        case .image(let pngData):
            pb.setData(pngData, forType: .png)
            if let img = NSImage(data: pngData), let tiff = img.tiffRepresentation {
                pb.setData(tiff, forType: .tiff)
            }
        }
        lastChangeCount = pb.changeCount
        SettingsManager.shared.performHaptic(.generic)
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let idx = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[idx].isPinned.toggle()
        sortAndTrim()
        savePinnedTexts()
        SettingsManager.shared.performHaptic(.alignment)
    }

    func remove(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
        savePinnedTexts()
    }

    func clearUnpinned() {
        entries.removeAll { !$0.isPinned }
        SettingsManager.shared.performHaptic(.generic)
    }
}
