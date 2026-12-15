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

func opencodeTokens5h() -> Int64? {
    let dataHome = ProcessInfo.processInfo.environment["XDG_DATA_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        ?? NSHomeDirectory() + "/.local/share"
    let db = dataHome + "/opencode/opencode.db"
    guard FileManager.default.fileExists(atPath: db) else { return nil }
    let cutoff = Int64((Date().timeIntervalSince1970 - 18_000) * 1000)
    let query = "SELECT COALESCE(SUM(tokens_input+tokens_output),0) FROM session_v2 WHERE time_updated >= \(cutoff);"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = ["file:\(db)?mode=ro", query]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let out = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0,
          let text = String(data: out, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    return Int64(text)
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
if source == "opencode", let tokens = opencodeTokens5h() {
    notice["tokens5h"] = Int(tokens)
}
DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.dompsk.happybar.ai-activity"), object: nil, userInfo: notice, deliverImmediately: true)
