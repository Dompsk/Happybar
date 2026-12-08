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

    private init() {
        update()
        let t = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.update()
            }
        }
        t.tolerance = 5.0
        timer = t
    }

    func update() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            hasBattery = false
            return
        }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType {
                hasBattery = true
                if let current = desc[kIOPSCurrentCapacityKey] as? Int,
                   let maxCap = desc[kIOPSMaxCapacityKey] as? Int, maxCap > 0 {
                    percentage = Int((Double(current) / Double(maxCap)) * 100.0)
                }
                if let state = desc[kIOPSPowerSourceStateKey] as? String {
                    isCharging = (state == kIOPSACPowerValue) || ((desc[kIOPSIsChargingKey] as? Bool) ?? false)
                }
                return
            }
        }
        hasBattery = false
    }
}
