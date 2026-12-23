import SwiftUI

private struct QuotaRow: Sendable {
    let group: String
    let period: String
    let remaining: Double
    var reset: Date?
}

private struct QuotaReading: Sendable {
    var rows: [QuotaRow] = []
    var note = ""

    @MainActor func checkAlert(for provider: AIProvider) {
        if let row = rows.first(where: { $0.period == "5h" }), let reset = row.reset {
            QuotaAlerts.check(provider, remaining: row.remaining, reset: reset)
        }
    }
}

@MainActor
final class QuotaState: ObservableObject {
    static let shared = QuotaState()
    var didShowIntro = false
    @Published var heading = "Quota remaining"
    private var refreshing = false
    private var lastAttempt = Date.distantPast
    private var lastAgyRevision = 0
    @Published var lastSuccess: Date?
    private var openCodeAttempt = Date.distantPast
    private var openCodeRevision = 0
    private var loadingOpenCode = false

    func refreshOpenCode() async {
        guard !loadingOpenCode, revision != openCodeRevision || Date().timeIntervalSince(openCodeAttempt) >= 300 else { return }
        openCodeAttempt = Date()
        openCodeRevision = revision
        loadingOpenCode = true
        openCode = await Task.detached(priority: .utility) { QuotaView.openCodeUsage() }.value
        loadingOpenCode = false
    }

    var agyFiveHourRemaining: Int? {
        guard let row = agy.rows.first(where: { $0.period == "5h" }),
              row.reset.map({ $0 > Date() }) ?? true else { return nil }
        return Int(row.remaining.rounded())
    }

    var interval: TimeInterval { ProcessInfo.processInfo.isLowPowerModeEnabled ? 120 : 30 }

    func refreshAntigravity() async {
        guard !refreshing, revision != lastAgyRevision || Date().timeIntervalSince(lastAttempt) >= interval else { return }
        refreshing = true
        defer { refreshing = false }
        lastAgyRevision = revision
        lastAttempt = Date()
        let next = await Task.detached(priority: .utility) { QuotaView.agyUsage() }.value
        next.checkAlert(for: .antigravity)
        if next.rows.isEmpty && !agy.rows.isEmpty {
            agy.note = "Refresh failed · Retry ↻"
        } else {
            agy = next
            if !next.rows.isEmpty { lastSuccess = Date() }
        }
    }

    @Published fileprivate var codex = QuotaReading(note: "Loading…")
    @Published fileprivate var agy = QuotaReading(note: "Loading…")
    @Published var openCode = "Loading…"
    @Published var revision = 0

}

struct QuotaView: View {
    @ObservedObject private var state = QuotaState.shared

    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: HappybarTheme { settings.appTheme }
    private let spectrum: [Color] = [.pink, .orange, .yellow, .mint, .cyan, .blue, .purple]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(state.heading).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                        .accessibilityLabel("Quota remaining")
                    Spacer()
                    Button { state.revision += 1 } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Refresh quota")
                }
                HStack(alignment: .top, spacing: 8) {
                    card("Antigravity", icon: "sparkles", color: .mint) {
                        meters(state.agy, colors: spectrum)
                        if let date = state.lastSuccess {
                            Text("Updated \(date.formatted(.relative(presentation: .numeric)))")
                                .foregroundStyle(.secondary)
                                .help(date.formatted())
                        }
                    }
                    card("Codex", icon: "terminal", color: theme.accentPrimary) {
                        meters(state.codex, colors: [theme.accentPrimary, theme.accentSecondary])
                    }
                }
                Divider().opacity(0.45)
                card("OpenCode", icon: "chevron.left.forwardslash.chevron.right", color: theme.accentTertiary) {
                    HStack {
                        Text("Last 7 days").foregroundStyle(.secondary)
                        Spacer()
                        Text(state.openCode).monospacedDigit()
                    }
                }
            }
            .font(.caption)
        }
        .task {
            guard !state.didShowIntro else { return }
            state.didShowIntro = true
            guard !reduceMotion, settings.showBootSplash else { return }
            let title = "Quota remaining"
            defer { state.heading = title }
            for length in 0...title.count {
                state.heading = String(title.prefix(length)) + "▌"
                do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
            }
        }
        .task(id: state.revision) {
            await state.refreshOpenCode()
        }
        .task(id: state.revision) {
            state.codex = await CodexQuotaCache.shared.snapshot(revision: state.revision)
            state.codex.checkAlert(for: .codex)
        }
        .task(id: state.revision) {
            while !Task.isCancelled {
                await state.refreshAntigravity()
                do { try await Task.sleep(for: .seconds(state.interval), tolerance: .seconds(4)) } catch { return }
            }
        }
    }

    private func card<Content: View>(_ title: String, icon: String, color: Color,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).bold()
            }
            content()
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)

    }

    @ViewBuilder
    private func meters(_ reading: QuotaReading, colors: [Color]) -> some View {
        ForEach(reading.rows.indices, id: \.self) { index in
            let row = reading.rows[index]
            if !row.group.isEmpty && (index == 0 || reading.rows[index - 1].group != row.group) {
                Text(row.group).foregroundStyle(.secondary)
            }
            HStack {
                Text(row.period).frame(minWidth: 48, alignment: .leading)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.13))
                        Capsule()
                            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: geometry.size.width * row.remaining / 100)
                    }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
                Text(row.remaining / 100, format: .percent.precision(.fractionLength(0...1)))
                    .monospacedDigit().frame(minWidth: 45, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(row.group) \(row.period), \(row.remaining.formatted()) percent remaining")
            if let reset = row.reset {
                Text("Resets \(reset.formatted(.relative(presentation: .numeric)))")
                    .font(.caption2).foregroundStyle(.secondary).help(reset.formatted())
            }
        }
        if !reading.note.isEmpty {
            Text(reading.note).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }

    nonisolated fileprivate static func openCodeUsage() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [home + "/.opencode/bin/opencode", home + "/.local/bin/opencode", "/opt/homebrew/bin/opencode", "/usr/local/bin/opencode"]
        guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else { return "OpenCode CLI unavailable" }
        guard let result = output(path, ["stats", "--days", "7", "--json"]),
              let stats = try? JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any],
              let sessions = stats["sessions"] as? Int, let prompts = stats["prompts"] as? Int else {
            return "Usage unavailable"
        }
        return "\(sessions.formatted()) sessions · \(prompts.formatted()) prompts"
    }

    nonisolated private static func output(_ path: String, _ arguments: [String]) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let result = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return process.terminationStatus == 0 && !result.isEmpty ? result : nil
    }

    nonisolated fileprivate static func agyUsage() -> QuotaReading {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [home + "/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else { return QuotaReading(note: "agy CLI unavailable") }
        guard let result = output(path, ["usage"]) else {
            return QuotaReading(note: "Usage unavailable. Check agy login.")
        }
        let lines = result.components(separatedBy: .newlines).filter { !$0.isEmpty }
        let rows = lines.compactMap { line -> QuotaRow? in
            let fields = line.components(separatedBy: "\t")
            guard fields.count >= 3, fields[0].caseInsensitiveCompare("Gemini Models") == .orderedSame,
                  fields[2].hasSuffix("%"),
                  let percent = Double(fields[2].dropLast()), (0...100).contains(percent) else { return nil }
            let period = fields[1].replacingOccurrences(of: " Limit Remaining", with: "")
                .replacingOccurrences(of: "Five Hour", with: "5h")
            return QuotaRow(group: "", period: period, remaining: percent, reset: fields.dropFirst(3).first.flatMap { try? Date.ISO8601FormatStyle().parse($0) })
        }
        return rows.isEmpty ? QuotaReading(note: "Gemini quota unavailable") : QuotaReading(rows: rows)
    }

}

private actor CodexQuotaCache {
    static let shared = CodexQuotaCache()
    private struct Cursor {
        let offset: UInt64
        let size: UInt64
        let modified: Date
        let inode: UInt64
    }
    private var cursors: [URL: Cursor] = [:]
    private var tracked: [URL] = []
    private var lastScan = Date.distantPast
    private var latest = Date.distantPast
    private var reading = QuotaReading(note: "No recent Codex quota snapshot")

    private var lastCheck = Date.distantPast
    private var lastRevision = 0

    func snapshot(revision: Int) -> QuotaReading {
        guard revision != lastRevision || Date().timeIntervalSince(lastCheck) >= 5 else { return reading }
        lastCheck = Date()
        lastRevision = revision
        let fm = FileManager.default
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let root = home.appendingPathComponent("sessions")
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        // Periodically rediscover older sessions that may have been resumed.
        if Date().timeIntervalSince(lastScan) >= 600 {
            lastScan = Date()
            let files = fm.enumerator(at: root, includingPropertiesForKeys: keys)?.allObjects as? [URL] ?? []
            tracked = files.filter { $0.pathExtension == "jsonl" }.map {
                ($0, (try? $0.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast)
            }.sorted { $0.1 > $1.1 }.prefix(20).map { $0.0 }
            cursors = cursors.filter { tracked.contains($0.key) }
        }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy/MM/dd"
        let today = root.appendingPathComponent(day.string(from: Date()))
        let newFiles = (try? fm.contentsOfDirectory(at: today, includingPropertiesForKeys: keys)) ?? []
        var seen = Set<URL>()
        for file in tracked + newFiles where file.pathExtension == "jsonl" && seen.insert(file).inserted {
            guard let attrs = try? fm.attributesOfItem(atPath: file.path),
                  let size = attrs[.size] as? UInt64, let modified = attrs[.modificationDate] as? Date,
                  let inode = attrs[.systemFileNumber] as? UInt64 else { continue }
            guard modified >= latest else { continue }
            let old = cursors[file]
            if let old, old.size == size, old.modified == modified, old.inode == inode { continue }
            let offset = old.flatMap { $0.inode == inode && size > $0.size ? $0.offset : nil } ?? 0
            let start = max(offset, size - min(size, 2_000_000))
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            guard (try? handle.seek(toOffset: start)) != nil,
                  let data = try? handle.read(upToCount: Int(size - start)) else { continue }
            let end = data.lastIndex(of: 10).map { start + UInt64($0 + 1) } ?? start
            cursors[file] = Cursor(offset: end, size: size, modified: modified, inode: inode)
            for line in data.split(separator: 10).reversed() where line.range(of: Data("\"rate_limits\"".utf8)) != nil {
                guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let payload = event["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                      let limits = payload["rate_limits"] as? [String: Any],
                      (limits["limit_id"] as? String ?? "codex") == "codex" else { continue }
                let rows = ["primary", "secondary"].compactMap { key -> QuotaRow? in
                    guard let window = limits[key] as? [String: Any], let used = window["used_percent"] as? Double,
                          let minutes = window["window_minutes"] as? Int else { return nil }
                    let label = minutes == 300 ? "5h" : minutes == 10080 ? "Weekly" : "\(minutes) min"
                    guard (0...100).contains(used) else { return nil }
                    return QuotaRow(group: "", period: label, remaining: 100 - used, reset: (window["resets_at"] as? Double).map(Date.init(timeIntervalSince1970:)))
                }
                if !rows.isEmpty {
                    let formatter = ISO8601DateFormatter()
                    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    let stamp = event["timestamp"] as? String ?? ""
                    let date = formatter.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp)
                    if let date, date >= latest {
                        latest = date
                        reading = QuotaReading(rows: rows, note: "Updated " + date.formatted(date: .abbreviated, time: .shortened))
                    }
                    break
                }
            }
        }
        return reading
    }
}
