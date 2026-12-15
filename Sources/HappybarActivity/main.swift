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

func opencodeUsage(sessionID: String) -> (currentModel: String?, currentTokens: Int64, breakdown: [(model: String, tokens: Int64)])? {
    guard let usage = opencodeAllUsage(sessionID: sessionID) else { return nil }
    var shown = Array(usage.breakdown.prefix(6))
    if let currentModel = usage.currentModel, !shown.contains(where: { $0.model == currentModel }),
       let match = usage.breakdown.first(where: { $0.model == currentModel }) {
        shown.append(match)
    }
    return (usage.currentModel, usage.currentTokens, shown)
}

func opencodeAllUsage(sessionID: String) -> (currentModel: String?, currentTokens: Int64, breakdown: [(model: String, tokens: Int64)])? {
    let dataHome = ProcessInfo.processInfo.environment["XDG_DATA_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        ?? NSHomeDirectory() + "/.local/share"
    let db = dataHome + "/opencode/opencode.db"
    guard FileManager.default.fileExists(atPath: db) else { return nil }
    let sid = sessionID.replacingOccurrences(of: "'", with: "''")
    let cutoff = Int64((Date().timeIntervalSince1970 - 18_000) * 1000)
    guard let current = opencodeRows(db, "SELECT json_extract(data,'$.model.id') FROM session_message WHERE type='assistant' AND session_id='\(sid)' ORDER BY time_created DESC LIMIT 1;"),
          let sums = opencodeRows(db, "SELECT json_extract(data,'$.model.id') AS m, COALESCE(SUM(json_extract(data,'$.tokens.input')+json_extract(data,'$.tokens.output')),0) AS t FROM session_message WHERE type='assistant' AND time_created >= \(cutoff) AND m IS NOT NULL GROUP BY m ORDER BY t DESC;")
    else { return nil }
    let breakdown: [(model: String, tokens: Int64)] = sums.compactMap { row in
        guard row.count == 2, !row[0].isEmpty, let tokens = Int64(row[1]) else { return nil }
        return (model: row[0], tokens: tokens)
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
        notice["models5h"] = usage.breakdown.map { "\($0.model)\t\($0.tokens)" }.joined(separator: "\n")
    }
}
DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.dompsk.happybar.ai-activity"), object: nil, userInfo: notice, deliverImmediately: true)
