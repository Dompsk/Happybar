import Combine
import Foundation
import os

struct BluetoothBatteryDevice: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let percentage: Int
    let symbolName: String
}

@MainActor
final class BluetoothBatteryMonitor: ObservableObject {
    static let shared = BluetoothBatteryMonitor()

    @Published var devices: [BluetoothBatteryDevice] = []

    var primaryDevice: BluetoothBatteryDevice? {
        devices.first
    }

    private var timer: Timer?
    private var isRefreshing = false

    private init() {
        refresh()
        let t = Timer.scheduledTimer(withTimeInterval: 90.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        t.tolerance = 10.0
        timer = t
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        Task { @MainActor [weak self] in
            let found: [BluetoothBatteryDevice] = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(returning: Self.queryBluetoothBatteries())
                }
            }
            guard let self else { return }
            self.isRefreshing = false
            if self.devices != found {
                self.devices = found
            }
        }
    }

    private nonisolated static func queryBluetoothBatteries() -> [BluetoothBatteryDevice] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return []
        }

        let finished = OSAllocatedUnfairLock(initialState: false)
        let pid = proc.processIdentifier
        let timeoutWork = DispatchWorkItem {
            finished.withLock { done in
                if !done && pid > 0 {
                    kill(pid, SIGTERM)
                }
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15.0, execute: timeoutWork)

        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        proc.waitUntilExit()
        finished.withLock { $0 = true }
        timeoutWork.cancel()

        guard proc.terminationStatus == 0 else { return [] }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let btList = root["SPBluetoothDataType"] as? [[String: Any]] else {
            return []
        }

        var results: [BluetoothBatteryDevice] = []

        for section in btList {
            guard let connected = section["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, rawInfo) in entry {
                    guard let info = rawInfo as? [String: Any] else { continue }

                    // Collect battery level from standard keys (AirPods left/right/main, mouse, keyboard, trackpad)
                    let candidates: [Any?] = [
                        info["device_batteryLevelMain"],
                        info["device_batteryLevelLeft"],
                        info["device_batteryLevelRight"],
                        info["device_batteryLevelCase"]
                    ]

                    var levels: [Int] = []
                    for candidate in candidates {
                        if let str = candidate as? String {
                            let digits = str.filter { $0.isNumber }
                            if let val = Int(digits) { levels.append(val) }
                        } else if let val = candidate as? Int {
                            levels.append(val)
                        }
                    }

                    guard let minLevel = levels.min() else { continue }
                    let lower = name.lowercased()
                    let minorType = (info["device_minorType"] as? String ?? "").lowercased()

                    let symbol: String
                    if lower.contains("airpods pro") {
                        symbol = "airpodspro"
                    } else if lower.contains("airpods max") {
                        symbol = "airpodsmax"
                    } else if lower.contains("airpods") || minorType.contains("headphone") || minorType.contains("headset") || lower.contains("beats") {
                        symbol = "airpods"
                    } else if minorType.contains("mouse") || lower.contains("mouse") {
                        symbol = "computermouse.fill"
                    } else if minorType.contains("keyboard") || lower.contains("keyboard") {
                        symbol = "keyboard.fill"
                    } else if minorType.contains("trackpad") || lower.contains("trackpad") {
                        symbol = "rectangle.and.hand.point.up.left.filled"
                    } else {
                        symbol = "dot.radiowaves.left.and.right"
                    }

                    results.append(BluetoothBatteryDevice(
                        name: name,
                        percentage: max(0, min(100, minLevel)),
                        symbolName: symbol
                    ))
                }
            }
        }

        // Prioritize AirPods/audio first, then lowest battery
        return results.sorted { a, b in
            let aAudio = a.symbolName.contains("airpods")
            let bAudio = b.symbolName.contains("airpods")
            if aAudio != bAudio { return aAudio }
            return a.percentage < b.percentage
        }
    }
}
