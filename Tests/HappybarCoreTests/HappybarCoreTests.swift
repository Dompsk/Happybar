import XCTest
@testable import HappybarCore

final class HappybarCoreTests: XCTestCase {
    func testDownloadFiltering() {
        let items = [
            DownloadItem(url: URL(fileURLWithPath: "/tmp/a.png"), name: "a.png", isImage: true, modifiedDate: Date(), size: 1),
            DownloadItem(url: URL(fileURLWithPath: "/tmp/b.txt"), name: "b.txt", isImage: false, modifiedDate: Date(), size: 2)
        ]
        let images = DownloadFiltering.filteredImages(items, filter: .images, searchText: "")
        XCTAssertEqual(images.count, 1)
        let files = DownloadFiltering.filteredFiles(items, filter: .files, searchText: "b")
        XCTAssertEqual(files.count, 1)
        let none = DownloadFiltering.filteredImages(items, filter: .files, searchText: "")
        XCTAssertTrue(none.isEmpty)
    }

    func testClipboardHistoryDedupAndCap() {
        var history = ClipboardHistory(maxEntries: 2)
        XCTAssertTrue(history.add("hello"))
        XCTAssertTrue(history.add("world"))
        XCTAssertTrue(history.add("hello"))
        XCTAssertEqual(history.entries.count, 2)
        XCTAssertEqual(history.entries.first?.text, "hello")
        history.remove(text: "world")
        XCTAssertEqual(history.entries.count, 1)
        history.clear()
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testClipboardHistoryIgnoresEmpty() {
        var history = ClipboardHistory()
        XCTAssertFalse(history.add("   "))
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testShelfRecordCodableRoundTrip() throws {
        let record = ShelfRecord(lastKnownPath: "/tmp/file.txt", lastKnownName: "file.txt")
        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(ShelfRecord.self, from: data)
        XCTAssertEqual(decoded.id, record.id)
        XCTAssertEqual(decoded.lastKnownPath, record.lastKnownPath)
    }
}