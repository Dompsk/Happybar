import AppKit
import Combine
import Foundation

/// Auto-detects the physical MacBook camera notch width and height in screen points
/// using `NSScreen.auxiliaryTopLeftArea`, `auxiliaryTopRightArea`, and `safeAreaInsets.top`,
/// and refreshes automatically whenever display resolution or monitor configuration changes.
@MainActor
final class NotchMetrics: ObservableObject {
    static let shared = NotchMetrics()

    @Published private(set) var hasNotch: Bool = false
    @Published private(set) var physicalNotchWidth: CGFloat = 0
    @Published private(set) var physicalNotchHeight: CGFloat = 0

    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    private init() {
        refresh()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    func refresh() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            hasNotch = false
            physicalNotchWidth = 0
            physicalNotchHeight = 0
            return
        }

        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let detectedWidth = rightArea.minX - leftArea.maxX
            hasNotch = true
            physicalNotchHeight = topInset
            // Guard against unexpected zero/negative values on unusual virtual displays
            physicalNotchWidth = (detectedWidth >= 100 && detectedWidth <= 320) ? detectedWidth : 180
        } else {
            hasNotch = topInset > 0
            physicalNotchHeight = topInset
            physicalNotchWidth = topInset > 0 ? 180 : 0
        }
    }
}
