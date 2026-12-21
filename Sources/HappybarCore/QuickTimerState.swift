import Foundation

public struct QuickTimerState {
    public private(set) var durationSeconds: TimeInterval = 0
    public private(set) var label = ""
    public private(set) var endDate: Date?
    private var pausedRemaining: TimeInterval?

    public var isRunning: Bool { endDate != nil }
    public var isPaused: Bool { pausedRemaining != nil }

    public init() {}

    public mutating func start(duration: TimeInterval, label: String, now: Date = Date()) {
        guard duration.isFinite, duration > 0 else { return }
        durationSeconds = duration
        self.label = label
        endDate = now.addingTimeInterval(duration)
        pausedRemaining = nil
    }

    public func remaining(at now: Date = Date()) -> TimeInterval {
        if let endDate { return max(0, min(durationSeconds, endDate.timeIntervalSince(now))) }
        return pausedRemaining ?? 0
    }

    @discardableResult
    public mutating func finishIfDue(at now: Date = Date()) -> Bool {
        guard isRunning, remaining(at: now) == 0 else { return false }
        endDate = nil
        return true
    }

    public mutating func pause(now: Date = Date()) {
        guard isRunning, !finishIfDue(at: now) else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
    }

    public mutating func resume(now: Date = Date()) {
        guard let pausedRemaining else { return }
        endDate = now.addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
    }

    public mutating func reset() { self = Self() }
}
