import Foundation

struct DownloadItem: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    let name: String
    let isImage: Bool
    let modifiedDate: Date
    let size: Int64

    static func == (lhs: DownloadItem, rhs: DownloadItem) -> Bool {
        lhs.url == rhs.url && lhs.modifiedDate == rhs.modifiedDate && lhs.size == rhs.size
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(url)
        hasher.combine(modifiedDate)
        hasher.combine(size)
    }
}
