import Foundation
import HappybarCore
import Testing

@Test
func quickTimerUsesDeadlineAndPreservesPauseTime() {
    let start = Date(timeIntervalSince1970: 100)
    var timer = QuickTimerState()
    timer.start(duration: 60, label: "Break", now: start)
    #expect(timer.isRunning)
    #expect(timer.label == "Break")
    #expect(timer.remaining(at: start.addingTimeInterval(12.5)) == 47.5)

    timer.pause(now: start.addingTimeInterval(12.5))
    #expect(timer.isPaused)
    #expect(!timer.isRunning)
    let resume = start.addingTimeInterval(500)
    #expect(timer.remaining(at: resume) == 47.5)
    timer.resume(now: resume)
    #expect(timer.isRunning)
    #expect(!timer.isPaused)
    let earlyFinish = timer.finishIfDue(at: resume.addingTimeInterval(47))
    #expect(!earlyFinish)
    let finished = timer.finishIfDue(at: resume.addingTimeInterval(60))
    #expect(finished)
    let repeatedFinish = timer.finishIfDue(at: resume.addingTimeInterval(61))
    #expect(!repeatedFinish)
    #expect(!timer.isRunning)
    #expect(timer.remaining(at: resume) == 0)

    timer.reset()
    timer.start(duration: .infinity, label: "Invalid", now: start)
    #expect(timer.durationSeconds == 0)
    #expect(timer.label.isEmpty)
    #expect(!timer.isRunning)
}

@Test
func clipboardSearchMatchesTokensAndFiltersImagesAndPins() {
    struct Item: Equatable {
        let text: String?
        var pinned = false
        var image = false
    }
    let first = Item(text: "สวัสดี Bangkok HELLO", pinned: true)
    let second = Item(text: "Bangkok Goodbye")
    let image = Item(text: nil, pinned: true, image: true)
    let items = [first, second, image]

    func search(_ filter: ClipboardFilter, _ query: String) -> [Item] {
        filter.search(items, query: query, text: \.text, isPinned: \.pinned, isImage: \.image)
    }

    #expect(search(.all, "") == items)
    #expect(search(.all, " \t\n") == items)
    #expect(search(.all, "hello สวัสดี") == [first])
    #expect(search(.all, "bAnG") == [first, second])
    #expect(search(.pinned, "bangkok") == [first])
    #expect(search(.pinned, "goodbye").isEmpty)
    #expect(search(.images, "photo screenshot") == [image])
    #expect(search(.images, "รูปภาพ") == [image])
    #expect(search(.images, "hello").isEmpty)
}

@Test
func aiHistoryWrapsFiltersAndSkipsDuplicateOrPreviewEvents() {
    var history = AIActivityHistory(maxEntries: 3)
    func record(_ provider: String, _ session: String, _ phase: String, _ tool: String = "") -> AIActivityRecord {
        AIActivityRecord(provider: provider, session: session, phase: phase, tool: tool, summary: phase)
    }
    let started = history.append(record("codex", "one", "start"))
    #expect(started)
    let otherStarted = history.append(record("claude", "two", "start"))
    #expect(otherStarted)
    let duplicate = history.append(record("codex", "one", "start"))
    #expect(!duplicate)
    let preview = history.append(record("claude", "preview", "start"))
    #expect(!preview)
    let read = history.append(record("codex", "one", "tool", "read"))
    #expect(read)
    let edit = history.append(record("codex", "one", "tool", "edit"))
    #expect(edit)
    #expect(history.records().map(\.phase) == ["tool", "tool", "start"])
    #expect(history.records(provider: "codex", phase: "tool").map(\.tool) == ["edit", "read"])
    #expect(history.records(provider: "codex", phase: "start").isEmpty)
    history.clear()
    #expect(history.records().isEmpty)
}
