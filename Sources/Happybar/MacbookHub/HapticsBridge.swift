import Foundation

/// Trackpad haptic ticks via the private MTActuator API (dlopen'd, best-effort).
/// Actuation pattern IDs 4/5/6 are the light/medium/strong tap patterns;
/// failures at any step silently disable haptics for that device.
public final class HapticsBridge: @unchecked Sendable {
    private typealias CreateFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias OpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias ActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, Int32, Float, Float) -> Int32

    private let lock = NSLock()
    private var actuators: [UInt64: UnsafeMutableRawPointer] = [:]
    private var failedDevices: Set<UInt64> = []

    private let createFn: CreateFn?
    private let openFn: OpenFn?
    private let actuateFn: ActuateFn?

    public init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        if let handle = dlopen(path, RTLD_NOW),
           let createPtr = dlsym(handle, "MTActuatorCreateFromDeviceID"),
           let actuatePtr = dlsym(handle, "MTActuatorActuate") {
            createFn = unsafeBitCast(createPtr, to: CreateFn.self)
            actuateFn = unsafeBitCast(actuatePtr, to: ActuateFn.self)
            if let openPtr = dlsym(handle, "MTActuatorOpen") {
                openFn = unsafeBitCast(openPtr, to: OpenFn.self)
            } else {
                openFn = nil
            }
        } else {
            createFn = nil
            openFn = nil
            actuateFn = nil
        }
    }

    public func tick(strength: HapticStrength, deviceID: UInt64) {
        guard strength != .off, deviceID != 0,
              let actuateFn,
              let actuator = actuator(for: deviceID) else {
            return
        }
        let pattern: Int32
        switch strength {
        case .off: return
        case .light: pattern = 4
        case .medium: pattern = 5
        case .strong: pattern = 6
        }
        _ = actuateFn(actuator, pattern, 0, 0, 0)
    }

    private func actuator(for deviceID: UInt64) -> UnsafeMutableRawPointer? {
        lock.lock()
        defer { lock.unlock() }
        if let existing = actuators[deviceID] {
            return existing
        }
        guard !failedDevices.contains(deviceID), let createFn else {
            return nil
        }
        guard let actuator = createFn(deviceID) else {
            failedDevices.insert(deviceID)
            return nil
        }
        if let openFn, openFn(actuator) != 0 {
            failedDevices.insert(deviceID)
            return nil
        }
        actuators[deviceID] = actuator
        return actuator
    }
}
