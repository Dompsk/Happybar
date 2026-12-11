import Combine
import Foundation

public struct ShelfRecord: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var bookmarkData: Data?
    public var lastKnownPath: String
    public var lastKnownName: String

    public init(id: UUID = UUID(), bookmarkData: Data? = nil, lastKnownPath: String, lastKnownName: String) {
        self.id = id
        self.bookmarkData = bookmarkData
        self.lastKnownPath = lastKnownPath
        self.lastKnownName = lastKnownName
    }
}

public struct ShelfItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let record: ShelfRecord
    public let url: URL?

    public var isAvailable: Bool { url != nil }

    public var displayName: String {
        url?.lastPathComponent ?? record.lastKnownName
    }

    public init(id: UUID, record: ShelfRecord, url: URL?) {
        self.id = id
        self.record = record
        self.url = url
    }

    public static func == (lhs: ShelfItem, rhs: ShelfItem) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(url)
    }
}

@MainActor
public final class ShelfStore: ObservableObject {
    public static let shared = ShelfStore()

    @Published public private(set) var records: [ShelfRecord] = []
    @Published public private(set) var items: [ShelfItem] = []
    @Published public private(set) var lastError: String? = nil

    private let fileManager = FileManager.default
    private var storageURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Happybar/Shelf/shelf.json", isDirectory: false)
    }

    private init() {
        load()
    }

    // MARK: - Public API

    public func add(urls: [URL]) {
        for url in urls {
            let standardized = url.standardizedFileURL
            // Remove any existing record pointing to the same file (MRU).
            // Unavailable records resolve to nil, so also match on the
            // last known path or duplicates of missing files would pile up.
            records.removeAll { record in
                resolvedURL(for: record)?.standardizedFileURL == standardized
                    || record.lastKnownPath == standardized.path
            }
            let record = ShelfRecord(
                bookmarkData: Self.makeBookmark(for: url),
                lastKnownPath: url.path,
                lastKnownName: url.lastPathComponent
            )
            records.insert(record, at: 0)
        }
        persist()
        refreshItems()
    }

    public func remove(_ item: ShelfItem) {
        records.removeAll { $0.id == item.id }
        persist()
        refreshItems()
    }

    public func remove(id: UUID) {
        records.removeAll { $0.id == id }
        persist()
        refreshItems()
    }

    public func clear() {
        records.removeAll()
        persist()
        refreshItems()
    }

    // MARK: - Persistence

    private func load() {
        let url = storageURL
        guard fileManager.fileExists(atPath: url.path) else {
            records = []
            refreshItems()
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([ShelfRecord].self, from: data)
            records = decoded
            lastError = nil
        } catch {
            records = []
            lastError = "Could not load saved shelf items."
        }
        refreshItems()
    }

    private func persist() {
        let url = storageURL
        do {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(records)
            try data.write(to: url, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Could not save shelf items."
        }
    }

    // MARK: - Resolution

    private func refreshItems() {
        var updated = records
        var refreshedBookmark = false
        let resolvedItems: [ShelfItem] = updated.enumerated().map { index, record in
            var record = record
            let url = resolvedURL(for: &record, refreshed: &refreshedBookmark)
            updated[index] = record
            return ShelfItem(id: record.id, record: record, url: url)
        }
        records = updated
        items = resolvedItems
        if refreshedBookmark {
            persist()
        }
    }

    private func resolvedURL(for record: ShelfRecord) -> URL? {
        var record = record
        var refreshed = false
        return resolvedURL(for: &record, refreshed: &refreshed)
    }

    private func resolvedURL(for record: inout ShelfRecord, refreshed: inout Bool) -> URL? {
        if let data = record.bookmarkData {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                if stale {
                    if let newData = Self.makeBookmark(for: url) {
                        record.bookmarkData = newData
                        refreshed = true
                    }
                }
                return url
            }
        }
        // Fallback to last known path if the file still exists there.
        let fallback = URL(fileURLWithPath: record.lastKnownPath)
        if fileManager.fileExists(atPath: fallback.path) {
            if record.bookmarkData == nil, let newData = Self.makeBookmark(for: fallback) {
                record.bookmarkData = newData
                refreshed = true
            }
            return fallback
        }
        return nil
    }

    private static func makeBookmark(for url: URL) -> Data? {
        try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
}