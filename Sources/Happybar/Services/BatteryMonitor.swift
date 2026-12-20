import Combine
import Foundation
import IOKit.ps

@MainActor
final class BatteryMonitor: ObservableObject {
    static let shared = BatteryMonitor()

    @Published var percentage: Int = 100
    @Published var isCharging: Bool = false
    @Published var hasBattery: Bool = false

    private var timer: Timer?
    private var powerSourceRunLoopSource: CFRunLoopSource?
    private var hasNotifiedLowBattery: Bool = false
    private var hasInitializedChargingState: Bool = false
    private var previousIsCharging: Bool = false

    private init() {
        update()
        installPowerSourceObserver()
        let t = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.update()
            }
        }
        t.tolerance = 5.0
        timer = t
    }

    private func installPowerSourceObserver() {
        let callback: IOPowerSourceCallbackType = { _ in
            Task { @MainActor in
                BatteryMonitor.shared.update()
            }
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSourceRunLoopSource = source
        }
    }

    func update() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            if hasBattery { hasBattery = false }
            return
        }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType {
                if !hasBattery { hasBattery = true }
                if let current = desc[kIOPSCurrentCapacityKey] as? Int,
                   let maxCap = desc[kIOPSMaxCapacityKey] as? Int, maxCap > 0 {
                    let clamped = max(0, min(100, Int((Double(current) / Double(maxCap)) * 100.0)))
                    if percentage != clamped { percentage = clamped }
                }
                if let state = desc[kIOPSPowerSourceStateKey] as? String {
                    let charging = (state == kIOPSACPowerValue) || ((desc[kIOPSIsChargingKey] as? Bool) ?? false)
                    if isCharging != charging { isCharging = charging }
                }
                checkLowBatteryAlert()
                return
            }
        }
        if hasBattery { hasBattery = false }
    }

    private func checkLowBatteryAlert() {
        guard hasBattery else { return }

        // Auto-detect charger plug-in transition (false -> true)
        if hasInitializedChargingState {
            if isCharging && !previousIsCharging {
                hasNotifiedLowBattery = false
                AppState.shared.triggerChargingBanner(percentage: percentage)
            }
        } else {
            hasInitializedChargingState = true
        }
        previousIsCharging = isCharging

        let threshold = SettingsManager.shared.lowBatteryThreshold
        guard SettingsManager.shared.lowBatteryAlertEnabled else { return }

        if isCharging || percentage > threshold + 5 {
            hasNotifiedLowBattery = false
            return
        }

        if percentage <= threshold && !hasNotifiedLowBattery {
            hasNotifiedLowBattery = true
            AppState.shared.triggerLowBatteryBanner(percentage: percentage)
        }
    }

    func previewLowBatteryAlert() {
        AppState.shared.close(force: true, haptic: false)
        let previewPct = hasBattery ? min(percentage, SettingsManager.shared.lowBatteryThreshold) : SettingsManager.shared.lowBatteryThreshold
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            AppState.shared.triggerLowBatteryBanner(percentage: previewPct)
        }
    }
}
