import AppKit
import Foundation

private let pointerFreezeCallback: CGEventTapCallBack = { _, type, event, refcon in
    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }
    let controller = Unmanaged<PointerFreezeController>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        controller.handleTapDisabled()
        return Unmanaged.passUnretained(event)
    }
    if controller.isFrozen && (type == .mouseMoved || type == .leftMouseDragged || type == .rightMouseDragged) {
        return nil
    }
    return Unmanaged.passUnretained(event)
}

/// While frozen, swallows mouse-move/drag events so the cursor stays exactly
/// where the user left it during an edge slide. The tap is created lazily on
/// first freeze and re-enabled if the system disables it mid-gesture.
public final class PointerFreezeController {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    public private(set) var isFrozen = false

    public init() {}

    deinit {
        isFrozen = false
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
    }

    public func setFrozen(_ frozen: Bool) {
        if frozen {
            enableTapIfNeeded()
            guard let tap else {
                isFrozen = false
                return
            }
            CGEvent.tapEnable(tap: tap, enable: true)
            isFrozen = true
        } else {
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: false)
            }
            isFrozen = false
        }
    }

    func handleTapDisabled() {
        guard isFrozen, let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func enableTapIfNeeded() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.mouseMoved.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
            | CGEventMask(1 << CGEventType.rightMouseDragged.rawValue)
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: pointerFreezeCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return
        }
        tap = created
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
}
