import CoreGraphics
import Foundation

/// Raw contact layout (MTFinger/MTTouch) as validated by the Task 1 probe:
/// stride 96 bytes, normalized position increases rightward/upward, and the
/// stable per-finger identity is `pathIndex` (fingerID changes at touch onset).
private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var pathIndex: Int32
    var state: UInt32
    var fingerID: Int32
    var handID: Int32
    var normalizedX: Float
    var normalizedY: Float
    var normalizedVelX: Float
    var normalizedVelY: Float
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteX: Float
    var absoluteY: Float
    var absoluteVelX: Float
    var absoluteVelY: Float
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTCallback = @convention(c) (MTDeviceRef?, UnsafeRawPointer?, Int, Double, Int) -> Void

private let multitouchFrameCallback: MTCallback = { device, rawTouches, count, _, _ in
    guard let bridge = MultitouchBridge.currentActive() else { return }
    let timestamp = CFAbsoluteTimeGetCurrent()
    let samples = bridge.convertFrame(rawTouches: rawTouches, count: count, timestamp: timestamp)
    let deviceID = device.map { bridge.deviceID(for: $0) } ?? 0
    let modifiers = bridge.currentModifiers()
    DispatchQueue.main.async {
        bridge.dispatch(samples: samples, modifiers: modifiers, deviceID: deviceID)
    }
}

/// Feeds normalized `TouchSample` frames from every MTDevice to the engine.
/// The app owns exactly one bridge, so the C callback reaches it through a
/// single active-instance slot (the registration API validated by Task 1's
/// probe has no refcon in the form used here).
public final class MultitouchBridge: @unchecked Sendable {
    public struct RawTouch: Equatable, Sendable {
        public var id: Int32
        public var x: Float
        public var y: Float
        public var size: Float

        public init(id: Int32, x: Float, y: Float, size: Float) {
            self.id = id
            self.x = x
            self.y = y
            self.size = size
        }
    }

    public typealias FrameHandler = ([TouchSample], ModifierState, UInt64) -> Void

    private static let activeLock = NSLock()
    nonisolated(unsafe) private static weak var activeInstance: MultitouchBridge?

    fileprivate static func currentActive() -> MultitouchBridge? {
        activeLock.lock()
        defer { activeLock.unlock() }
        return activeInstance
    }

    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias RegisterFn = @convention(c) (MTDeviceRef, MTCallback) -> Void
    private typealias UnregisterFn = @convention(c) (MTDeviceRef, MTCallback) -> Void
    private typealias StartFn = @convention(c) (MTDeviceRef, Int32) -> Int32
    private typealias StopFn = @convention(c) (MTDeviceRef) -> Int32
    private typealias GetDeviceIDFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32

    private let onFrames: FrameHandler
    private var devices: [MTDeviceRef] = []
    private var unregisterFn: UnregisterFn?
    private var stopFn: StopFn?
    private var getDeviceIDFn: GetDeviceIDFn?
    private let stateLock = NSLock()
    private var isActive = false
    private let deviceIDLock = NSLock()
    private var deviceIDCache: [MTDeviceRef: UInt64] = [:]

    public init(onFrames: @escaping FrameHandler) {
        self.onFrames = onFrames
    }

    deinit {
        stop()
    }

    static let debugEnabled = ProcessInfo.processInfo.environment["MHB_DEBUG"] != nil

    static func debugLog(_ message: String) {
        if debugEnabled {
            NSLog("[MHB] %@", message)
        }
    }

    @discardableResult
    public func start() -> Bool {
        guard devices.isEmpty else { return true }
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_NOW),
              let createListPtr = dlsym(handle, "MTDeviceCreateList"),
              let registerPtr = dlsym(handle, "MTRegisterContactFrameCallback"),
              let startPtr = dlsym(handle, "MTDeviceStart"),
              let stopPtr = dlsym(handle, "MTDeviceStop") else {
            Self.debugLog("bridge start FAILED: dlopen/symbol missing")
            return false
        }
        stopFn = unsafeBitCast(stopPtr, to: StopFn.self)
        if let unregisterPtr = dlsym(handle, "MTUnregisterContactFrameCallback") {
            unregisterFn = unsafeBitCast(unregisterPtr, to: UnregisterFn.self)
        }
        if let getIDPtr = dlsym(handle, "MTDeviceGetDeviceID") {
            getDeviceIDFn = unsafeBitCast(getIDPtr, to: GetDeviceIDFn.self)
        }
        let createList = unsafeBitCast(createListPtr, to: CreateListFn.self)
        let register = unsafeBitCast(registerPtr, to: RegisterFn.self)
        let start = unsafeBitCast(startPtr, to: StartFn.self)
        guard let deviceList = createList()?.takeRetainedValue() else {
            Self.debugLog("bridge start FAILED: MTDeviceCreateList nil")
            return false
        }

        stateLock.lock()
        isActive = true
        stateLock.unlock()

        Self.activeLock.lock()
        Self.activeInstance = self
        Self.activeLock.unlock()

        let count = CFArrayGetCount(deviceList)
        Self.debugLog("bridge start: \(count) device(s)")
        for i in 0..<count {
            guard let raw = CFArrayGetValueAtIndex(deviceList, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            register(device, multitouchFrameCallback)
            let status = start(device, 0)
            Self.debugLog("bridge device \(i): MTDeviceStart status=\(status)")
            if status == 0 {
                devices.append(device)
            } else {
                unregisterFn?(device, multitouchFrameCallback)
            }
        }
        if devices.isEmpty {
            stateLock.lock()
            isActive = false
            stateLock.unlock()
            Self.activeLock.lock()
            if Self.activeInstance === self {
                Self.activeInstance = nil
            }
            Self.activeLock.unlock()
            return false
        }
        return true
    }

    public func stop() {
        stateLock.lock()
        isActive = false
        stateLock.unlock()

        Self.activeLock.lock()
        if Self.activeInstance === self {
            Self.activeInstance = nil
        }
        Self.activeLock.unlock()

        if let stopFn, !devices.isEmpty {
            for device in devices {
                unregisterFn?(device, multitouchFrameCallback)
                _ = stopFn(device)
            }
            devices.removeAll()
        }

        deviceIDLock.lock()
        deviceIDCache.removeAll()
        deviceIDLock.unlock()
    }

    public static func makeSamples(raw: [RawTouch], timestamp: Double) -> [TouchSample] {
        raw.map { TouchSample(id: $0.id, x: $0.x, y: $0.y, size: $0.size, timestamp: timestamp) }
    }

    fileprivate func convertFrame(rawTouches: UnsafeRawPointer?, count: Int, timestamp: Double) -> [TouchSample] {
        guard let rawTouches, count > 0 else { return [] }
        let touches = rawTouches.bindMemory(to: MTTouch.self, capacity: count)
        var raw: [RawTouch] = []
        raw.reserveCapacity(count)
        for i in 0..<count {
            let touch = touches[i]
            // 1 = StartInRange, 3 = MakeTouch, 4 = Touching. Hover (2),
            // break (5), linger (6) and out-of-range (7) are not contacts.
            guard touch.state == 1 || touch.state == 3 || touch.state == 4 else { continue }
            raw.append(RawTouch(id: touch.pathIndex, x: touch.normalizedX, y: touch.normalizedY, size: touch.majorAxis))
        }
        return Self.makeSamples(raw: raw, timestamp: timestamp)
    }

    fileprivate func deviceID(for device: MTDeviceRef) -> UInt64 {
        deviceIDLock.lock()
        defer { deviceIDLock.unlock() }
        if let cached = deviceIDCache[device] {
            return cached
        }
        var id: UInt64 = 0
        let resolved = getDeviceIDFn?(device, &id) == 0 ? id : 0
        deviceIDCache[device] = resolved
        return resolved
    }

    func currentModifiers() -> ModifierState {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let fine = flags.contains(.maskShift) && flags.contains(.maskAlternate)
        let required = flags.contains(.maskSecondaryFn) || flags.contains(.maskAlternate)
        return ModifierState(fineControl: fine, requiredModifierHeld: required)
    }

    private var lastFrameLogAt: Date = .distantPast

    func dispatch(samples: [TouchSample], modifiers: ModifierState, deviceID: UInt64) {
        stateLock.lock()
        let active = isActive
        stateLock.unlock()
        guard active else { return }
        if Self.debugEnabled, !samples.isEmpty, Date().timeIntervalSince(lastFrameLogAt) > 1.0 {
            lastFrameLogAt = Date()
            if let first = samples.first {
                Self.debugLog("frames n=\(samples.count) first id=\(first.id) x=\(first.x) y=\(first.y) size=\(first.size)")
            }
        }
        onFrames(samples, modifiers, deviceID)
    }
}
