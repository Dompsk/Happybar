import Combine
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var isSneakPeekVisible: Bool = false

    private var sneakPeekTask: Task<Void, Never>?

    private init() {}

    func open(haptic: Bool = true) {
        if !isExpanded {
            if haptic { SettingsManager.shared.performHaptic(.alignment) }
            isExpanded = true
            NowPlayingController.shared.refreshIfStale()
        }
    }

    func close(force: Bool = false, haptic: Bool = false) {
        if isPinned && !force { return }
        if isExpanded {
            if haptic { SettingsManager.shared.performHaptic(.alignment) }
            isExpanded = false
            if force { isPinned = false }
        }
    }

    func toggle() {
        if isExpanded {
            close(force: true, haptic: true)
        } else {
            open(haptic: true)
        }
    }

    func triggerSneakPeek(duration: Double = 3.2) {
        guard SettingsManager.shared.showSneakPeek, !isExpanded else { return }
        sneakPeekTask?.cancel()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            isSneakPeekVisible = true
        }
        sneakPeekTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                self?.isSneakPeekVisible = false
            }
        }
    }
}
