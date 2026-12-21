import Foundation
import Testing
@testable import Happybar

@Test @MainActor
func playbackUsesAnchorAndClampsToDuration() {
    let controller = NowPlayingController(connectToSystem: false)
    defer { controller.shutdown() }
    let start = Date(timeIntervalSince1970: 100)

    controller.updatePlayback(playing: true, duration: 30, elapsed: 12, at: start)
    #expect(controller.currentElapsedTime(at: start.addingTimeInterval(4.5)) == 16.5)
    #expect(controller.currentElapsedTime(at: start.addingTimeInterval(100)) == 30)
    #expect(controller.currentElapsedTime(at: start.addingTimeInterval(-1)) == 12)

    let deliveryDate = start.addingTimeInterval(2)
    controller.updatePlayback(playing: true, duration: 30, elapsed: 12,
                              at: deliveryDate, sampledAt: start, rate: 1.5)
    #expect(controller.elapsedTime == 15)
    #expect(controller.currentElapsedTime(at: start.addingTimeInterval(4)) == 18)

    controller.updatePlayback(playing: false, duration: 30, elapsed: 16.5, at: start)
    #expect(controller.currentElapsedTime(at: start.addingTimeInterval(50)) == 16.5)
    controller.updatePlayback(playing: false, duration: 0, elapsed: 16.5, at: start)
    #expect(controller.currentElapsedTime(at: start) == 0)
}

@Test @MainActor
func progressTimerRunsOnlyWhilePlayingAndVisible() async throws {
    let controller = NowPlayingController(connectToSystem: false)
    defer { controller.shutdown() }

    controller.updatePlayback(playing: true, duration: 600, elapsed: 20)
    #expect(!controller.isProgressTimerRunning)
    try await Task.sleep(for: .milliseconds(1200))
    #expect(controller.elapsedTime == 20)
    #expect(controller.currentElapsedTime() > 21)

    controller.setProgressVisible(true)
    #expect(controller.isProgressTimerRunning)
    let initialVisibleElapsed = controller.elapsedTime
    #expect(initialVisibleElapsed > 21)
    try await Task.sleep(for: .milliseconds(1500))
    let visibleElapsed = controller.elapsedTime
    #expect(visibleElapsed > initialVisibleElapsed)

    controller.setProgressVisible(false)
    #expect(!controller.isProgressTimerRunning)
    try await Task.sleep(for: .milliseconds(1200))
    #expect(controller.elapsedTime == visibleElapsed)

    controller.setProgressVisible(true)
    #expect(controller.elapsedTime > visibleElapsed)
    controller.updatePlayback(playing: false, duration: 600, elapsed: controller.currentElapsedTime())
    #expect(!controller.isProgressTimerRunning)
    controller.updatePlayback(playing: true, duration: 0, elapsed: 0)
    #expect(!controller.isProgressTimerRunning)
    controller.updatePlayback(playing: true, duration: 600, elapsed: 30)
    #expect(controller.isProgressTimerRunning)
    controller.shutdown()
    #expect(!controller.isProgressTimerRunning)
}
