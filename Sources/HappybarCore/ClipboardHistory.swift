import Foundation

public struct ClipboardEntry: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    public let date: Date

    public init(id: UUID = UUID(), text: String, date: Date = Date()) {
        self.id = id
        self.text = text
        self.date = date
    }
}

public struct ClipboardHistory {
    public private(set) var entries: [ClipboardEntry] = []
    public let maxEntries: Int

    public init(maxEntries: Int = 20, entries: [ClipboardEntry] = []) {
        self.maxEntries = max(1, maxEntries)
        self.entries = entries
    }

    public mutating func add(_ text: String, now: Date = Date()) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        entries.removeAll { $0.text == text }
        entries.insert(ClipboardEntry(text: text, date: now), at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        return true
    }

    public mutating func remove(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func remove(text: String) {
        entries.removeAll { $0.text == text }
    }

    public mutating func clear() {
        entries.removeAll()
    }
}

public enum ClipboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case images = "Images"

    public var id: String { rawValue }

    public func search<Entry>(
        _ entries: [Entry], query: String, text: KeyPath<Entry, String?>,
        isPinned: KeyPath<Entry, Bool>, isImage: KeyPath<Entry, Bool>
    ) -> [Entry] {
        let tokens = query.split(whereSeparator: \.isWhitespace)
        return entries.filter { entry in
            if self == .pinned && !entry[keyPath: isPinned] { return false }
            let image = entry[keyPath: isImage]
            if self == .images && !image { return false }
            let searchableText = image ? "image screenshot photo รูปภาพ ภาพหน้าจอ" : (entry[keyPath: text] ?? "")
            return tokens.allSatisfy {
                searchableText.range(of: $0, options: .caseInsensitive) != nil
            }
        }
    }
}
