import Combine
import CoreAudio
import CoreGraphics
import Foundation

public enum LevelControl: CaseIterable, Equatable, Hashable, Sendable {
    case volume, brightness, keyboardLight
}

public enum LevelState: Equatable, Sendable {
    case known(Double)
    case unknown
}

/// Tracks current levels as `known` (read or estimated from our own steps this
/// session) or `unknown`. Session-only by design: nothing is persisted, so a
/// stale value from before relaunch can never be shown. Unknown sliders are
/// driven relatively and never fabricate a percentage.
public final class LevelStore: ObservableObject {
    @Published public private(set) var states: [LevelControl: LevelState]

    private let system: SystemControlling

    public init(system: SystemControlling, initialStates: [LevelControl: LevelState] = [:]) {
        self.system = system
        var merged: [LevelControl: LevelState] = [.volume: .unknown, .brightness: .unknown, .keyboardLight: .unknown]
        for (control, state) in initialStates {
            merged[control] = state
        }
        states = merged
    }

    public func state(for control: LevelControl) -> LevelState {
        states[control] ?? .unknown
    }

    public func refresh() {
        states[.volume] = Self.readVolume()
        if let brightness = Self.readBrightness() {
            states[.brightness] = .known(brightness)
        }
        if let keyboard = KeyboardBrightnessReader.read() {
            states[.keyboardLight] = .known(keyboard)
        }
        // If CoreBrightness is unavailable, keep the current estimate
        // (known from our own steps this session, or unknown).
    }

    /// Re-reads a single control from the system (used when a slide starts
    /// from `.unknown` so the notch pill can show a real percentage).
    public func refresh(_ control: LevelControl) {
        switch control {
        case .volume:
            states[.volume] = Self.readVolume()
        case .brightness:
            if let brightness = Self.readBrightness() {
                states[.brightness] = .known(brightness)
            }
        case .keyboardLight:
            if let keyboard = KeyboardBrightnessReader.read() {
                states[.keyboardLight] = .known(keyboard)
            }
        }
    }

    public func sendSteps(control: LevelControl, signedSteps: Int, fine: Bool) {
        guard signedSteps != 0 else { return }
        let key = SystemControls.key(for: control, direction: signedSteps > 0 ? 1 : -1)
        for _ in 0..<abs(signedSteps) {
            system.postMediaKey(key, fine: fine)
        }
        if case .known(let current) = state(for: control) {
            let stepValue = fine ? 1.0 / 64.0 : 1.0 / 16.0
            let updated = min(1.0, max(0.0, current + Double(signedSteps) * stepValue))
            states[control] = .known(updated)
        }
    }

    @discardableResult
    public func seek(control: LevelControl, target: Double) -> Bool {
        guard case .known(let current) = state(for: control) else { return false }
        let clampedTarget = min(1.0, max(0.0, target))
        let steps = Int(((clampedTarget - current) * 16.0).rounded())
        let clampedSteps = max(-16, min(16, steps))
        if clampedSteps != 0 {
            sendSteps(control: control, signedSteps: clampedSteps, fine: false)
        }
        return true
    }

    public func sendRelative(control: LevelControl, translationFraction: Double) {
        let steps = Int((translationFraction * 16.0).rounded())
        let clampedSteps = max(-16, min(16, steps))
        guard clampedSteps != 0 else { return }
        sendSteps(control: control, signedSteps: clampedSteps, fine: false)
    }

    // MARK: - Readers (best-effort)

    private static func readVolume() -> LevelState {
        var deviceID = AudioDeviceID(0)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else {
            return .unknown
        }
        var volume = Float32(0)
        address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr else {
            return .unknown
        }
        return .known(Double(min(1.0, max(0.0, volume))))
    }

    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private static let getBrightnessFn: GetBrightnessFn? = {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_NOW),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness") else {
            return nil
        }
        return unsafeBitCast(symbol, to: GetBrightnessFn.self)
    }()

    private static func readBrightness() -> Double? {
        guard let getBrightnessFn else { return nil }
        var level: Float = 0
        guard getBrightnessFn(CGMainDisplayID(), &level) == 0 else { return nil }
        return Double(min(1.0, max(0.0, level)))
    }
}

/// Reads the real keyboard-backlight level through the private
/// CoreBrightness `KeyboardBrightnessClient` (dlopen + objc_msgSend with
/// per-signature prototypes, as validated by the Task 6 probe on this
/// machine: 1 keyboard, brightness 0.001 in a lit room). Best-effort:
/// any missing piece returns nil and the store keeps its estimate.
private enum KeyboardBrightnessReader {
    private typealias MsgIdId = @convention(c) (AnyObject, Selector) -> AnyObject?
    private typealias MsgUIntId = @convention(c) (AnyObject, Selector) -> UInt
    private typealias MsgIdUInt = @convention(c) (AnyObject, Selector, UInt) -> AnyObject?
    private typealias MsgUInt64Id = @convention(c) (AnyObject, Selector) -> UInt64
    private typealias MsgFloatUInt64 = @convention(c) (AnyObject, Selector, UInt64) -> Float

    nonisolated(unsafe) private static let resolved: (client: AnyObject, keyboardID: UInt64, brightnessFn: MsgFloatUInt64)? = resolve()

    private static func resolve() -> (client: AnyObject, keyboardID: UInt64, brightnessFn: MsgFloatUInt64)? {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient"),
              let objcHandle = dlopen("/usr/lib/libobjc.A.dylib", RTLD_NOW),
              let msgSendPtr = dlsym(objcHandle, "objc_msgSend") else {
            return nil
        }
        let msgIdId = unsafeBitCast(msgSendPtr, to: MsgIdId.self)
        let msgUIntId = unsafeBitCast(msgSendPtr, to: MsgUIntId.self)
        let msgIdUInt = unsafeBitCast(msgSendPtr, to: MsgIdUInt.self)
        let msgUInt64Id = unsafeBitCast(msgSendPtr, to: MsgUInt64Id.self)
        let msgFloatUInt64 = unsafeBitCast(msgSendPtr, to: MsgFloatUInt64.self)

        guard let alloc = msgIdId(cls, Selector("alloc")),
              let client = msgIdId(alloc, Selector("init")),
              let ids = msgIdId(client, Selector("copyKeyboardBacklightIDs")) as? NSArray,
              msgUIntId(ids, Selector("count")) > 0,
              let first = msgIdUInt(ids, Selector("objectAtIndex:"), 0) else {
            return nil
        }
        let keyboardID = msgUInt64Id(first, Selector("unsignedLongLongValue"))
        return (client, keyboardID, msgFloatUInt64)
    }

    static func read() -> Double? {
        guard let resolved else { return nil }
        let level = resolved.brightnessFn(resolved.client, Selector("brightnessForKeyboard:"), resolved.keyboardID)
        guard level.isFinite else { return nil }
        return Double(min(1.0, max(0.0, level)))
    }
}
