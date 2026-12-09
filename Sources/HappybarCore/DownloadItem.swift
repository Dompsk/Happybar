import Foundation

public struct DownloadItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let isImage: Bool
    public let modifiedDate: Date
    public let size: Int64

    public init(url: URL, name: String, isImage: Bool, modifiedDate: Date, size: Int64) {
        self.url = url
        self.name = name
        self.isImage = isImage
        self.modifiedDate = modifiedDate
        self.size = size
    }

    public static func == (lhs: DownloadItem, rhs: DownloadItem) -> Bool {
        lhs.url == rhs.url && lhs.modifiedDate == rhs.modifiedDate && lhs.size == rhs.size
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(url)
        hasher.combine(modifiedDate)
        hasher.combine(size)
    }
}