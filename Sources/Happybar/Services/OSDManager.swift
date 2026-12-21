import Combine
import Foundation

enum OSDEvent: Equatable {
    case volume(level: Double, isMuted: Bool)
    case brightness(level: Double)
    case keepAwake(active: Bool)
    case timerFinished(label: String)
}

@MainActor
final class OSDManager: ObservableObject {
    static let shared = OSDManager()

    @Published private(set) var event: OSDEvent?
    private var dismissal: Task<Void, Never>?
    private let isEnabled: () -> Bool

    init(isEnabled: @escaping () -> Bool = { SettingsManager.shared.showNotchOSD }) {
        self.isEnabled = isEnabled
    }

    func show(_ event: OSDEvent) {
        guard isEnabled() else { return }
        dismissal?.cancel()
        self.event = event
        dismissal = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.6)) }
            catch { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        event = nil
    }
}
