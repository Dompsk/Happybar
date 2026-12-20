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

    func testScreenshotDetection() {
        XCTAssertTrue(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screenshot 2026-12-11 at 10.00.00.png")))
        XCTAssertTrue(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screen Shot 2026-12-11 at 10.00.00.png")))
        XCTAssertTrue(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/ภาพถ่ายหน้าจอ 2569-12-11 เวลา 00.23.51.png")))
        XCTAssertFalse(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/photo.png")))
        XCTAssertFalse(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screenshot notes.txt")))
    }

    func testScreenshotLatestCapsAt15NewestFirst() {
        let base = Date(timeIntervalSince1970: 0)
        var items: [DownloadItem] = []
        for i in 0..<20 {
            // Each entry needs its own URL; the name must start with the screenshot prefix.
            let url = URL(fileURLWithPath: "/tmp/Screenshot \(i).png")
            items.append(DownloadItem(url: url, name: url.lastPathComponent, isImage: true,
                                      modifiedDate: base.addingTimeInterval(TimeInterval(i)), size: 1))
        }
        items.append(DownloadItem(url: URL(fileURLWithPath: "/tmp/not-a-screenshot.png"), name: "not-a-screenshot.png",
                                  isImage: true, modifiedDate: base.addingTimeInterval(9999), size: 1))
        let latest = ScreenshotDetection.latest(from: items)
        XCTAssertEqual(latest.count, 15)
        XCTAssertEqual(latest.first?.name, "Screenshot 19.png")
        XCTAssertEqual(latest.last?.name, "Screenshot 5.png")
    }

    func testScreenRecordingDetection() {
        XCTAssertTrue(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/Screen Recording 2026-12-11 at 11.10.31.mov")))
        XCTAssertTrue(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/การบันทึกหน้าจอ 2569-12-11 เวลา 11.10.31.mov")))
        XCTAssertTrue(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/Screen Recording 2026-12-11 at 11.10.31.mp4")))
        XCTAssertFalse(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/ภาพถ่ายหน้าจอ 2569-12-11.png")))
        XCTAssertFalse(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/การบันทึกหน้าจอ 2569-12-11.mov")))
    }

    func testLatestRecordingsCapsAt2NewestFirst() {
        let base = Date(timeIntervalSince1970: 0)
        var items: [DownloadItem] = []
        for i in 0..<8 {
            let url = URL(fileURLWithPath: "/tmp/Screen Recording \(i).mov")
            items.append(DownloadItem(url: url, name: url.lastPathComponent, isImage: false,
                                      modifiedDate: base.addingTimeInterval(TimeInterval(i)), size: 1))
        }
        // A newer screenshot must not leak into the recordings list.
        items.append(DownloadItem(url: URL(fileURLWithPath: "/tmp/Screenshot newest.png"), name: "Screenshot newest.png",
                                  isImage: true, modifiedDate: base.addingTimeInterval(9999), size: 1))
        let latest = ScreenshotDetection.latestRecordings(from: items)
        XCTAssertEqual(latest.count, 2)
        XCTAssertEqual(latest.first?.name, "Screen Recording 7.mov")
        XCTAssertEqual(latest.last?.name, "Screen Recording 6.mov")
    }

    func testScreenshotFolderExpansion() {
        let desktop = URL(fileURLWithPath: "/Users/test/Desktop", isDirectory: true)
        XCTAssertEqual(ScreenshotDetection.expandedLocation(nil, desktopURL: desktop), desktop)
        XCTAssertEqual(ScreenshotDetection.expandedLocation("   ", desktopURL: desktop), desktop)
        XCTAssertEqual(ScreenshotDetection.expandedLocation("~/Capture", desktopURL: desktop).path, FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Capture").path)
    }

    func testShelfRecordCodableRoundTrip() throws {
        let record = ShelfRecord(lastKnownPath: "/tmp/file.txt", lastKnownName: "file.txt")
        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(ShelfRecord.self, from: data)
        XCTAssertEqual(decoded.id, record.id)
        XCTAssertEqual(decoded.lastKnownPath, record.lastKnownPath)
    }
}