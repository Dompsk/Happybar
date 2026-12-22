import Combine
import Foundation
import IOKit.pwr_mgt

@MainActor
final class KeepAwakeManager: ObservableObject {
    static let shared = KeepAwakeManager()

    @Published private(set) var isActive: Bool = false

    private var assertionID: IOPMAssertionID = 0

    private init() {
        // Restore persisted state on launch without flashing an OSD.
        if SettingsManager.shared.keepAwakeEnabled {
            activate(showOSD: false)
        }
    }

    func toggle() {
        SettingsManager.shared.performHaptic(.generic)
        if isActive {
            deactivate()
        } else {
            activate()
        }
    }

    func activate(showOSD: Bool = true) {
        guard !isActive else { return }
        let reason = "Happybar Keep Awake" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )
        if result == kIOReturnSuccess {
            isActive = true
            // Persist without re-triggering activation (value may already match).
            SettingsManager.shared.keepAwakeEnabled = true
            if showOSD {
                OSDManager.shared.show(.keepAwake(active: true))
            }
        }
    }

    func deactivate(showOSD: Bool = true) {
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isActive = false
        // User-initiated off: clear the persisted preference.
        SettingsManager.shared.keepAwakeEnabled = false
        if showOSD {
            OSDManager.shared.show(.keepAwake(active: false))
        }
    }

    /// Release the assertion without changing the persisted preference.
    /// Used on app termination so Keep Awake can re-activate on next launch.
    func releaseAssertion() {
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isActive = false
    }
}
