import AppKit
import Foundation
import os

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published var latestVersion: String?
    @Published var latestURL: URL?
    @Published var latestAssetURL: URL?
    @Published var isUpdateAvailable: Bool = false

    private let defaults = UserDefaults.standard
    private let lastCheckKey = "UpdateChecker.lastCheckDate"
    private let cachedVersionKey = "UpdateChecker.cachedVersion"
    private let cachedURLKey = "UpdateChecker.cachedURL"
    private let cachedAssetKey = "UpdateChecker.cachedAssetURL"

    private var lastCheckDate: Date? {
        get { defaults.object(forKey: lastCheckKey) as? Date }
        set { defaults.set(newValue, forKey: lastCheckKey) }
    }

    // Short timeouts so a hung raw/API request cannot block the check for 60s.
    // Total worst case: ~5s (raw) + ~10s (API) before we give up / report timeout.
    private static func makeSession(requestTimeout: TimeInterval, resourceTimeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    private let rawSession = UpdateChecker.makeSession(requestTimeout: 5, resourceTimeout: 5)
    private let apiSession = UpdateChecker.makeSession(requestTimeout: 10, resourceTimeout: 15)
    private let downloadSession = UpdateChecker.makeSession(requestTimeout: 120, resourceTimeout: 300)
    private var isChecking = false

    private init() {
        if let v = defaults.string(forKey: cachedVersionKey) {
            latestVersion = v
            isUpdateAvailable = Self.isNewer(v, than: currentVersion)
        }
        if let s = defaults.string(forKey: cachedURLKey), let u = URL(string: s) {
            latestURL = u
        }
        if let s = defaults.string(forKey: cachedAssetKey), let u = URL(string: s) {
            latestAssetURL = u
        }
    }

    var currentVersion: String {
        AppVersion.current
    }

    func checkForUpdates(userInitiated: Bool = false) {
        guard !isChecking else { return }
        let now = Date()
        if !userInitiated, let last = lastCheckDate, now.timeIntervalSince(last) < 86400 {
            return
        }
        isChecking = true

        Task {
            defer { isChecking = false }
            do {
                var version: String?
                var releaseURL: URL?
                var assetURL: URL?

                // Prefer a lightweight raw VERSION file to avoid GitHub API rate limits.
                // Short timeout (5s): on timeout/failure we fall through to the API quickly.
                if let rawURL = URL(string: "https://raw.githubusercontent.com/Dompsk/Happybar/main/VERSION") {
                    if let (rawData, rawResponse) = try? await rawSession.data(from: rawURL),
                       (rawResponse as? HTTPURLResponse)?.statusCode == 200,
                       let rawString = String(data: rawData, encoding: .utf8) {
                        let cleaned = AppVersion.cleaned(rawString)
                        if !cleaned.isEmpty { version = cleaned }
                    }
                }

                if version == nil {
                    // Fallback to GitHub Releases API (10s request / 15s resource timeout).
                    guard let url = URL(string: "https://api.github.com/repos/Dompsk/Happybar/releases/latest") else {
                        throw URLError(.badURL)
                    }
                    let (data, response) = try await apiSession.data(from: url)
                    let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

                    if statusCode == 403 {
                        if userInitiated { showRateLimited() }
                        return
                    }
                    if statusCode == 404 {
                        lastCheckDate = Date()
                        if userInitiated { showUpToDate() }
                        return
                    }
                    guard statusCode == 200 else {
                        throw URLError(.badServerResponse)
                    }
                    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
                    let tag = (json["tag_name"] as? String).map(AppVersion.cleaned)
                    version = tag

                    let urlString = json["html_url"] as? String
                    releaseURL = urlString.flatMap(URL.init(string:))

                    let assets = json["assets"] as? [[String: Any]] ?? []
                    assetURL = assets
                        .compactMap { $0["browser_download_url"] as? String }
                        .first { $0.hasSuffix(".zip") }
                        .flatMap(URL.init(string:))
                        .flatMap { Self.isAllowedDownloadURL($0) ? $0 : nil }
                }

                lastCheckDate = Date()

                // Construct URLs from AppVersion so the asset name always matches
                // what release.sh uploads: Happybar-{version}.zip
                if let v = version {
                    if releaseURL == nil {
                        releaseURL = AppVersion.releaseURL(for: v)
                    }
                    if assetURL == nil {
                        assetURL = AppVersion.assetURL(for: v)
                    }
                }

                guard let version, !version.isEmpty else {
                    if userInitiated { showUpToDate() }
                    return
                }

                // Cache
                defaults.set(version, forKey: cachedVersionKey)
                if let releaseURL { defaults.set(releaseURL.absoluteString, forKey: cachedURLKey) }
                if let assetURL { defaults.set(assetURL.absoluteString, forKey: cachedAssetKey) }

                if Self.isNewer(version, than: currentVersion) {
                    // The raw VERSION file can be pushed before the GitHub
                    // Release asset is uploaded. Verify the zip really exists
                    // before telling the user to download it.
                    let assetStatus = await assetAvailability(assetURL)
                    if assetStatus == .missing {
                        Logger(subsystem: "com.dompsk.happybar", category: "update").debug("Version \(version) announced but asset not published yet")
                        // Don't keep the phantom version cached: init() would
                        // otherwise resurrect it as an available update on
                        // the next launch.
                        defaults.removeObject(forKey: cachedVersionKey)
                        defaults.removeObject(forKey: cachedURLKey)
                        defaults.removeObject(forKey: cachedAssetKey)
                        latestVersion = nil
                        latestURL = nil
                        latestAssetURL = nil
                        isUpdateAvailable = false
                        if userInitiated {
                            showNotPublished(version: version)
                        }
                        return
                    }
                    latestVersion = version
                    latestURL = releaseURL
                    latestAssetURL = assetURL
                    isUpdateAvailable = true
                    if let releaseURL {
                        showAlert(version: version, url: releaseURL, assetURL: assetURL)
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

    private enum AssetAvailability {
        case exists
        case missing
        case unknown
    }

    /// HEAD-checks the release zip. `.missing` only on an explicit 404;
    /// network errors/timeouts return `.unknown` so we still offer the
    /// update (the download path has its own fallback to the release page).
    private func assetAvailability(_ url: URL?) async -> AssetAvailability {
        guard let url else { return .unknown }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 10
        do {
            let (_, response) = try await apiSession.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch code {
            case 200...299: return .exists
            case 404: return .missing
            default: return .unknown
            }
        } catch {
            return .unknown
        }
    }

    private func showNotPublished(version: String) {
        let alert = NSAlert()
        alert.messageText = "Update Coming Soon"
        alert.informativeText = "Happybar \(version) has been announced, but its download is not published yet. Please try again later."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func showAlert(version: String, url: URL, assetURL: URL?) {
        let alert = NSAlert()
        alert.messageText = "Update Available"
        alert.informativeText = "Happybar \(version) is available. You are using \(currentVersion)."
        alert.addButton(withTitle: "Download and Install")
        alert.addButton(withTitle: "Later")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            Task {
                await downloadAndInstall(assetURL: assetURL, fallbackURL: url)
            }
        }
    }

    private func downloadAndInstall(assetURL: URL?, fallbackURL: URL) async {
        guard let assetURL, Self.isAllowedDownloadURL(assetURL) else {
            NSWorkspace.shared.open(fallbackURL)
            return
        }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            let (localURL, response) = try await downloadSession.download(from: assetURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                try? FileManager.default.removeItem(at: localURL)
                throw URLError(.badServerResponse)
            }

            let newApp: URL = try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                        let zipPath = tempDir.appendingPathComponent("Happybar.zip")
                        try FileManager.default.moveItem(at: localURL, to: zipPath)

                        let extractDir = tempDir.appendingPathComponent("extracted")
                        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
                        let process = Process()
                        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                        process.arguments = ["-x", "-k", zipPath.path, extractDir.path]
                        process.standardOutput = FileHandle.nullDevice
                        process.standardError = FileHandle.nullDevice
                        try process.run()
                        process.waitUntilExit()
                        guard process.terminationStatus == 0 else { throw URLError(.cannotDecodeContentData) }

                        let enumerator = FileManager.default.enumerator(at: extractDir, includingPropertiesForKeys: nil)
                        var newAppURL: URL?
                        while let file = enumerator?.nextObject() as? URL {
                            if file.pathExtension == "app" {
                                newAppURL = file
                                break
                            }
                        }
                        guard let foundApp = newAppURL else { throw URLError(.fileDoesNotExist) }
                        guard let extractedBundle = Bundle(url: foundApp),
                              extractedBundle.bundleIdentifier == "com.dompsk.happybar" else {
                            throw URLError(.cannotDecodeContentData)
                        }
                        continuation.resume(returning: foundApp)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }

            let targetApp = Bundle.main.bundleURL
            let helperScript = tempDir.appendingPathComponent("install_update.sh")
            let logPath = tempDir.appendingPathComponent("happybar_update.log").path
            // Safe swap: pass paths as positional arguments ($1, $2, $3) to avoid shell injection.
            let script = """
            #!/bin/zsh
            APP_PID=\(ProcessInfo.processInfo.processIdentifier)
            TARGET="$1"
            NEWAPP="$2"
            LOG="$3"
            STAGING="${TARGET}.staging-$$"
            BACKUP="${TARGET}.backup-$$"
            echo "helper started, waiting for $APP_PID" > "$LOG"
            for i in {1..60}; do
              if ! kill -0 $APP_PID 2>/dev/null; then break; fi
              sleep 0.5
            done
            if kill -0 $APP_PID 2>/dev/null; then
              kill -9 $APP_PID 2>/dev/null || true
              sleep 0.5
            fi
            echo "app exited" >> "$LOG"
            if ! /usr/bin/ditto "$NEWAPP" "$STAGING" 2>>"$LOG"; then
              echo "staging failed, keeping original app" >> "$LOG"
              exit 1
            fi
            if [ -e "$TARGET" ]; then
              if ! mv "$TARGET" "$BACKUP" 2>>"$LOG"; then
                echo "backup move failed, keeping original app" >> "$LOG"
                rm -rf "$STAGING"
                exit 1
              fi
            fi
            if ! mv "$STAGING" "$TARGET" 2>>"$LOG"; then
              echo "swap failed, restoring backup" >> "$LOG"
              if [ -e "$BACKUP" ]; then mv "$BACKUP" "$TARGET" 2>>"$LOG"; fi
              rm -rf "$STAGING"
              exit 1
            fi
            echo "replaced" >> "$LOG"
            rm -rf "$BACKUP"
            open "$TARGET"
            """
            try script.write(to: helperScript, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helperScript.path)

            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/zsh")
            helper.arguments = [helperScript.path, targetApp.path, newApp.path, logPath]
            helper.standardInput = FileHandle.nullDevice
            helper.standardOutput = FileHandle.nullDevice
            helper.standardError = FileHandle.nullDevice
            try helper.run()

            NowPlayingController.shared.shutdown()
            exit(0)
        } catch {
            try? FileManager.default.removeItem(at: tempDir)
            NSWorkspace.shared.open(fallbackURL)
        }
    }

    private static func isAllowedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else {
            return false
        }
        return host == "github.com" || host == "objects.githubusercontent.com" || host.hasSuffix(".githubusercontent.com")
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
        alert.informativeText = Self.friendlyMessage(for: error)
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private static func friendlyMessage(for error: Error) -> String {
        guard let urlError = error as? URLError else {
            return error.localizedDescription
        }
        switch urlError.code {
        case .timedOut:
            return "The update check timed out. Please check your connection and try again."
        case .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            return "No network connection. Please check your internet connection and try again."
        case .badServerResponse, .cannotDecodeContentData, .badURL:
            return "The update server returned an unexpected response. Please try again later."
        default:
            return "Could not check for updates (\(urlError.code.rawValue)). Please try again later."
        }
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