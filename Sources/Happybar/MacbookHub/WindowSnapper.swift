import AppKit
import ApplicationServices
import Foundation

public enum WindowSnapMath {
    public static func frame(for action: CornerAction, in visibleFrame: CGRect) -> CGRect? {
        let x = visibleFrame.minX
        let y = visibleFrame.minY
        let width = visibleFrame.width
        let height = visibleFrame.height
        switch action {
        case .snapLeft:
            return CGRect(x: x, y: y, width: (width / 2).rounded(.down), height: height)
        case .snapRight:
            let leftWidth = (width / 2).rounded(.down)
            return CGRect(x: x + leftWidth, y: y, width: width - leftWidth, height: height)
        case .snapBottom:
            return CGRect(x: x, y: y, width: width, height: (height / 2).rounded(.down))
        case .snapTop:
            let bottomHeight = (height / 2).rounded(.down)
            return CGRect(x: x, y: y + bottomHeight, width: width, height: height - bottomHeight)
        case .snapMaximize:
            return visibleFrame
        case .snapCenter:
            let centerWidth = width * 0.75
            let centerHeight = height * 0.75
            return CGRect(
                x: x + (width - centerWidth) / 2,
                y: y + (height - centerHeight) / 2,
                width: centerWidth,
                height: centerHeight
            )
        case .none, .mute, .playPause, .nextTrack, .previousTrack, .lockScreen, .missionControl, .showDesktop, .spotlight, .togglePanel:
            return nil
        }
    }
}

/// Snaps the focused window via Accessibility (already granted). Any failure
/// (no focused window, app refuses AX sizing) is a silent no-op.
public enum WindowSnapper {
    public static func snap(_ action: CornerAction) {
        guard let window = focusedWindow() else { return }
        let center = windowCenter(window)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
        guard let screen else { return }
        guard let frame = WindowSnapMath.frame(for: action, in: screen.visibleFrame) else { return }
        setSize(frame.size, on: window)
        setPosition(frame.origin, on: window)
    }

    private static func focusedWindow() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return nil
        }
        var element = focusedRef as! AXUIElement
        for _ in 0..<6 {
            if role(of: element) == (kAXWindowRole as String) {
                return element
            }
            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success,
                  let parentRef,
                  CFGetTypeID(parentRef) == AXUIElementGetTypeID() else {
                return nil
            }
            element = parentRef as! AXUIElement
        }
        return nil
    }

    private static func role(of element: AXUIElement) -> String? {
        var roleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
              let roleRef else {
            return nil
        }
        return roleRef as? String
    }

    private static func windowCenter(_ window: AXUIElement) -> CGPoint {
        var position = CGPoint.zero
        var size = CGSize.zero
        if let positionValue = axValue(from: window, attribute: kAXPositionAttribute as CFString),
           AXValueGetValue(positionValue, .cgPoint, &position) {
            if let sizeValue = axValue(from: window, attribute: kAXSizeAttribute as CFString),
               AXValueGetValue(sizeValue, .cgSize, &size) {
                return CGPoint(x: position.x + size.width / 2, y: position.y + size.height / 2)
            }
        }
        return CGPoint(x: NSScreen.main?.frame.midX ?? 0, y: NSScreen.main?.frame.midY ?? 0)
    }

    private static func axValue(from element: AXUIElement, attribute: CFString) -> AXValue? {
        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &valueRef) == .success,
              let valueRef,
              CFGetTypeID(valueRef) == AXValueGetTypeID() else {
            return nil
        }
        return (valueRef as! AXValue)
    }

    private static func setSize(_ size: CGSize, on window: AXUIElement) {
        var size = size
        guard let value = withUnsafePointer(to: &size, { AXValueCreate(.cgSize, $0) }) else { return }
        _ = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }

    private static func setPosition(_ point: CGPoint, on window: AXUIElement) {
        var point = point
        guard let value = withUnsafePointer(to: &point, { AXValueCreate(.cgPoint, $0) }) else { return }
        _ = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }
}
