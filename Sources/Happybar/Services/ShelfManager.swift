import AppKit
import Combine
import Foundation

struct ShelfItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }
}

@MainActor
final class ShelfManager: ObservableObject {
    static let shared = ShelfManager()

    @Published var items: [ShelfItem] = []

    private init() {}

    func add(urls: [URL]) {
        for url in urls {
            if !items.contains(where: { $0.url == url }) {
                items.insert(ShelfItem(url: url), at: 0)
            }
        }
        SettingsManager.shared.performHaptic(.alignment)
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
    }

    func clear() {
        items.removeAll()
        SettingsManager.shared.performHaptic(.generic)
    }
}
