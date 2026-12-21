import ApplicationServices
import SwiftUI

@MainActor
final class AccessibilityStatusMonitor: ObservableObject {
    @Published var isTrusted: Bool = AXIsProcessTrusted()
    nonisolated(unsafe) private var timer: Timer?

    deinit {
        timer?.invalidate()
    }

    func refresh() {
        let nowTrusted = AXIsProcessTrusted()
        if nowTrusted != isTrusted {
            withAnimation(.easeInOut(duration: 0.25)) {
                isTrusted = nowTrusted
            }
        }
        if nowTrusted {
            stopPolling()
        } else {
            startPollingIfNeeded()
        }
    }

    private func startPollingIfNeeded() {
        guard !isTrusted, timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }
        t.tolerance = 0.25
        timer = t
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }
}
