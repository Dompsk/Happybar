import AppKit
import Foundation

/// Hardware/OS classification shown in Settings → About → "This Mac".
///
/// Detection notes:
/// - Notch presence is display-driven: `safeAreaInsets.top > 0` on the main
///   screen (same signal the notch/pill UI mode uses), so external displays
///   without a notch are classified correctly regardless of the machine.
/// - Intel vs Apple Silicon comes from the machine architecture
///   (`hw.machine`: "x86_64" vs "arm64") and the CPU brand string.
/// - This is a macOS binary, so `.windows` is never returned here; the
///   Windows prototype (windows/prototype) has its own JS equivalent.
enum DeviceKind: String {
    case macBookNotch = "MacBook (notch)"
    case macBookNoNotch = "MacBook (no notch)"
    case macDesktop = "Mac (desktop / external)"
    case windows = "Windows"
    case unknown = "Unknown"
}

struct DeviceInfo {
    let kind: DeviceKind
    let modelIdentifier: String
    let chip: String
    let architecture: String
    let osVersion: String
    let displayDescription: String
    let hasNotch: Bool

    static var current: DeviceInfo {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let safeTop = screen?.safeAreaInsets.top ?? 0
        let hasNotch = safeTop > 0

        let model = sysctlString("hw.model")
        let chip = sysctlString("machdep.cpu.brand_string")
        let arch = sysctlString("hw.machine")

        let kind: DeviceKind
        if hasNotch {
            kind = .macBookNotch
        } else if model.hasPrefix("MacBook") {
            // Intel MacBooks and pre-notch Apple Silicon Air/Pro both land here.
            kind = .macBookNoNotch
        } else if model.hasPrefix("Mac") || model.hasPrefix("iMac") {
            kind = .macDesktop
        } else {
            kind = .unknown
        }

        let display: String
        if let screen {
            let frame = screen.frame
            let notchText = hasNotch ? "notch" : "no notch"
            display = "\(Int(frame.width))×\(Int(frame.height)) · \(notchText)"
        } else {
            display = "No display detected"
        }

        return DeviceInfo(
            kind: kind,
            modelIdentifier: model,
            chip: chip,
            architecture: arch,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            displayDescription: display,
            hasNotch: hasNotch
        )
    }

    var reportText: String {
        """
        Happybar Device Check
        Device: \(kind.rawValue)
        Model: \(modelIdentifier)
        Chip: \(chip)
        Architecture: \(architecture)
        macOS: \(osVersion)
        Display: \(displayDescription)
        Has notch: \(hasNotch ? "Yes" : "No")
        """
    }

    private static func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "Unknown" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "Unknown" }
        let value = String(cString: buffer)
        return value.isEmpty ? "Unknown" : value
    }
}
