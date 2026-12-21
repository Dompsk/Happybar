import Foundation

public struct AIActivityRecord: Identifiable, Sendable {
    public let id = UUID()
    public let provider: String
    public let session: String
    public let phase: String
    public let tool: String
    public let timestamp: Date
    public let summary: String

    public init(provider: String, session: String, phase: String, tool: String,
                timestamp: Date = Date(), summary: String) {
        self.provider = provider
        self.session = session
        self.phase = phase
        self.tool = tool
        self.timestamp = timestamp
        self.summary = summary
    }
}

public struct AIActivityHistory {
    private var storage: [AIActivityRecord?]
    private var nextIndex = 0

    public init(maxEntries: Int = 50) {
        storage = Array(repeating: nil, count: max(1, maxEntries))
    }

    public func records(provider: String? = nil, phase: String? = nil) -> [AIActivityRecord] {
        (0..<storage.count).compactMap { offset in
            let index = (nextIndex + storage.count - 1 - offset) % storage.count
            guard let record = storage[index],
                  provider == nil || record.provider == provider,
                  phase == nil || record.phase == phase else { return nil }
            return record
        }
    }

    @discardableResult
    public mutating func append(_ record: AIActivityRecord) -> Bool {
        guard record.session != "preview" else { return false }
        let latest = records(provider: record.provider).first { $0.session == record.session }
        if let latest, latest.phase == record.phase, latest.tool == record.tool { return false }
        storage[nextIndex] = record
        nextIndex = (nextIndex + 1) % storage.count
        return true
    }

    public mutating func clear() {
        self = Self(maxEntries: storage.count)
    }
}
