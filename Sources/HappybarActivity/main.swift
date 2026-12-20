import Foundation

typealias Object = [String: Any]
let args = CommandLine.arguments
guard args.count == 2, ["claude", "codex", "gemini", "opencode", "claude-status", "antigravity"].contains(args[1]) else { exit(0) }
let source = args[1]
let input = FileHandle.standardInput.readDataToEndOfFile()
guard let event = (try? JSONSerialization.jsonObject(with: input)) as? Object else {
    // Antigravity parses this helper's stdout, so a malformed payload still has
    // to answer with a JSON object instead of nothing.
    if source == "antigravity" { print("{}") }
    exit(0)
}

// A rollout can grow to hundreds of MB. Look only at the recent tail, and only
// at token_count records carrying a five-hour window and a future reset.
func codexTail(_ path: String) -> Object? {
    guard path.hasSuffix(".jsonl"),
          let handle = FileHandle(forReadingAtPath: path) else { return nil }
    defer { try? handle.close() }
    guard let end = try? handle.seekToEnd() else { return nil }
    try? handle.seek(toOffset: end - min(end, 256 * 1024))
    let data = handle.readDataToEndOfFile()
    for line in data.split(separator: 10).reversed() where line.range(of: Data("\"rate_limits\"".utf8)) != nil {
        guard let row = (try? JSONSerialization.jsonObject(with: line)) as? Object,
              let payload = row["payload"] as? Object, payload["type"] as? String == "token_count",
              let limits = payload["rate_limits"] as? Object else { continue }
        for key in ["primary", "secondary"] {
            if let window = limits[key] as? Object, window["window_minutes"] as? Int == 300 {
                return window
            }
        }
    }
    return nil
}

func codexWindow(transcriptPath: String?, sessionID: String) -> Object? {
    if let transcriptPath, FileManager.default.fileExists(atPath: transcriptPath),
       let window = codexTail(transcriptPath) {
        return window
    }
    guard !sessionID.isEmpty else { return nil }
    let root = URL(fileURLWithPath: NSHomeDirectory() + "/.codex/sessions")
    guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey],
                                                      options: [.skipsHiddenFiles]) else { return nil }
    let matches = walker.compactMap { $0 as? URL }.filter {
        $0.pathExtension == "jsonl" && $0.lastPathComponent.contains(sessionID)
    }
    let newest = matches.max {
        let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        return a < b
    }
    return newest.flatMap { codexTail($0.path) }
}

final class SQLiteRunBox: @unchecked Sendable {
    let process: Process
    let readHandle: FileHandle
    private let lock = NSLock()
    private var output: Data?

    init(process: Process, readHandle: FileHandle) {
        self.process = process
        self.readHandle = readHandle
    }

    func setOutput(_ data: Data?) {
        lock.lock()
        output = data
        lock.unlock()
    }

    var value: Data? {
        lock.lock()
        defer { lock.unlock() }
        return output
    }
}

/// Runs `/usr/bin/sqlite3` with stdin/stderr detached and a hard wall-clock
/// timeout so a locked DB or stalled pipe can never hang an AI hook.
func runSQLite(arguments: [String], timeoutSeconds: Double = 2.0) -> Data? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = arguments
    let pipe = Pipe()
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    try? pipe.fileHandleForWriting.close()

    let box = SQLiteRunBox(process: process, readHandle: pipe.fileHandleForReading)
    let done = DispatchSemaphore(value: 0)
    DispatchQueue.global(qos: .userInitiated).async {
        let data = box.readHandle.readDataToEndOfFile()
        try? box.readHandle.close()
        box.process.waitUntilExit()
        if box.process.terminationStatus == 0 {
            box.setOutput(data)
        }
        done.signal()
    }

    if done.wait(timeout: .now() + timeoutSeconds) == .timedOut {
        let pid = process.processIdentifier
        if process.isRunning {
            process.terminate()
            usleep(50_000)
            if process.isRunning && pid > 0 {
                kill(pid, SIGKILL)
            }
        }
        return nil
    }
    return box.value
}

func opencodeRows(_ db: String, _ query: String) -> [[String]]? {
    guard let out = runSQLite(arguments: ["-cmd", ".timeout 500", "-separator", "\t", "file:\(db)?mode=ro", query]),
          var text = String(data: out, encoding: .utf8) else { return nil }
    if text.hasSuffix("\n") { text.removeLast() }
    if text.isEmpty { return [] }
    return text.components(separatedBy: "\n").map { $0.components(separatedBy: "\t") }
}

struct ModelSums {
    let model: String
    let input: Int64
    let output: Int64
    let cacheRead: Int64
    let reasoning: Int64
    let steps: Int64
    var tokens: Int64 { input + output }
}

func opencodeUsage(sessionID: String) -> (currentModel: String?, currentTokens: Int64, breakdown: [ModelSums])? {
    guard let usage = opencodeAllUsage(sessionID: sessionID) else { return nil }
    var shown = Array(usage.breakdown.prefix(6))
    if let currentModel = usage.currentModel, !shown.contains(where: { $0.model == currentModel }),
       let match = usage.breakdown.first(where: { $0.model == currentModel }) {
        shown.append(match)
    }
    return (usage.currentModel, usage.currentTokens, shown)
}

func opencodeAllUsage(sessionID: String) -> (currentModel: String?, currentTokens: Int64, breakdown: [ModelSums])? {
    let dataHome = ProcessInfo.processInfo.environment["XDG_DATA_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        ?? NSHomeDirectory() + "/.local/share"
    let db = dataHome + "/opencode/opencode.db"
    guard FileManager.default.fileExists(atPath: db) else { return nil }
    let sid = sessionID.replacingOccurrences(of: "\0", with: "").replacingOccurrences(of: "'", with: "''")
    let cutoff = Int64((Date().timeIntervalSince1970 - 18_000) * 1000)
    guard let current = opencodeRows(db, "SELECT json_extract(data,'$.model.id') FROM session_message WHERE type='assistant' AND session_id='\(sid)' ORDER BY time_created DESC LIMIT 1;"),
          let sums = opencodeRows(db, "SELECT json_extract(data,'$.model.id') AS m, COALESCE(SUM(json_extract(data,'$.tokens.input')),0), COALESCE(SUM(json_extract(data,'$.tokens.output')),0), COALESCE(SUM(json_extract(data,'$.tokens.cache.read')),0), COALESCE(SUM(json_extract(data,'$.tokens.reasoning')),0), COUNT(*) FROM session_message WHERE type='assistant' AND time_created >= \(cutoff) AND m IS NOT NULL GROUP BY m ORDER BY COALESCE(SUM(json_extract(data,'$.tokens.input')),0) + COALESCE(SUM(json_extract(data,'$.tokens.output')),0) DESC;")
    else { return nil }
    let breakdown: [ModelSums] = sums.compactMap { row in
        guard row.count == 6, !row[0].isEmpty, let input = Int64(row[1]), let output = Int64(row[2]),
              let cacheRead = Int64(row[3]), let reasoning = Int64(row[4]), let steps = Int64(row[5]) else { return nil }
        return ModelSums(model: row[0], input: input, output: output, cacheRead: cacheRead, reasoning: reasoning, steps: steps)
    }
    let currentModel = current.first?.first.flatMap { $0.isEmpty ? nil : $0 }
    let currentTokens: Int64
    if let currentModel {
        currentTokens = breakdown.first(where: { $0.model == currentModel })?.tokens ?? 0
    } else {
        currentTokens = breakdown.reduce(into: Int64(0)) { $0 += $1.tokens }
    }
    return (currentModel, currentTokens, breakdown)
}

struct GoMeter {
    let percent: Int
    let resetsAt: Double
    let rateLimited: Bool

    var status: String { rateLimited ? "rate-limited" : "ok" }
}

func goPacked(_ meter: GoMeter) -> String {
    "\(meter.percent)|\(Int(meter.resetsAt))|\(meter.status)"
}

struct GoUsage {
    let rolling: GoMeter?
    let weekly: GoMeter?
    let monthly: GoMeter?

    var isEmpty: Bool { rolling == nil && weekly == nil && monthly == nil }
}

struct GoCache {
    let attemptedAt: Double?
    let fetchedAt: Double?
    let usage: GoUsage?
}

let goUsageURL = "https://opencode.ai/inference/go/v1/usage"

func goAPIKey() -> String? {
    let configHome = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        ?? NSHomeDirectory() + "/.config"
    guard let data = FileManager.default.contents(atPath: configHome + "/opencode/opencode.json"),
          let config = (try? JSONSerialization.jsonObject(with: data)) as? Object,
          let provider = config["provider"] as? Object,
          let go = provider["opencode-go"] as? Object,
          let options = go["options"] as? Object,
          let key = options["apiKey"] as? String, !key.isEmpty, !key.hasPrefix("{") else { return nil }
    return key
}

func isoSeconds(_ text: String) -> Double? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return (fractional.date(from: text) ?? plain.date(from: text))?.timeIntervalSince1970
}

func goMeter(_ raw: Any?) -> GoMeter? {
    guard let object = raw as? Object, let status = object["status"] as? String,
          status == "ok" || status == "rate-limited",
          let percent = (object["percent"] as? NSNumber)?.doubleValue, percent.isFinite,
          let text = object["resetsAt"] as? String, let reset = isoSeconds(text) else { return nil }
    return GoMeter(percent: Int(min(max(percent.rounded(), 0), 100)), resetsAt: reset, rateLimited: status == "rate-limited")
}

func goMeterFromCache(_ raw: Any?) -> GoMeter? {
    guard let object = raw as? Object, let percent = (object["percent"] as? NSNumber)?.doubleValue,
          percent.isFinite, let reset = (object["resetsAt"] as? NSNumber)?.doubleValue, reset.isFinite,
          let status = object["status"] as? String, status == "ok" || status == "rate-limited" else { return nil }
    return GoMeter(percent: Int(min(max(percent.rounded(), 0), 100)), resetsAt: reset, rateLimited: status == "rate-limited")
}

let goCacheURL = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Caches/com.dompsk.happybar/go-usage-cache.json")

func readGoCache() -> GoCache? {
    guard let data = FileManager.default.contents(atPath: goCacheURL.path),
          let object = (try? JSONSerialization.jsonObject(with: data)) as? Object else { return nil }
    let usage = GoUsage(rolling: goMeterFromCache(object["rolling"]), weekly: goMeterFromCache(object["weekly"]),
                        monthly: goMeterFromCache(object["monthly"]))
    return GoCache(attemptedAt: (object["attemptedAt"] as? NSNumber)?.doubleValue,
                   fetchedAt: (object["fetchedAt"] as? NSNumber)?.doubleValue,
                   usage: usage.isEmpty ? nil : usage)
}

/// Returns false when nothing could be persisted, so callers can fail closed
/// instead of acting on a claim or result that only exists in memory.
func writeGoCache(_ cache: GoCache) -> Bool {
    var object: Object = [:]
    if let attemptedAt = cache.attemptedAt { object["attemptedAt"] = attemptedAt }
    if let fetchedAt = cache.fetchedAt { object["fetchedAt"] = fetchedAt }
    for (name, meter) in [("rolling", cache.usage?.rolling), ("weekly", cache.usage?.weekly), ("monthly", cache.usage?.monthly)] {
        if let meter {
            object[name] = ["percent": meter.percent, "resetsAt": meter.resetsAt, "status": meter.status] as Object
        }
    }
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return false }
    do {
        try FileManager.default.createDirectory(at: goCacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: goCacheURL, options: .atomic)
        return true
    } catch {
        return false
    }
}

let goLockURL = goCacheURL.deletingLastPathComponent().appendingPathComponent("go-usage.lock")

/// Runs `body` with the cross-process lock on the Go usage cache, returning
/// false when the lock could not be taken. Helpers are spawned per hook event
/// without waiting for each other, so the cache check/claim and the result
/// write are serialised with `flock`. The lock is never held across the
/// network fetch, which is why a busy lock is only waited for briefly: the
/// caller then fails closed to the cached usage instead of queueing up.
func withGoCacheLock(_ body: () -> Void) -> Bool {
    try? FileManager.default.createDirectory(at: goLockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let fd = open(goLockURL.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    let deadline = Date().addingTimeInterval(0.2)
    while flock(fd, LOCK_EX | LOCK_NB) != 0 {
        guard Date() < deadline else { return false }
        usleep(10_000)
    }
    defer { flock(fd, LOCK_UN) }
    body()
    return true
}

final class GoResponse: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Data?

    func set(_ data: Data?) {
        lock.lock(); stored = data; lock.unlock()
    }

    var value: Data? {
        lock.lock(); defer { lock.unlock() }
        return stored
    }
}

func fetchGoUsage(key: String) -> GoUsage? {
    guard let url = URL(string: goUsageURL) else { return nil }
    var request = URLRequest(url: url)
    request.timeoutInterval = 4
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    let session = URLSession(configuration: .ephemeral)
    let response = GoResponse()
    let done = DispatchSemaphore(value: 0)
    session.dataTask(with: request) { data, http, _ in
        if (http as? HTTPURLResponse)?.statusCode == 200 { response.set(data) }
        done.signal()
    }.resume()
    _ = done.wait(timeout: .now() + 4.5)
    session.invalidateAndCancel()
    guard let data = response.value,
          let object = (try? JSONSerialization.jsonObject(with: data)) as? Object,
          let usage = object["usage"] as? Object else { return nil }
    let go = GoUsage(rolling: goMeter(usage["rolling"]), weekly: goMeter(usage["weekly"]), monthly: goMeter(usage["monthly"]))
    return go.isEmpty ? nil : go
}

func goUsage() -> GoUsage? {
    /// `clock` must be read after the cache was read or written: a helper can
    /// enter before another one stamps a claim or result and still take the
    /// lock after it, so an entry-time clock would see that stamp as future.
    func recent(_ time: Double?, within seconds: Double, at clock: Double) -> Bool {
        guard let time else { return false }
        let age = clock - time
        return age >= 0 && age < seconds
    }
    /// Cached usage fetched less than 10 minutes before `clock`.
    func usable(_ cache: GoCache?, at clock: Double) -> GoUsage? {
        recent(cache?.fetchedAt, within: 600, at: clock) ? cache?.usage : nil
    }
    // Cache writes are atomic renames, and a cache fetched within the last
    // minute is never rewritten, so it can be served without the lock.
    let cache = readGoCache()
    if recent(cache?.fetchedAt, within: 60, at: Date().timeIntervalSince1970), let usage = cache?.usage { return usage }
    guard let key = goAPIKey() else { return usable(cache, at: Date().timeIntervalSince1970) }
    // Claim the attempt before any networking. Every helper that finds a
    // recent claim serves the fallback instead of fetching as well.
    var claim: Double?
    var settled: GoUsage?
    var fallback: GoUsage?
    let locked = withGoCacheLock {
        // Reread under the lock, judging freshness against the clock as of now
        // rather than at entry.
        let cache = readGoCache()
        let clock = Date().timeIntervalSince1970
        fallback = usable(cache, at: clock)
        if recent(cache?.fetchedAt, within: 60, at: clock), let usage = cache?.usage {
            settled = usage
        } else if !recent(cache?.attemptedAt, within: 60, at: clock) {
            if writeGoCache(GoCache(attemptedAt: clock, fetchedAt: cache?.fetchedAt, usage: cache?.usage)) {
                claim = clock
            }
        }
    }
    // Lock busy or unavailable: fail closed to the best cache, judged now,
    // and do not fetch.
    guard locked else { return usable(readGoCache(), at: Date().timeIntervalSince1970) }
    // Another helper's claim in force, or the claim could not be persisted:
    // fail closed to the cache and do not fetch.
    guard let claim else { return settled ?? fallback }
    guard let fetched = fetchGoUsage(key: key) else { return fallback }
    // A busy lock or failed write here only means this event's result is not
    // cached, so a later event may fetch again; the claim still throttles it.
    _ = withGoCacheLock {
        // Publish only while the attempt is still ours, so a slower result can
        // never replace a newer one written in the meantime.
        if readGoCache()?.attemptedAt == claim {
            _ = writeGoCache(GoCache(attemptedAt: claim, fetchedAt: Date().timeIntervalSince1970, usage: fetched))
        }
    }
    return fetched
}

// Antigravity quota: an opportunistic pull from the fixed quota endpoint,
// only while the access token in ~/.gemini/oauth_creds.json is still valid.
// The token is read for the request header only — never logged, posted, or
// written to the cache (which holds numbers/dates/status only).
struct AgyMeter {
    let percentUsed: Int
    let resetsAt: Double
    let disabled: Bool
}

struct AgyUsage {
    let gemini5h: AgyMeter?
    let geminiWeekly: AgyMeter?
    let threeP5h: AgyMeter?
    let threePWeekly: AgyMeter?

    var isEmpty: Bool { gemini5h == nil && geminiWeekly == nil && threeP5h == nil && threePWeekly == nil }
}

struct AgyPoolUsage {
    let fiveHour: AgyMeter?
    let weekly: AgyMeter?
}

struct AgyCache {
    let attemptedAt: Double?
    let fetchedAt: Double?
    let usage: AgyUsage?
}

let agyQuotaURL = "https://daily-cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary"
let agyCacheURL = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Caches/com.dompsk.happybar/agy-usage-cache.json")
let agyLockURL = agyCacheURL.deletingLastPathComponent().appendingPathComponent("agy-usage.lock")

/// The stored access token, or nil (→ no fetch at all) when it is missing or
/// its `expiry_date` (ms epoch) is already past.
func agyAccessToken() -> String? {
    guard let data = FileManager.default.contents(atPath: NSHomeDirectory() + "/.gemini/oauth_creds.json"),
          let object = (try? JSONSerialization.jsonObject(with: data)) as? Object,
          let token = object["access_token"] as? String, !token.isEmpty,
          let expiryMs = (object["expiry_date"] as? NSNumber)?.doubleValue, expiryMs.isFinite,
          expiryMs > Date().timeIntervalSince1970 * 1000 else { return nil }
    return token
}

func agyMeter(_ bucket: Object) -> AgyMeter? {
    guard let resetText = bucket["resetTime"] as? String, let reset = isoSeconds(resetText), reset.isFinite else { return nil }
    let disabled = (bucket["disabled"] as? NSNumber)?.boolValue ?? false
    let remainingPercent: Int
    if disabled {
        remainingPercent = 0
    } else if let fraction = (bucket["remainingFraction"] as? NSNumber)?.doubleValue, fraction.isFinite {
        remainingPercent = Int(min(max((fraction * 100).rounded(), 0), 100))
    } else {
        // Proto3 omission of remainingFraction with a reset time means the
        // bucket is exhausted.
        remainingPercent = 0
    }
    return AgyMeter(percentUsed: 100 - remainingPercent, resetsAt: reset, disabled: disabled)
}

func agyMeterFromCache(_ raw: Any?) -> AgyMeter? {
    guard let object = raw as? Object, let percent = (object["percentUsed"] as? NSNumber)?.doubleValue,
          percent.isFinite, let reset = (object["resetsAt"] as? NSNumber)?.doubleValue, reset.isFinite else { return nil }
    return AgyMeter(percentUsed: Int(min(max(percent.rounded(), 0), 100)), resetsAt: reset,
                    disabled: (object["disabled"] as? NSNumber)?.intValue == 1)
}

func readAgyCache() -> AgyCache? {
    guard let data = FileManager.default.contents(atPath: agyCacheURL.path),
          let object = (try? JSONSerialization.jsonObject(with: data)) as? Object else { return nil }
    let usage = AgyUsage(gemini5h: agyMeterFromCache(object["gemini5h"]), geminiWeekly: agyMeterFromCache(object["geminiWeekly"]),
                         threeP5h: agyMeterFromCache(object["threeP5h"]), threePWeekly: agyMeterFromCache(object["threePWeekly"]))
    return AgyCache(attemptedAt: (object["attemptedAt"] as? NSNumber)?.doubleValue,
                    fetchedAt: (object["fetchedAt"] as? NSNumber)?.doubleValue,
                    usage: usage.isEmpty ? nil : usage)
}

/// Returns false when nothing could be persisted, so callers can fail closed.
func writeAgyCache(_ cache: AgyCache) -> Bool {
    var object: Object = [:]
    if let attemptedAt = cache.attemptedAt { object["attemptedAt"] = attemptedAt }
    if let fetchedAt = cache.fetchedAt { object["fetchedAt"] = fetchedAt }
    for (name, meter) in [("gemini5h", cache.usage?.gemini5h), ("geminiWeekly", cache.usage?.geminiWeekly),
                          ("threeP5h", cache.usage?.threeP5h), ("threePWeekly", cache.usage?.threePWeekly)] {
        if let meter {
            object[name] = ["percentUsed": meter.percentUsed, "resetsAt": meter.resetsAt,
                            "disabled": meter.disabled ? 1 : 0] as Object
        }
    }
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return false }
    do {
        try FileManager.default.createDirectory(at: agyCacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: agyCacheURL, options: .atomic)
        return true
    } catch {
        return false
    }
}

/// Cross-process lock on the Antigravity usage cache, mirroring `withGoCacheLock`:
/// the lock is never held across the network fetch, and a busy lock is only
/// waited for briefly before the caller fails closed to the cached usage.
func withAgyCacheLock(_ body: () -> Void) -> Bool {
    try? FileManager.default.createDirectory(at: agyLockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let fd = open(agyLockURL.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    let deadline = Date().addingTimeInterval(0.2)
    while flock(fd, LOCK_EX | LOCK_NB) != 0 {
        guard Date() < deadline else { return false }
        usleep(10_000)
    }
    defer { flock(fd, LOCK_UN) }
    body()
    return true
}

typealias AgyResponse = GoResponse

func fetchAgyUsage(token: String) -> AgyUsage? {
    guard let url = URL(string: agyQuotaURL) else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 4
    request.httpBody = Data("{\"project\":\"aicode-consumers\"}".utf8)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    request.setValue("antigravity/2.24.0 Darwin/arm64", forHTTPHeaderField: "User-Agent")
    let session = URLSession(configuration: .ephemeral)
    let response = AgyResponse()
    let done = DispatchSemaphore(value: 0)
    session.dataTask(with: request) { data, http, _ in
        if (http as? HTTPURLResponse)?.statusCode == 200 { response.set(data) }
        done.signal()
    }.resume()
    _ = done.wait(timeout: .now() + 4.5)
    session.invalidateAndCancel()
    guard let data = response.value,
          let object = (try? JSONSerialization.jsonObject(with: data)) as? Object,
          let groups = object["groups"] as? [Any] else { return nil }
    var meters: [String: AgyMeter] = [:]
    for group in groups {
        guard let groupObject = group as? Object, let buckets = groupObject["buckets"] as? [Any] else { continue }
        for raw in buckets {
            guard let bucket = raw as? Object else { continue }
            let id = (bucket["bucketId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (bucket["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            guard let id, ["gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"].contains(id),
                  let meter = agyMeter(bucket) else { continue }
            meters[id] = meter
        }
    }
    let usage = AgyUsage(gemini5h: meters["gemini-5h"], geminiWeekly: meters["gemini-weekly"],
                         threeP5h: meters["3p-5h"], threePWeekly: meters["3p-weekly"])
    return usage.isEmpty ? nil : usage
}

/// Lock/claim/cache fetch mirroring `goUsage()`: at most one fetch per 60 s
/// across helper processes (claim persisted under the lock before networking,
/// judged with a fresh under-lock clock), generation-checked publish, and a
/// ≤10 min stale fallback on failure.
func agyCachedUsage(token: String) -> AgyUsage? {
    func recent(_ time: Double?, within seconds: Double, at clock: Double) -> Bool {
        guard let time else { return false }
        let age = clock - time
        return age >= 0 && age < seconds
    }
    func usable(_ cache: AgyCache?, at clock: Double) -> AgyUsage? {
        recent(cache?.fetchedAt, within: 600, at: clock) ? cache?.usage : nil
    }
    let cache = readAgyCache()
    if recent(cache?.fetchedAt, within: 60, at: Date().timeIntervalSince1970), let usage = cache?.usage { return usage }
    var claim: Double?
    var settled: AgyUsage?
    var fallback: AgyUsage?
    let locked = withAgyCacheLock {
        // Reread under the lock, judging freshness against the clock as of now.
        let cache = readAgyCache()
        let clock = Date().timeIntervalSince1970
        fallback = usable(cache, at: clock)
        if recent(cache?.fetchedAt, within: 60, at: clock), let usage = cache?.usage {
            settled = usage
        } else if !recent(cache?.attemptedAt, within: 60, at: clock) {
            if writeAgyCache(AgyCache(attemptedAt: clock, fetchedAt: cache?.fetchedAt, usage: cache?.usage)) {
                claim = clock
            }
        }
    }
    guard locked else { return usable(readAgyCache(), at: Date().timeIntervalSince1970) }
    guard let claim else { return settled ?? fallback }
    guard let fetched = fetchAgyUsage(token: token) else { return fallback }
    _ = withAgyCacheLock {
        // Publish only while the attempt is still ours.
        if readAgyCache()?.attemptedAt == claim {
            _ = writeAgyCache(AgyCache(attemptedAt: claim, fetchedAt: Date().timeIntervalSince1970, usage: fetched))
        }
    }
    return fetched
}

/// The current pool's meters for `modelName`: claude/gpt models draw on the 3p
/// pool, everything else (including a missing model) on the gemini pool. An
/// exhausted (disabled) weekly pool leaves nothing in the 5h pool either.
func agyUsage(modelName: String) -> AgyPoolUsage? {
    guard let token = agyAccessToken(), let usage = agyCachedUsage(token: token) else { return nil }
    let lowered = modelName.lowercased()
    let is3p = lowered.contains("claude") || lowered.contains("gpt")
    let weekly = is3p ? usage.threePWeekly : usage.geminiWeekly
    var fiveHour = is3p ? usage.threeP5h : usage.gemini5h
    if weekly?.disabled == true, let meter = fiveHour {
        fiveHour = AgyMeter(percentUsed: 100, resetsAt: meter.resetsAt, disabled: true)
    }
    return AgyPoolUsage(fiveHour: fiveHour, weekly: weekly)
}

// Antigravity (IDE/App/CLI) speaks its own hook schema: camelCase event names,
// `conversationId`, a nested `toolCall`, and `terminationReason`. Its hooks
// parse stdout, so every event answers with exactly one JSON object and the
// helper always exits 0.
// Sanitise an Antigravity model name: strip control characters and cap at 48.
func agySanitiseModelName(_ raw: String) -> String {
    let stripped = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.map { Character($0) })
    let trimmed = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.count > 48 { return String(trimmed.prefix(48)) }
    return trimmed
}

// Read-only lookup of a conversation title from Antigravity's summaries DB.
// Returns nil on any failure, missing row, or empty result; never throws.
func agyChatTitle(conversationId: String) -> String? {
    let db = NSHomeDirectory() + "/.gemini/antigravity/conversation_summaries.db"
    guard FileManager.default.fileExists(atPath: db) else { return nil }
    let escaped = conversationId.replacingOccurrences(of: "\0", with: "").replacingOccurrences(of: "'", with: "''")
    // immutable=1 is required: while Antigravity holds the WAL, a plain
    // mode=ro open fails with SQLITE_CANTOPEN, so titles would always be nil.
    guard let out = runSQLite(arguments: [
        "-separator", "\t", "file:\(db)?mode=ro&immutable=1",
        "SELECT title FROM conversation_summaries WHERE conversation_id='\(escaped)' LIMIT 1;"
    ]),
          var text = String(data: out, encoding: .utf8) else { return nil }
    if text.hasSuffix("\n") { text.removeLast() }
    text = text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
    if text.count > 60 { text = String(text.prefix(60)) }
    text = text.trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : text
}

if source == "antigravity" {
    let hookName = event["hookEventName"] as? String ?? ""
    let session = String((event["conversationId"] as? String ?? event["session_id"] as? String ?? "").prefix(128))
    var notice: Object = ["provider": "antigravity", "session": session]
    var posts = false
    switch hookName {
    case "SessionStart", "PreInvocation":
        notice["phase"] = "start"
        posts = true
    case "PreToolUse":
        notice["phase"] = "tool"
        let tool = ((event["toolCall"] as? Object)?["name"] as? String ?? "").prefix(72)
        notice["tool"] = String(tool.filter { $0.isLetter || $0.isNumber || "_-.".contains($0) })
        posts = true
    case "Stop":
        let reason = (event["terminationReason"] as? String ?? "").lowercased()
        notice["phase"] = ["error", "abort", "cancel"].contains(where: reason.contains) ? "interrupted" : "done"
        posts = true
    default:
        break
    }
    // An event without a conversation cannot be tied to a banner activity.
    if posts && !session.isEmpty {
        let rawModel = event["modelName"] as? String ?? ""
        let modelName = agySanitiseModelName(rawModel)
        if let pool = agyUsage(modelName: rawModel) {
            if let fiveHour = pool.fiveHour {
                notice["used"] = Double(fiveHour.percentUsed)
                notice["reset"] = fiveHour.resetsAt
            }
            if let weekly = pool.weekly {
                notice["agyWeekly"] = "\(weekly.percentUsed)|\(Int(weekly.resetsAt))|\(weekly.disabled ? 1 : 0)"
            }
        }
        if !modelName.isEmpty { notice["modelName"] = modelName }
        if let title = agyChatTitle(conversationId: session) {
            notice["chatTitle"] = title
        }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.dompsk.happybar.ai-activity"), object: nil, userInfo: notice, deliverImmediately: true)
    }
    print(hookName == "PreToolUse" ? "{\"decision\":\"allow\"}" : "{}")
    exit(0)
}

var notice: Object = ["provider": source == "claude-status" ? "claude" : source,
                      "session": String((event["session_id"] as? String ?? "").prefix(128))]
let hook = event["hook_event_name"] as? String
switch hook {
case "UserPromptSubmit", "BeforeAgent": notice["phase"] = "start"
case "BeforeTool", "PreToolUse":
    notice["phase"] = "tool"
    let tool = (event["tool_name"] as? String ?? "").prefix(72)
    notice["tool"] = String(tool.filter { $0.isLetter || $0.isNumber || "_-.".contains($0) })
case "Stop", "AfterAgent": notice["phase"] = (event["error"] != nil || event["stop_reason"] as? String == "error") ? "interrupted" : "done"
case "Interrupt", "StopFailure": notice["phase"] = "interrupted"
default:
    guard source == "claude-status" else { exit(0) }
    notice["phase"] = "quota"
}
let rates = event["rate_limits"] as? Object
let window = source == "codex"
    ? codexWindow(transcriptPath: event["transcript_path"] as? String, sessionID: event["session_id"] as? String ?? "")
    : rates?["five_hour"] as? Object
if let used = (window?["used_percentage"] ?? window?["used_percent"]) as? Double,
   (0...100).contains(used), let reset = window?["resets_at"] as? Double, reset > Date().timeIntervalSince1970 {
    notice["used"] = used
    notice["reset"] = reset
}
if source == "claude-status" {
    if let used = notice["used"] as? Double { print("5h · \(100 - Int(used.rounded()))% left") }
} else if source == "gemini" {
    print("{}")
}
if source == "opencode", let usage = opencodeUsage(sessionID: event["session_id"] as? String ?? "") {
    notice["tokens5h"] = Int(usage.currentTokens)
    if let model = usage.currentModel { notice["modelName"] = model }
    if !usage.breakdown.isEmpty {
        notice["models5h"] = usage.breakdown.map {
            "\($0.model)\t\($0.input)\t\($0.output)\t\($0.cacheRead)\t\($0.reasoning)\t\($0.steps)"
        }.joined(separator: "\n")
    }
}
if source == "opencode", let go = goUsage() {
    if let meter = go.rolling { notice["go5h"] = goPacked(meter) }
    if let meter = go.weekly { notice["goWeekly"] = goPacked(meter) }
    if let meter = go.monthly { notice["goMonthly"] = goPacked(meter) }
}
DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.dompsk.happybar.ai-activity"), object: nil, userInfo: notice, deliverImmediately: true)
