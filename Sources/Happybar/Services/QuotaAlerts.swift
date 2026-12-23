import Foundation
import UserNotifications

@MainActor
enum QuotaAlerts {
    private static var pending = Set<String>()

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    static func check(_ provider: AIProvider, remaining: Double, reset: Date) {
        let threshold = SettingsManager.shared.quotaAlertThreshold
        guard provider == .codex || provider == .antigravity,
              threshold > 0, (0...Double(threshold)).contains(remaining), reset > Date() else { return }
        let key = "quotaAlertUntil." + provider.rawValue
        guard UserDefaults.standard.double(forKey: key) <= Date().timeIntervalSince1970,
              pending.insert(key).inserted else { return }

        Task {
            defer { pending.remove(key) }
            let center = UNUserNotificationCenter.current()
            let permission = await center.notificationSettings()
            guard permission.authorizationStatus == .authorized,
                  SettingsManager.shared.quotaAlertThreshold > 0,
                  remaining <= Double(SettingsManager.shared.quotaAlertThreshold), reset > Date() else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(provider.name) · Five-hour quota"
            content.body = "\(Int(ceil(remaining)))% remaining. Resets at \(reset.formatted(date: .omitted, time: .shortened))."
            do {
                try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
                UserDefaults.standard.set(reset.timeIntervalSince1970, forKey: key)
            } catch { return }
        }
    }
}
