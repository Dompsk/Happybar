import Foundation

typealias Object = [String: Any]
let args = CommandLine.arguments
guard args.count == 2, ["claude", "codex", "gemini", "opencode", "claude-status"].contains(args[1]) else { exit(0) }
let source = args[1]
let input = FileHandle.standardInput.readDataToEndOfFile()
guard let event = (try? JSONSerialization.jsonObject(with: input)) as? Object else { exit(0) }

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

func opencodeRows(_ db: String, _ query: String) -> [[String]]? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = ["-separator", "\t", "file:\(db)?mode=ro", query]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let out = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0, var text = String(data: out, encoding: .utf8) else { return nil }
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
    let sid = sessionID.replacingOccurrences(of: "'", with: "''")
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

func writeGoCache(_ cache: GoCache) {
    var object: Object = [:]
    if let attemptedAt = cache.attemptedAt { object["attemptedAt"] = attemptedAt }
    if let fetchedAt = cache.fetchedAt { object["fetchedAt"] = fetchedAt }
    for (name, meter) in [("rolling", cache.usage?.rolling), ("weekly", cache.usage?.weekly), ("monthly", cache.usage?.monthly)] {
        if let meter {
            object[name] = ["percent": meter.percent, "resetsAt": meter.resetsAt, "status": meter.status] as Object
        }
    }
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
    try? FileManager.default.createDirectory(at: goCacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: goCacheURL, options: .atomic)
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
    let now = Date().timeIntervalSince1970
    func recent(_ time: Double?, within seconds: Double) -> Bool {
        guard let time else { return false }
        let age = now - time
        return age >= 0 && age < seconds
    }
    let cache = readGoCache()
    if recent(cache?.fetchedAt, within: 60), let usage = cache?.usage { return usage }
    let fallback = recent(cache?.fetchedAt, within: 600) ? cache?.usage : nil
    guard let key = goAPIKey() else { return fallback }
    if recent(cache?.attemptedAt, within: 60) { return fallback }
    if let fetched = fetchGoUsage(key: key) {
        writeGoCache(GoCache(attemptedAt: now, fetchedAt: now, usage: fetched))
        return fetched
    }
    writeGoCache(GoCache(attemptedAt: now, fetchedAt: cache?.fetchedAt, usage: cache?.usage))
    return fallback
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
