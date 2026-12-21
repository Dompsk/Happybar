import AppKit
import Combine
import Foundation
import SwiftUI

public enum CornerAction: String, Codable, CaseIterable, Equatable, Identifiable, Sendable {
    case none
    case togglePanel
    case missionControl
    case mute
    case playPause
    case nextTrack
    case previousTrack
    case lockScreen
    case showDesktop
    case spotlight
    case snapLeft
    case snapRight
    case snapTop
    case snapBottom
    case snapMaximize
    case snapCenter

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .none: return "None"
        case .togglePanel: return "Toggle Happybar Notch"
        case .missionControl: return "Mission Control"
        case .mute: return "Mute Audio"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .lockScreen: return "Lock Screen"
        case .showDesktop: return "Show Desktop"
        case .spotlight: return "Spotlight"
        case .snapLeft: return "Snap Window Left"
        case .snapRight: return "Snap Window Right"
        case .snapTop: return "Snap Window Top"
        case .snapBottom: return "Snap Window Bottom"
        case .snapMaximize: return "Maximize Window"
        case .snapCenter: return "Center Window"
        }
    }
}

public enum HapticStrength: String, Codable, CaseIterable, Equatable, Identifiable, Sendable {
    case off, light, medium, strong

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: return "Off"
        case .light: return "Light"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }
}

@MainActor
final class TrackpadController: ObservableObject {
    static let shared = TrackpadController()

    // Master toggle
    @AppStorage("mbh.enabled") var isEnabled: Bool = true {
        didSet { syncRunningState() }
    }

    // Edge toggles
    @AppStorage("mbh.edgeLeft") var leftEdgeEnabled: Bool = true
    @AppStorage("mbh.edgeRight") var rightEdgeEnabled: Bool = true
    @AppStorage("mbh.edgeTop") var topEdgeEnabled: Bool = true
    @AppStorage("mbh.edgeBottom") var bottomEdgeEnabled: Bool = true
    @AppStorage("mbh.swapSides") var swapSides: Bool = false

    // Feel & Precision
    @AppStorage("mbh.edgeWidth") var edgeWidth: Double = 0.05 {
        didSet { updateEngineConfig() }
    }
    @AppStorage("mbh.sensitivity") var sensitivity: Double = 1.0 {
        didSet { updateEngineConfig() }
    }
    @AppStorage("mbh.haptics") var hapticsRaw: String = HapticStrength.medium.rawValue
    @AppStorage("mbh.preciseSliding") var preciseSliding: Bool = false
    @AppStorage("mbh.pointerHold") var pointerHold: Bool = true {
        didSet {
            if !pointerHold {
                unfreezePointer()
            }
        }
    }
    @AppStorage("mbh.requireModifier") var requireModifier: Bool = false {
        didSet { updateEngineConfig() }
    }
    @AppStorage("mbh.bottomCentrePlayPause") var bottomCentrePlayPause: Bool = true

    // Corner double-tap actions
    @AppStorage("mbh.cornerTopLeft") var topLeftRaw: String = CornerAction.missionControl.rawValue
    @AppStorage("mbh.cornerTopRight") var topRightRaw: String = CornerAction.mute.rawValue
    @AppStorage("mbh.cornerBottomLeft") var bottomLeftRaw: String = CornerAction.togglePanel.rawValue
    @AppStorage("mbh.cornerBottomRight") var bottomRightRaw: String = CornerAction.none.rawValue

    @Published private(set) var isRunning: Bool = false

    var haptics: HapticStrength {
        get { HapticStrength(rawValue: hapticsRaw) ?? .medium }
        set { hapticsRaw = newValue.rawValue; objectWillChange.send() }
    }

    func cornerAction(for corner: Corner) -> CornerAction {
        switch corner {
        case .topLeft: return CornerAction(rawValue: topLeftRaw) ?? .none
        case .topRight: return CornerAction(rawValue: topRightRaw) ?? .none
        case .bottomLeft: return CornerAction(rawValue: bottomLeftRaw) ?? .none
        case .bottomRight: return CornerAction(rawValue: bottomRightRaw) ?? .none
        }
    }

    func setCornerAction(_ action: CornerAction, for corner: Corner) {
        switch corner {
        case .topLeft: topLeftRaw = action.rawValue
        case .topRight: topRightRaw = action.rawValue
        case .bottomLeft: bottomLeftRaw = action.rawValue
        case .bottomRight: bottomRightRaw = action.rawValue
        }
        objectWillChange.send()
    }

    private var engine: TrackpadEngine
    private var bridge: MultitouchBridge?
    private let system: SystemControls
    let levelStore: LevelStore
    private let hapticsBridge = HapticsBridge()
    private var watchdogTimer: Timer?
    private var pointerFrozen = false
    private var cancellables = Set<AnyCancellable>()

    private init() {
        let sys = SystemControls()
        let hb = self.hapticsBridge
        sys.hapticTicker = { strength, deviceID in
            hb.tick(strength: strength, deviceID: deviceID)
        }
        self.system = sys
        self.levelStore = LevelStore(system: sys)
        self.engine = TrackpadEngine(config: EngineConfig())
        updateEngineConfig()
        self.levelStore.refresh()
        observeSystemLifecycle()
    }

    private func observeSystemLifecycle() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ] {
            wsCenter.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    self.unfreezePointer()
                    self.engine.reset()
                }
                .store(in: &cancellables)
        }
    }

    func startIfEnabled() {
        syncRunningState()
    }

    func stop() {
        watchdogTimer?.invalidate()
        watchdogTimer = nil
        bridge?.stop()
        bridge = nil
        system.setPointerFrozen(false)
        pointerFrozen = false
        engine.reset()
        isRunning = false
    }

    func postManualKey(_ key: MediaKey, fine: Bool = false) {
        system.postMediaKey(key, fine: fine)
        SettingsManager.shared.performHaptic(.alignment)
    }

    func resetDefaults() {
        isEnabled = true
        leftEdgeEnabled = true
        rightEdgeEnabled = true
        topEdgeEnabled = true
        bottomEdgeEnabled = true
        swapSides = false
        edgeWidth = 0.05
        sensitivity = 1.0
        haptics = .medium
        preciseSliding = false
        pointerHold = true
        requireModifier = false
        bottomCentrePlayPause = true
        setCornerAction(.missionControl, for: .topLeft)
        setCornerAction(.mute, for: .topRight)
        setCornerAction(.togglePanel, for: .bottomLeft)
        setCornerAction(.none, for: .bottomRight)
        updateEngineConfig()
    }

    private func syncRunningState() {
        if isEnabled {
            startBridge()
        } else {
            stop()
        }
    }

    private func startBridge() {
        guard bridge == nil else { return }
        let newBridge = MultitouchBridge { [weak self] samples, modifiers, deviceID in
            MainActor.assumeIsolated {
                self?.process(samples: samples, modifiers: modifiers, deviceID: deviceID)
            }
        }
        let started = newBridge.start()
        if started {
            self.bridge = newBridge
            self.isRunning = true
            self.armWatchdog()
        } else {
            self.isRunning = false
        }
    }

    private func updateEngineConfig() {
        engine.setConfig(EngineConfig(
            edgeWidth: Float(edgeWidth),
            activeArea: .full,
            sensitivity: sensitivity,
            requireModifier: requireModifier
        ))
    }

    private func armWatchdog() {
        guard watchdogTimer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickWatchdog()
            }
        }
        timer.tolerance = 0.15
        self.watchdogTimer = timer
    }

    private func tickWatchdog() {
        guard isRunning else { return }
        let intents = engine.tick(now: CFAbsoluteTimeGetCurrent())
        if !intents.isEmpty {
            handle(intents: intents, modifiers: ModifierState(fineControl: false, requiredModifierHeld: false), deviceID: 0)
        }
        if pointerFrozen && !engine.isSliding {
            unfreezePointer()
        }
        if !engine.isSliding {
            watchdogTimer?.invalidate()
            watchdogTimer = nil
        }
    }

    private func process(samples: [TouchSample], modifiers: ModifierState, deviceID: UInt64) {
        guard isRunning else { return }
        let intents = engine.handle(frames: samples, modifiers: modifiers)
        if !intents.isEmpty {
            handle(intents: intents, modifiers: modifiers, deviceID: deviceID)
        }
        if pointerFrozen && !engine.isSliding {
            unfreezePointer()
        }
        if engine.isSliding && watchdogTimer == nil {
            armWatchdog()
        }
    }

    private func isEdgeEnabled(_ zone: EdgeZone) -> Bool {
        switch zone {
        case .left: return leftEdgeEnabled
        case .right: return rightEdgeEnabled
        case .top: return topEdgeEnabled
        case .bottom: return bottomEdgeEnabled
        }
    }

    private func handle(intents: [EngineIntent], modifiers: ModifierState, deviceID: UInt64) {
        for intent in intents {
            switch intent {
            case .slideBegan(let zone):
                guard isEdgeEnabled(zone) else { continue }
                if pointerHold && !pointerFrozen {
                    system.setPointerFrozen(true)
                    pointerFrozen = true
                }
            case .slideSteps(let zone, let steps):
                guard steps != 0, isEdgeEnabled(zone) else { continue }
                let resolvedZone: EdgeZone = {
                    guard swapSides else { return zone }
                    switch zone {
                    case .left: return .right
                    case .right: return .left
                    case .top, .bottom: return zone
                    }
                }()
                let control: LevelControl? = {
                    switch resolvedZone {
                    case .left: return .brightness
                    case .right: return .volume
                    case .top: return .keyboardLight
                    case .bottom: return nil
                    }
                }()
                guard let control else { continue }
                let fine = modifiers.fineControl || preciseSliding
                let clampedSteps = max(-8, min(8, steps))
                levelStore.sendSteps(control: control, signedSteps: clampedSteps, fine: fine)
                if case .known(let level) = levelStore.state(for: control) {
                    switch control {
                    case .volume: OSDManager.shared.show(.volume(level: level, isMuted: false))
                    case .brightness: OSDManager.shared.show(.brightness(level: level))
                    case .keyboardLight: break
                    }
                }
                if haptics != .off && deviceID != 0 {
                    system.tickHaptic(strength: haptics, deviceID: deviceID)
                }
            case .swipe(let zone, let direction):
                guard zone == .bottom, isEdgeEnabled(.bottom) else { continue }
                system.postMediaKey(direction > 0 ? .nextTrack : .previousTrack, fine: false)
                if haptics != .off && deviceID != 0 {
                    system.tickHaptic(strength: haptics, deviceID: deviceID)
                }
            case .cornerDoubleTap(let corner):
                let action = cornerAction(for: corner)
                switch action {
                case .none:
                    break
                case .togglePanel:
                    AppState.shared.toggle()
                default:
                    system.perform(action)
                }
            case .bottomCentreDoubleTap:
                if bottomCentrePlayPause {
                    system.perform(.playPause)
                }
            case .slideEnded, .cancelled:
                unfreezePointer()
                levelStore.refresh()
            }
        }
    }

    private func unfreezePointer() {
        guard pointerFrozen else { return }
        system.setPointerFrozen(false)
        pointerFrozen = false
    }
}
