import SwiftUI

private final class QuotaState: ObservableObject {
    @Published var codex = "Loading…"
    @Published var agy = "Loading…"
    @Published var revision = 0

}

struct QuotaView: View {
    @StateObject private var state = QuotaState()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Codex").bold()
                    Spacer()
                    Button { state.revision += 1 } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Refresh quota")
                }
                Text(state.codex)
                Text("Antigravity").bold()
                Text(state.agy)
            }
            .font(.caption)
        }
        .task(id: state.revision) {
            let snapshot = await Task.detached { Self.codexSnapshot() }.value
            guard !Task.isCancelled else { return }
            state.codex = snapshot
            let usage = await Task.detached { Self.agyUsage() }.value
            guard !Task.isCancelled else { return }
            state.agy = usage
        }
    }

    nonisolated private static func agyUsage() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [home + "/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else { return "agy CLI unavailable" }
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["usage"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "Unable to launch agy" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let result = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return process.terminationStatus == 0 && !result.isEmpty ? result : "Usage unavailable. Check agy login."
    }

    nonisolated private static func codexSnapshot() -> String {
        let fm = FileManager.default
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let files = fm.enumerator(at: home.appendingPathComponent("sessions"), includingPropertiesForKeys: [.contentModificationDateKey])
        let recent = (files?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "jsonl" }.map {
            ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        for (file, _) in recent.prefix(20) {
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd() else { continue }
            try? handle.seek(toOffset: size - min(size, 2_000_000))
            guard let data = try? handle.readToEnd() else { continue }
            for line in data.split(separator: 10).reversed() where line.range(of: Data("\"rate_limits\"".utf8)) != nil {
                guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let payload = event["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                      let limits = payload["rate_limits"] as? [String: Any],
                      (limits["limit_id"] as? String ?? "codex") == "codex" else { continue }
                let rows = ["primary", "secondary"].compactMap { key -> String? in
                    guard let window = limits[key] as? [String: Any], let used = window["used_percent"] as? Double,
                          let minutes = window["window_minutes"] as? Int else { return nil }
                    let label = minutes == 300 ? "5h" : minutes == 10080 ? "Weekly" : "\(minutes) min"
                    return "\(label) · \((100 - used).formatted())% remaining"
                }
                if !rows.isEmpty { return (rows + ["Snapshot · " + (event["timestamp"] as? String ?? "unknown time")]).joined(separator: "\n") }
            }
        }
        return "No recent Codex quota snapshot"
    }
}
