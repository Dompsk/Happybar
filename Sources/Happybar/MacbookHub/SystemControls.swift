import AppKit
import Foundation

public enum MediaKey: Equatable, Sendable {
    case soundUp, soundDown, brightnessUp, brightnessDown, illuminationUp, illuminationDown
    case mute, playPause, nextTrack, previousTrack
}

public protocol SystemControlling: AnyObject {
    func postMediaKey(_ key: MediaKey, fine: Bool)
    func perform(_ action: CornerAction)
    func setPointerFrozen(_ frozen: Bool)
    func tickHaptic(strength: HapticStrength, deviceID: UInt64)
}

public final class SystemControls: SystemControlling {
    /// Injected by Task 5's HapticsBridge; a no-op until then.
    public var hapticTicker: (HapticStrength, UInt64) -> Void = { _, _ in }

    /// Snap routing seam (tests record instead of moving real windows).
    public var windowSnapper: (CornerAction) -> Void = { WindowSnapper.snap($0) }

    private let pointerFreeze: PointerFreezeController

    public init(pointerFreeze: PointerFreezeController = PointerFreezeController()) {
        self.pointerFreeze = pointerFreeze
    }

    // MARK: - Pure mappings (unit-tested)

    public static func key(for control: LevelControl, direction: Int) -> MediaKey {
        let up = direction >= 0
        switch control {
        case .volume: return up ? .soundUp : .soundDown
        case .brightness: return up ? .brightnessUp : .brightnessDown
        case .keyboardLight: return up ? .illuminationUp : .illuminationDown
        }
    }

    public static func shortcut(for action: CornerAction) -> (keyCode: CGKeyCode, modifiers: CGEventFlags)? {
        switch action {
        case .missionControl:
            return (126, [.maskControl]) // Control + Up arrow (system default)
        case .showDesktop:
            return (99, [.maskCommand]) // Command + F3 (system default)
        case .spotlight:
            return (49, [.maskCommand]) // Command + Space (system default)
        case .lockScreen:
            return (12, [.maskCommand, .maskControl]) // fallback: Command + Control + Q
        case .none, .mute, .playPause, .nextTrack, .previousTrack, .togglePanel,
             .snapLeft, .snapRight, .snapTop, .snapBottom, .snapMaximize, .snapCenter:
            return nil
        }
    }

    // MARK: - NX_KEYTYPE values (ev_keymap.h in the local SDK, verified Task 4)

    private static func nxKeyCode(_ key: MediaKey) -> Int32 {
        switch key {
        case .soundUp: return 0
        case .soundDown: return 1
        case .brightnessUp: return 2
        case .brightnessDown: return 3
        case .mute: return 7
        case .playPause: return 16
        case .nextTrack: return 17
        case .previousTrack: return 18
        case .illuminationUp: return 21
        case .illuminationDown: return 22
        }
    }

    // MARK: - SystemControlling

    public func postMediaKey(_ key: MediaKey, fine: Bool) {
        // Swift's CGEvent has no .systemDefined type; the NSEvent
        // system-defined recipe (subtype 8) is the supported equivalent and
        // produces the same HID events as the physical media keys.
        let code = Self.nxKeyCode(key)
        let modifiers: NSEvent.ModifierFlags = fine ? [.shift, .option] : []
        for isDown in [true, false] {
            let data1 = (Int(code) << 16) | (isDown ? 0xA00 : 0xB00)
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { continue }
            event.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    public func perform(_ action: CornerAction) {
        switch action {
        case .none, .togglePanel:
            break // handled by the coordinator, never posted to the system
        case .mute:
            postMediaKey(.mute, fine: false)
        case .playPause:
            postMediaKey(.playPause, fine: false)
        case .nextTrack:
            postMediaKey(.nextTrack, fine: false)
        case .previousTrack:
            postMediaKey(.previousTrack, fine: false)
        case .snapLeft, .snapRight, .snapTop, .snapBottom, .snapMaximize, .snapCenter:
            windowSnapper(action)
        case .missionControl, .showDesktop, .spotlight, .lockScreen:
            // No CGSession symbol was verified by the Task 1 probe, so lock
            // screen uses the documented default-shortcut fallback (spec §7.3).
            guard let shortcut = Self.shortcut(for: action) else { return }
            postShortcut(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        }
    }

    public func setPointerFrozen(_ frozen: Bool) {
        pointerFreeze.setFrozen(frozen)
    }

    public func tickHaptic(strength: HapticStrength, deviceID: UInt64) {
        hapticTicker(strength, deviceID)
    }

    // MARK: - Helpers

    private func postShortcut(keyCode: CGKeyCode, modifiers: CGEventFlags) {
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: isDown) else { continue }
            event.flags = modifiers
            event.post(tap: .cghidEventTap)
        }
    }
}
