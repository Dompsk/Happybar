import Foundation

public enum EdgeZone: String, Codable, Hashable, CaseIterable, Sendable {
    case left, right, top, bottom
}

public enum Corner: String, Codable, Hashable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum ActiveArea: String, Codable, CaseIterable, Sendable {
    case full, threeQuarter, half, quarter

    /// Fraction of the edge (measured from its start end) where a slide may begin.
    var fraction: Float {
        switch self {
        case .full: return 1.0
        case .threeQuarter: return 0.75
        case .half: return 0.5
        case .quarter: return 0.25
        }
    }
}

public struct ModifierState: Equatable, Sendable {
    public var fineControl: Bool
    public var requiredModifierHeld: Bool

    public init(fineControl: Bool, requiredModifierHeld: Bool) {
        self.fineControl = fineControl
        self.requiredModifierHeld = requiredModifierHeld
    }
}

public enum EngineIntent: Equatable, Sendable {
    case slideBegan(EdgeZone)
    /// Signed steps along the zone axis: left/right + = finger up, top/bottom + = finger right.
    case slideSteps(EdgeZone, Int)
    /// Signed direction: + = finger moved right, - = finger moved left.
    case swipe(EdgeZone, Int)
    case cornerDoubleTap(Corner)
    case bottomCentreDoubleTap
    case slideEnded(EdgeZone)
    /// A confirmed slide aborted without a clean lift; always unfreeze the pointer.
    case cancelled
}

public struct EngineConfig: Equatable, Sendable {
    public var edgeWidth: Float
    public var activeArea: ActiveArea
    public var slideStartDistance: Float
    public var swipeDistance: Float
    public var tapMaxDuration: Double
    public var tapMaxMove: Float
    public var doubleTapWindow: Double
    public var lostGrace: Double
    public var watchdogInterval: Double
    /// Contacts with major-axis length above this (mm) are treated as palms.
    /// Fingertips measured 7.7–9.5 mm in the Task 1 probe; tuned further in Task 7.
    public var palmSizeThreshold: Float
    public var sensitivity: Double
    public var requireModifier: Bool

    public init(
        edgeWidth: Float = 0.05,
        activeArea: ActiveArea = .full,
        slideStartDistance: Float = 0.03,
        swipeDistance: Float = 0.12,
        tapMaxDuration: Double = 0.25,
        tapMaxMove: Float = 0.02,
        doubleTapWindow: Double = 0.35,
        lostGrace: Double = 0.18,
        watchdogInterval: Double = 0.35,
        palmSizeThreshold: Float = 14.0,
        sensitivity: Double = 1.0,
        requireModifier: Bool = false
    ) {
        self.edgeWidth = edgeWidth
        self.activeArea = activeArea
        self.slideStartDistance = slideStartDistance
        self.swipeDistance = swipeDistance
        self.tapMaxDuration = tapMaxDuration
        self.tapMaxMove = tapMaxMove
        self.doubleTapWindow = doubleTapWindow
        self.lostGrace = lostGrace
        self.watchdogInterval = watchdogInterval
        self.palmSizeThreshold = palmSizeThreshold
        self.sensitivity = sensitivity
        self.requireModifier = requireModifier
    }

    var stepSize: Float {
        let safeSensitivity = Float(max(sensitivity, 0.01))
        return max(slideStartDistance / safeSensitivity, 0.0001)
    }
}

/// Pure state machine: normalized touch samples in, intents out. No hardware or
/// AppKit calls, so it is fully testable with synthetic frames.
///
/// `handle` receives the complete set of current contacts for one frame
/// (an empty array means every finger lifted).
public struct TrackpadEngine {
    private enum Target: Equatable {
        case edge(EdgeZone)
        case corner(Corner)
    }

    private enum PendingTap: Equatable {
        case corner(Corner, Double)
        case bottomCentre(Double)

        var time: Double {
            switch self {
            case .corner(_, let t), .bottomCentre(let t): return t
            }
        }
    }

    private enum State {
        case idle
        case candidate(target: Target, id: Int32, start: TouchSample, last: TouchSample, bottomCentreStart: Bool)
        case sliding(zone: EdgeZone, id: Int32, startAxis: Float, emittedSteps: Int, last: TouchSample)
        case lost(zone: EdgeZone, id: Int32, startAxis: Float, emittedSteps: Int, last: TouchSample)
        case spent(ids: Set<Int32>)
    }

    private var config: EngineConfig
    private var state: State = .idle
    private var pendingTap: PendingTap?

    public init(config: EngineConfig) {
        self.config = config
    }

    public mutating func setConfig(_ config: EngineConfig) {
        self.config = config
    }

    public var isSliding: Bool {
        switch state {
        case .sliding, .lost: return true
        case .idle, .candidate, .spent: return false
        }
    }

    public mutating func reset() {
        state = .idle
        pendingTap = nil
    }

    // MARK: - Frame entry point

    public mutating func handle(frames: [TouchSample], modifiers: ModifierState) -> [EngineIntent] {
        if frames.isEmpty {
            return handleAllLifted()
        }
        switch state {
        case .idle:
            return handleIdle(frames: frames)
        case .candidate(let target, let id, let start, let last, let bottomCentreStart):
            return handleCandidate(target: target, id: id, start: start, last: last, bottomCentreStart: bottomCentreStart, frames: frames, modifiers: modifiers)
        case .sliding(let zone, let id, let startAxis, let emittedSteps, let last):
            return handleSliding(zone: zone, id: id, startAxis: startAxis, emittedSteps: emittedSteps, last: last, frames: frames)
        case .lost(let zone, let id, let startAxis, let emittedSteps, let last):
            return handleLost(zone: zone, id: id, startAxis: startAxis, emittedSteps: emittedSteps, last: last, frames: frames)
        case .spent(let ids):
            state = .spent(ids: ids.union(frames.map(\.id)))
            return []
        }
    }

    public mutating func tick(now: Double) -> [EngineIntent] {
        if let pendingTap, now - pendingTap.time > config.doubleTapWindow {
            self.pendingTap = nil
        }
        switch state {
        case .sliding(let zone, _, _, _, let last):
            if now - last.timestamp > config.watchdogInterval {
                state = .idle
                return [.slideEnded(zone), .cancelled]
            }
        case .lost(let zone, _, _, _, let last):
            if now - last.timestamp > config.lostGrace {
                state = .idle
                return [.slideEnded(zone), .cancelled]
            }
        case .candidate(_, _, let start, _, _):
            if now - start.timestamp > config.watchdogInterval {
                state = .idle
            }
        case .idle, .spent:
            break
        }
        return []
    }

    // MARK: - States

    private mutating func handleIdle(frames: [TouchSample]) -> [EngineIntent] {
        let now = frames[0].timestamp
        if let pendingTap, now - pendingTap.time > config.doubleTapWindow {
            self.pendingTap = nil
        }
        guard frames.count == 1 else {
            state = .spent(ids: Set(frames.map(\.id)))
            return []
        }
        let sample = frames[0]
        guard sample.size <= config.palmSizeThreshold else {
            state = .spent(ids: [sample.id])
            return []
        }
        guard let classified = classify(sample) else {
            state = .spent(ids: [sample.id])
            return []
        }
        state = .candidate(target: classified.target, id: sample.id, start: sample, last: sample, bottomCentreStart: classified.bottomCentre)
        return []
    }

    private mutating func handleCandidate(target: Target, id: Int32, start: TouchSample, last: TouchSample, bottomCentreStart: Bool, frames: [TouchSample], modifiers: ModifierState) -> [EngineIntent] {
        guard let current = frames.first(where: { $0.id == id }) else {
            // Tracked finger gone but others present: gesture belongs to someone else.
            state = .spent(ids: Set(frames.map(\.id)))
            return []
        }
        if frames.count > 1 || current.size > config.palmSizeThreshold {
            state = .spent(ids: Set(frames.map(\.id)))
            return []
        }
        switch target {
        case .corner:
            let distance = hypot(current.x - start.x, current.y - start.y)
            if distance > config.tapMaxMove {
                state = .spent(ids: [id])
                return []
            }
            state = .candidate(target: target, id: id, start: start, last: current, bottomCentreStart: bottomCentreStart)
            return []
        case .edge(let zone):
            if zone == .bottom {
                let dx = current.x - start.x
                if abs(dx) >= config.swipeDistance {
                    state = .spent(ids: [id])
                    return [.swipe(.bottom, dx > 0 ? 1 : -1)]
                }
                state = .candidate(target: target, id: id, start: start, last: current, bottomCentreStart: bottomCentreStart)
                return []
            }
            let axisDistance = axisValue(zone: zone, sample: current) - axisValue(zone: zone, sample: start)
            if abs(axisDistance) >= config.slideStartDistance {
                if config.requireModifier && !modifiers.requiredModifierHeld {
                    state = .candidate(target: target, id: id, start: start, last: current, bottomCentreStart: bottomCentreStart)
                    return []
                }
                let total = signedSteps(forAxisDistance: axisDistance)
                state = .sliding(zone: zone, id: id, startAxis: axisValue(zone: zone, sample: start), emittedSteps: total, last: current)
                var intents: [EngineIntent] = [.slideBegan(zone)]
                if total != 0 {
                    intents.append(.slideSteps(zone, total))
                }
                return intents
            }
            state = .candidate(target: target, id: id, start: start, last: current, bottomCentreStart: bottomCentreStart)
            return []
        }
    }

    private mutating func handleSliding(zone: EdgeZone, id: Int32, startAxis: Float, emittedSteps: Int, last: TouchSample, frames: [TouchSample]) -> [EngineIntent] {
        guard let current = frames.first(where: { $0.id == id }) else {
            state = .spent(ids: Set(frames.map(\.id)))
            return [.slideEnded(zone), .cancelled]
        }
        if frames.count > 1 || current.size > config.palmSizeThreshold {
            state = .spent(ids: Set(frames.map(\.id)))
            return [.slideEnded(zone), .cancelled]
        }
        let total = signedSteps(forAxisDistance: axisValue(zone: zone, sample: current) - startAxis)
        let delta = total - emittedSteps
        state = .sliding(zone: zone, id: id, startAxis: startAxis, emittedSteps: total, last: current)
        return delta == 0 ? [] : [.slideSteps(zone, delta)]
    }

    private mutating func handleLost(zone: EdgeZone, id: Int32, startAxis: Float, emittedSteps: Int, last: TouchSample, frames: [TouchSample]) -> [EngineIntent] {
        guard let current = frames.first(where: { $0.id == id }) else {
            state = .spent(ids: Set(frames.map(\.id)))
            return [.slideEnded(zone), .cancelled]
        }
        if frames.count > 1 || current.size > config.palmSizeThreshold || current.timestamp - last.timestamp > config.lostGrace {
            state = .spent(ids: Set(frames.map(\.id)))
            return [.slideEnded(zone), .cancelled]
        }
        let total = signedSteps(forAxisDistance: axisValue(zone: zone, sample: current) - startAxis)
        let delta = total - emittedSteps
        state = .sliding(zone: zone, id: id, startAxis: startAxis, emittedSteps: total, last: current)
        return delta == 0 ? [] : [.slideSteps(zone, delta)]
    }

    private mutating func handleAllLifted() -> [EngineIntent] {
        switch state {
        case .idle:
            return []
        case .candidate(let target, _, let start, let last, let bottomCentreStart):
            state = .idle
            return resolveTap(target: target, start: start, last: last, bottomCentreStart: bottomCentreStart)
        case .sliding(let zone, let id, let startAxis, let emittedSteps, let last):
            // A missing finger may be a dropped frame or a real lift; hold the
            // slide in `lost` until the finger returns (within grace) or tick()
            // expires it. Pointer freeze stays on meanwhile.
            state = .lost(zone: zone, id: id, startAxis: startAxis, emittedSteps: emittedSteps, last: last)
            return []
        case .lost:
            // Still inside the grace window (or awaiting tick expiry): stay lost.
            return []
        case .spent:
            state = .idle
            return []
        }
    }

    // MARK: - Tap resolution

    private mutating func resolveTap(target: Target, start: TouchSample, last: TouchSample, bottomCentreStart: Bool) -> [EngineIntent] {
        let duration = last.timestamp - start.timestamp
        let distance = hypot(last.x - start.x, last.y - start.y)
        guard duration <= config.tapMaxDuration, distance <= config.tapMaxMove else {
            return []
        }
        let liftTime = last.timestamp
        switch target {
        case .corner(let corner):
            if case .corner(let pendingCorner, let pendingTime) = pendingTap,
               pendingCorner == corner,
               liftTime - pendingTime <= config.doubleTapWindow {
                pendingTap = nil
                return [.cornerDoubleTap(corner)]
            }
            pendingTap = .corner(corner, liftTime)
            return []
        case .edge(.bottom) where bottomCentreStart:
            if case .bottomCentre(let pendingTime) = pendingTap,
               liftTime - pendingTime <= config.doubleTapWindow {
                pendingTap = nil
                return [.bottomCentreDoubleTap]
            }
            pendingTap = .bottomCentre(liftTime)
            return []
        case .edge:
            return []
        }
    }

    // MARK: - Classification helpers

    private struct Classification {
        var target: Target
        var bottomCentre: Bool
    }

    /// Returns nil when the contact is in no zone, or outside the active area for slides.
    private func classify(_ sample: TouchSample) -> Classification? {
        let cornerSide = config.edgeWidth * 1.5
        let x = sample.x
        let y = sample.y
        if x < cornerSide && y < cornerSide {
            return Classification(target: .corner(.bottomLeft), bottomCentre: false)
        }
        if x > 1 - cornerSide && y < cornerSide {
            return Classification(target: .corner(.bottomRight), bottomCentre: false)
        }
        if x < cornerSide && y > 1 - cornerSide {
            return Classification(target: .corner(.topLeft), bottomCentre: false)
        }
        if x > 1 - cornerSide && y > 1 - cornerSide {
            return Classification(target: .corner(.topRight), bottomCentre: false)
        }
        let fraction = config.activeArea.fraction
        // Trackpad height is physically much smaller than its width, so the
        // same normalized fraction makes a far thinner strip on top/bottom
        // (~4 mm) than on the sides (~6 mm) and fingertip centroids usually
        // land just outside it. Scale horizontal strips up (1.7x, capped) so
        // all four edges are a similar physical width.
        let horizontalEdgeWidth = min(config.edgeWidth * 1.7, 0.12)
        if x < config.edgeWidth {
            guard y <= fraction else { return nil }
            return Classification(target: .edge(.left), bottomCentre: false)
        }
        if x > 1 - config.edgeWidth {
            guard y <= fraction else { return nil }
            return Classification(target: .edge(.right), bottomCentre: false)
        }
        if y > 1 - horizontalEdgeWidth {
            guard x <= fraction else { return nil }
            return Classification(target: .edge(.top), bottomCentre: false)
        }
        if y < horizontalEdgeWidth {
            guard x <= fraction else { return nil }
            let centre = x >= cornerSide && x <= 1 - cornerSide
            return Classification(target: .edge(.bottom), bottomCentre: centre)
        }
        return nil
    }

    private func axisValue(zone: EdgeZone, sample: TouchSample) -> Float {
        switch zone {
        case .left, .right: return sample.y
        case .top, .bottom: return sample.x
        }
    }

    private func signedSteps(forAxisDistance distance: Float) -> Int {
        let magnitude = Int(abs(distance) / config.stepSize)
        return distance < 0 ? -magnitude : magnitude
    }
}
