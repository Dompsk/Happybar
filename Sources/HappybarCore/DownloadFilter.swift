import Foundation

public enum DownloadFilter: String, CaseIterable, Sendable {
    case all = "All"
    case images = "Images"
    case files = "Files"

    public var includesImages: Bool {
        self == .all || self == .images
    }

    public var includesFiles: Bool {
        self == .all || self == .files
    }
}

public enum DownloadFiltering {
    public static func matches(_ item: DownloadItem, searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return item.name.localizedCaseInsensitiveContains(query)
    }

    public static func filteredImages(
        _ items: [DownloadItem],
        filter: DownloadFilter,
        searchText: String
    ) -> [DownloadItem] {
        guard filter.includesImages else { return [] }
        return items.filter { $0.isImage && matches($0, searchText: searchText) }
    }

    public static func filteredFiles(
        _ items: [DownloadItem],
        filter: DownloadFilter,
        searchText: String
    ) -> [DownloadItem] {
        guard filter.includesFiles else { return [] }
        return items.filter { !$0.isImage && matches($0, searchText: searchText) }
    }
}