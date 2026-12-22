import Combine
import Foundation
import os
import SwiftUI

private let diagLog = Logger(subsystem: "com.dompsk.happybar", category: "diag")

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var isSneakPeekVisible: Bool = false
    @Published var isLowBatteryBannerVisible: Bool = false
    @Published var lowBatteryBannerPercentage: Int = 40
    @Published var isChargingBannerVisible: Bool = false
    @Published var chargingBannerPercentage: Int = 100
    @Published var activeLINENotification: LINEMessageNotification?

    /// Bumped on every explicit open/close request. Hover-scheduled work
    /// captures the value when scheduled and aborts if it changed meanwhile,
    /// so a delayed hover-close cannot kill a panel the user just opened
    /// (or switched tabs on) via shortcut/click.
    private(set) var intentGeneration: UInt64 = 0

    private var sneakPeekTask: Task<Void, Never>?
    private var lowBatteryTask: Task<Void, Never>?
    private var chargingTask: Task<Void, Never>?
    private var lineBannerTask: Task<Void, Never>?
    private var isLINEBannerHovered: Bool = false

    private init() {}

    func open(haptic: Bool = true) {
        intentGeneration &+= 1
        diagLog.debug("AppState.open requested expanded=\(self.isExpanded, privacy: .public) pinned=\(self.isPinned, privacy: .public)")
        if isSneakPeekVisible {
            sneakPeekTask?.cancel()
            sneakPeekTask = nil
            isSneakPeekVisible = false
        }
        if !isExpanded {
            if haptic { SettingsManager.shared.performHaptic(.alignment) }
            isExpanded = true
            NowPlayingController.shared.refreshIfStale()
            diagLog.debug("AppState.open -> expanded")
        } else {
            diagLog.debug("AppState.open no-op (already expanded)")
        }
    }

    func close(force: Bool = false, haptic: Bool = false) {
        intentGeneration &+= 1
        diagLog.debug("AppState.close requested force=\(force, privacy: .public) expanded=\(self.isExpanded, privacy: .public) pinned=\(self.isPinned, privacy: .public)")
        if isPinned && !force {
            diagLog.debug("AppState.close blocked by pin")
            return
        }
        if isExpanded {
            if haptic { SettingsManager.shared.performHaptic(.alignment) }
            isExpanded = false
            if force { isPinned = false }
            diagLog.debug("AppState.close -> collapsed")
        } else {
            diagLog.debug("AppState.close no-op (already collapsed)")
        }
    }

    func toggle() {
        diagLog.debug("AppState.toggle expanded=\(self.isExpanded, privacy: .public)")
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

    func triggerLowBatteryBanner(percentage: Int, duration: Double = 5.5) {
        lowBatteryTask?.cancel()
        lowBatteryBannerPercentage = percentage
        SettingsManager.shared.performHaptic(.levelChange)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            isLowBatteryBannerVisible = true
        }
        lowBatteryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                self?.isLowBatteryBannerVisible = false
            }
        }
    }

    func dismissLowBatteryBanner() {
        lowBatteryTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            isLowBatteryBannerVisible = false
        }
    }

    func triggerChargingBanner(percentage: Int, duration: Double = 3.8) {
        lowBatteryTask?.cancel()
        chargingTask?.cancel()
        chargingBannerPercentage = percentage
        SettingsManager.shared.performHaptic(.alignment)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
            isLowBatteryBannerVisible = false
            isChargingBannerVisible = true
        }
        chargingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                self?.isChargingBannerVisible = false
            }
        }
    }

    func triggerLINENotification(_ notification: LINEMessageNotification) {
        guard SettingsManager.shared.lineNotificationsEnabled, !isExpanded else { return }
        lineBannerTask?.cancel()
        if SettingsManager.shared.linePlayHaptic {
            SettingsManager.shared.performHaptic(.alignment)
        }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.80)) {
            activeLINENotification = notification
        }
        scheduleLINEDismiss()
    }

    func dismissLINENotification() {
        lineBannerTask?.cancel()
        lineBannerTask = nil
        isLINEBannerHovered = false
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            activeLINENotification = nil
        }
    }

    func setLINENotificationHovered(_ hovered: Bool) {
        isLINEBannerHovered = hovered
        if hovered {
            lineBannerTask?.cancel()
            lineBannerTask = nil
        } else if activeLINENotification != nil {
            scheduleLINEDismiss(duration: 1.8)
        }
    }

    private func scheduleLINEDismiss(duration: Double? = nil) {
        let delay = duration ?? SettingsManager.shared.lineBannerDuration
        lineBannerTask?.cancel()
        lineBannerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled, !self.isLINEBannerHovered else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                self.activeLINENotification = nil
            }
        }
    }
}
