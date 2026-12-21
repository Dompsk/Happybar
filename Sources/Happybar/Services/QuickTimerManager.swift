import Combine
import Foundation
import HappybarCore

@MainActor
final class QuickTimerManager: ObservableObject {
    static let shared = QuickTimerManager()

    @Published private(set) var state = QuickTimerState()
    @Published private(set) var remainingSeconds = 0
    private var timer: Timer?

    var isActive: Bool { state.isRunning || state.isPaused }

    func start(minutes: Int) {
        guard (1...999).contains(minutes) else { return }
        let label = minutes == 25 ? "Focus" : minutes == 5 ? "Break" : "Timer"
        state.start(duration: TimeInterval(minutes * 60), label: label)
        synchronizeTimer()
    }

    func pause() {
        let now = Date()
        tick(at: now)
        state.pause(now: now)
        synchronizeTimer()
    }

    func resume() {
        state.resume()
        synchronizeTimer()
    }

    func reset() {
        state.reset()
        synchronizeTimer()
    }

    private func synchronizeTimer() {
        timer?.invalidate()
        timer = nil
        tick()
        guard state.isRunning else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick(at now: Date = Date()) {
        let remaining = Int(state.remaining(at: now).rounded(.up))
        if remainingSeconds != remaining { remainingSeconds = remaining }
        var snapshot = state
        guard snapshot.finishIfDue(at: now) else { return }
        state = snapshot
        timer?.invalidate()
        timer = nil
        SettingsManager.shared.performHaptic(.levelChange)
        OSDManager.shared.show(.timerFinished(label: state.label))
    }
}
