import Foundation
import Testing
@testable import HappybarCore

struct HappybarCoreTests {
    @Test
    func testDownloadFiltering() {
        let items = [
            DownloadItem(url: URL(fileURLWithPath: "/tmp/a.png"), name: "a.png", isImage: true, modifiedDate: Date(), size: 1),
            DownloadItem(url: URL(fileURLWithPath: "/tmp/b.txt"), name: "b.txt", isImage: false, modifiedDate: Date(), size: 2)
        ]
        let images = DownloadFiltering.filteredImages(items, filter: .images, searchText: "")
        #expect(images.count == 1)
        let files = DownloadFiltering.filteredFiles(items, filter: .files, searchText: "b")
        #expect(files.count == 1)
        let none = DownloadFiltering.filteredImages(items, filter: .files, searchText: "")
        #expect(none.isEmpty)
    }

    @Test
    func testClipboardHistoryDedupAndCap() {
        var history = ClipboardHistory(maxEntries: 2)
        let addedHello = history.add("hello")
        let addedWorld = history.add("world")
        let recopiedHello = history.add("hello")
        #expect(addedHello)
        #expect(addedWorld)
        #expect(recopiedHello)
        #expect(history.entries.count == 2)
        #expect(history.entries.first?.text == "hello")
        history.remove(text: "world")
        #expect(history.entries.count == 1)
        history.clear()
        #expect(history.entries.isEmpty)
    }

    @Test
    func testClipboardHistoryIgnoresEmpty() {
        var history = ClipboardHistory()
        let addedWhitespace = history.add("   ")
        #expect(!addedWhitespace)
        #expect(history.entries.isEmpty)
    }

    @Test
    func testScreenshotDetection() {
        #expect(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screenshot 2026-12-11 at 10.00.00.png")))
        #expect(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screen Shot 2026-12-11 at 10.00.00.png")))
        #expect(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/ภาพถ่ายหน้าจอ 2569-12-11 เวลา 00.23.51.png")))
        #expect(!(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/photo.png"))))
        #expect(!(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/Screenshot notes.txt"))))
    }

    @Test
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
        #expect(latest.count == 15)
        #expect(latest.first?.name == "Screenshot 19.png")
        #expect(latest.last?.name == "Screenshot 5.png")
    }

    @Test
    func testScreenRecordingDetection() {
        #expect(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/Screen Recording 2026-12-11 at 11.10.31.mov")))
        #expect(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/การบันทึกหน้าจอ 2569-12-11 เวลา 11.10.31.mov")))
        #expect(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/Screen Recording 2026-12-11 at 11.10.31.mp4")))
        #expect(!(ScreenshotDetection.isScreenRecording(URL(fileURLWithPath: "/tmp/ภาพถ่ายหน้าจอ 2569-12-11.png"))))
        #expect(!(ScreenshotDetection.isScreenshot(URL(fileURLWithPath: "/tmp/การบันทึกหน้าจอ 2569-12-11.mov"))))
    }

    @Test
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
        #expect(latest.count == 2)
        #expect(latest.first?.name == "Screen Recording 7.mov")
        #expect(latest.last?.name == "Screen Recording 6.mov")
    }

    @Test
    func testScreenshotFolderExpansion() {
        let desktop = URL(fileURLWithPath: "/Users/test/Desktop", isDirectory: true)
        #expect(ScreenshotDetection.expandedLocation(nil, desktopURL: desktop) == desktop)
        #expect(ScreenshotDetection.expandedLocation("   ", desktopURL: desktop) == desktop)
        #expect(ScreenshotDetection.expandedLocation("~/Capture", desktopURL: desktop).path == FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Capture").path)
    }

    @Test
    func testShelfRecordCodableRoundTrip() throws {
        let record = ShelfRecord(lastKnownPath: "/tmp/file.txt", lastKnownName: "file.txt")
        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(ShelfRecord.self, from: data)
        #expect(decoded.id == record.id)
        #expect(decoded.lastKnownPath == record.lastKnownPath)
    }
}
