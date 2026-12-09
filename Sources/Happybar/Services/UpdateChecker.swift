import AppKit
import Foundation
import os

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published var latestVersion: String?
    @Published var latestURL: URL?
    @Published var isUpdateAvailable: Bool = false

    private let defaults = UserDefaults.standard
    private let lastCheckKey = "UpdateChecker.lastCheckDate"
    private let cachedVersionKey = "UpdateChecker.cachedVersion"
    private let cachedURLKey = "UpdateChecker.cachedURL"

    private var lastCheckDate: Date? {
        get { defaults.object(forKey: lastCheckKey) as? Date }
        set { defaults.set(newValue, forKey: lastCheckKey) }
    }

    private init() {
        if let v = defaults.string(forKey: cachedVersionKey) {
            latestVersion = v
            isUpdateAvailable = Self.isNewer(v, than: currentVersion)
        }
        if let s = defaults.string(forKey: cachedURLKey), let u = URL(string: s) {
            latestURL = u
        }
    }

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    func checkForUpdates(userInitiated: Bool = false) {
        let now = Date()
        if !userInitiated, let last = lastCheckDate, now.timeIntervalSince(last) < 86400 {
            // Use cached result; nothing to do.
            return
        }
        lastCheckDate = now

        Task {
            do {
                let url = URL(string: "https://api.github.com/repos/dompsk/Happybar/releases/latest")!
                let (data, response) = try await URLSession.shared.data(from: url)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

                if statusCode == 403 {
                    if userInitiated {
                        showRateLimited()
                    }
                    return
                }
                if statusCode == 404 {
                    // No published release yet.
                    if userInitiated { showUpToDate() }
                    return
                }
                guard statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }

                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
                let tag = (json["tag_name"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))

                guard let version = tag, !version.isEmpty else {
                    if userInitiated { showUpToDate() }
                    return
                }
                let urlString = json["html_url"] as? String
                let releaseURL = urlString.flatMap(URL.init(string:))

                // Cache the latest known release.
                defaults.set(version, forKey: cachedVersionKey)
                if let releaseURL { defaults.set(releaseURL.absoluteString, forKey: cachedURLKey) }

                if Self.isNewer(version, than: currentVersion) {
                    latestVersion = version
                    latestURL = releaseURL
                    isUpdateAvailable = true
                    if let releaseURL {
                        showAlert(version: version, url: releaseURL)
                    }
                } else if userInitiated {
                    showUpToDate()
                }
            } catch {
                if userInitiated {
                    showError(error)
                } else {
                    Logger(subsystem: "com.dompsk.happybar", category: "update").debug("Update check failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func showAlert(version: String, url: URL) {
        let alert = NSAlert()
        alert.messageText = "Update Available"
        alert.informativeText = "Happybar \(version) is available. You are using \(currentVersion)."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(url)
        }
    }

    private func showRateLimited() {
        let alert = NSAlert()
        alert.messageText = "Update Check Unavailable"
        alert.informativeText = "GitHub rate limit reached. Please try again later."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func showUpToDate() {
        let alert = NSAlert()
        alert.messageText = "You're Up to Date"
        alert.informativeText = "Happybar \(currentVersion) is the latest version."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Update Check Failed"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private static func isNewer(_ candidate: String, than current: String) -> Bool {
        let c = candidate.split(separator: ".").compactMap { Int($0) }
        let cur = current.split(separator: ".").compactMap { Int($0) }
        let count = max(c.count, cur.count)
        for i in 0..<count {
            let a = i < c.count ? c[i] : 0
            let b = i < cur.count ? cur[i] : 0
            if a != b { return a > b }
        }
        return false
    }
}