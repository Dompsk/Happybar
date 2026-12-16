import SwiftUI

enum AIProvider: String, CaseIterable {
    case claude, codex, opencode, gemini, antigravity

    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .opencode: "OpenCode"
        case .gemini: "Gemini"
        case .antigravity: "Antigravity"
        }
    }
}

struct AIActivity {
    let provider: AIProvider
    let session: String
    let phase: String
    let tool: String

    var title: String {
        switch phase {
        case "done": "คิดเสร็จแล้ว"
        case "interrupted": "หยุดทำงานแล้ว"
        case "tool": toolDescription
        default: "กำลังประมวลผลงาน"
        }
    }
    private var toolDescription: String {
        switch tool.lowercased().components(separatedBy: ".").last {
        case "read", "read_file", "read_many_files", "view_file", "list_dir": "กำลังอ่านไฟล์"
        case "write", "edit", "write_file", "apply_patch", "replace",
             "write_to_file", "replace_file_content", "multi_replace_file_content": "กำลังแก้ไขไฟล์"
        case "grep", "glob", "search", "search_file_content", "find_by_name", "grep_search": "กำลังค้นหาในโปรเจกต์"
        case "bash", "exec_command", "run_shell_command", "run_command": "กำลังรันคำสั่ง"
        case "websearch", "webfetch", "web_search", "google_web_search", "search_web", "read_url_content": "กำลังค้นข้อมูลออนไลน์"
        case "exec": "กำลังเรียกใช้เครื่องมือ"
        default: tool.isEmpty ? "กำลังใช้เครื่องมือ" : "กำลังใช้ \(tool)"
        }
    }

}

struct OpenCodeBreakdown {
    let input: Int64
    let output: Int64
    let cacheRead: Int64
    let reasoning: Int64
    let steps: Int64
}

struct OpenCodeModelUsage {
    let model: String
    let tokens: Int64
    let breakdown: OpenCodeBreakdown?
}

struct GoMeter {
    let percent: Int
    let reset: Date
    let rateLimited: Bool
}

struct GoUsage {
    let rolling: GoMeter?
    let weekly: GoMeter?
    let monthly: GoMeter?

    var isEmpty: Bool { rolling == nil && weekly == nil && monthly == nil }
}

@MainActor
final class AIActivityMonitor: ObservableObject {
    static let shared = AIActivityMonitor()
    private let settings = SettingsManager.shared
    private var previewTask: Task<Void, Never>?
    @Published private(set) var preview: AIActivity?
    var visible: AIActivity? { preview ?? current }

    func playPreview(_ provider: AIProvider) {
        guard allows(provider) else { return }
        previewTask?.cancel()
        AppState.shared.close(force: true, haptic: false)
        previewTask = Task {
            for phase in ["start", "tool", "done"] {
                guard !Task.isCancelled, allows(provider) else { return }
                preview = AIActivity(provider: provider, session: "preview", phase: phase, tool: "read_file")
                try? await Task.sleep(for: .seconds(1.5))
            }
            if !Task.isCancelled { preview = nil }
        }
    }

    private func allows(_ provider: AIProvider) -> Bool {
        settings.aiActivityEnabled && settings.showsAIProvider(provider)
    }

    func applyPreferences() {
        pending.removeAll { !allows($0.provider) }
        if let preview, !allows(preview.provider) {
            previewTask?.cancel()
            self.preview = nil
        }
        if let current, !allows(current.provider) {
            timer?.cancel()
            advance()
        }
    }

    @Published private(set) var current: AIActivity?
    @Published private var quotas: [String: (percent: Double, reset: Date)] = [:]
    @Published private(set) var tokens5h: Int64?
    @Published private(set) var modelName: String?
    @Published private(set) var chatTitle: String?
    @Published private(set) var models5h: [OpenCodeModelUsage] = []
    @Published private(set) var goUsage: GoUsage?
    @Published private(set) var agyWeekly: (usedPercent: Int, reset: Date, disabled: Bool)?
    private var pending: [AIActivity] = []
    private var timer: Task<Void, Never>?

    private func key(_ provider: AIProvider, _ session: String) -> String {
        provider.rawValue + "/" + session
    }

    var usedPercent: Int? {
        guard preview == nil, let current, let q = quotas[key(current.provider, current.session)], q.reset > Date() else { return nil }
        return Int(q.percent.rounded())
    }

    var remainingPercent: Int? {
        usedPercent.map { 100 - $0 }
    }

    var quotaReset: Date? {
        guard preview == nil, let current, let q = quotas[key(current.provider, current.session)], q.reset > Date() else { return nil }
        return q.reset
    }

    func receive(_ info: [AnyHashable: Any]?) {
        guard let info, let raw = info["provider"] as? String, let provider = AIProvider(rawValue: raw),
              allows(provider), let session = info["session"] as? String, let phase = info["phase"] as? String else { return }
        if provider == .opencode {
            if let tokens = info["tokens5h"] as? Int {
                tokens5h = Int64(tokens)
            } else if let tokens = info["tokens5h"] as? NSNumber {
                tokens5h = tokens.int64Value
            } else {
                tokens5h = nil
            }
            modelName = (info["modelName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            models5h = parseModels(info["models5h"] as? String)
            let go = GoUsage(rolling: parseGoMeter(info["go5h"]), weekly: parseGoMeter(info["goWeekly"]),
                             monthly: parseGoMeter(info["goMonthly"]))
            goUsage = go.isEmpty ? nil : go
        }
        if provider == .antigravity {
            agyWeekly = parseAgyWeekly(info["agyWeekly"])
            modelName = (info["modelName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            chatTitle = (info["chatTitle"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        let now = Date().timeIntervalSince1970
        if let percent = info["used"] as? Double, (0...100).contains(percent),
           let reset = info["reset"] as? Double, reset.isFinite, reset > now, reset <= now + 604_800 {
            quotas = quotas.filter { $0.value.reset > Date() }
            quotas[key(provider, session)] = (percent, Date(timeIntervalSince1970: reset))
        }
        guard ["start", "tool", "done", "interrupted"].contains(phase) else { return }
        previewTask?.cancel()
        preview = nil
        let next = AIActivity(provider: provider, session: session, phase: phase,
                              tool: String((info["tool"] as? String ?? "").prefix(72)))
        if let current, current.provider != provider || current.session != session {
            pending.removeAll { $0.provider == provider && $0.session == session }
            if pending.count >= 12 { pending.removeFirst() }
            pending.append(next)
        } else {
            show(next)
        }
    }

    private func parseModels(_ text: String?) -> [OpenCodeModelUsage] {
        guard let text else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            if parts.count == 2, let tokens = Int64(parts[1]) {
                return OpenCodeModelUsage(model: String(parts[0]), tokens: tokens, breakdown: nil)
            }
            let numbers = parts.dropFirst().compactMap { Int64($0) }
            guard parts.count == 6, !parts[0].isEmpty, numbers.count == 5 else { return nil }
            let breakdown = OpenCodeBreakdown(input: numbers[0], output: numbers[1], cacheRead: numbers[2],
                                              reasoning: numbers[3], steps: numbers[4])
            return OpenCodeModelUsage(model: String(parts[0]), tokens: breakdown.input + breakdown.output, breakdown: breakdown)
        }
    }

    private func parseGoMeter(_ value: Any?) -> GoMeter? {
        guard let text = value as? String else { return nil }
        let parts = text.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3, let percent = Int(parts[0]), (0...100).contains(percent),
              let reset = Double(parts[1]), reset.isFinite, parts[2] == "ok" || parts[2] == "rate-limited" else { return nil }
        return GoMeter(percent: percent, reset: Date(timeIntervalSince1970: reset), rateLimited: parts[2] == "rate-limited")
    }

    private func parseAgyWeekly(_ value: Any?) -> (usedPercent: Int, reset: Date, disabled: Bool)? {
        guard let text = value as? String else { return nil }
        let parts = text.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3, let percent = Int(parts[0]), (0...100).contains(percent),
              let reset = Double(parts[1]), reset.isFinite, parts[2] == "0" || parts[2] == "1" else { return nil }
        return (usedPercent: percent, reset: Date(timeIntervalSince1970: reset), disabled: parts[2] == "1")
    }

    private func advance() {
        if pending.isEmpty { current = nil } else { show(pending.removeFirst()) }
    }

    private func show(_ activity: AIActivity) {
        timer?.cancel()
        current = activity
        timer = Task {
            try? await Task.sleep(for: .seconds(activity.phase == "done" ? 5 : 3.5))
            guard !Task.isCancelled else { return }
            advance()
        }
    }
}

struct AIActivityBanner: View {
    let activity: AIActivity
    let percent: Int?
    /// Reports whether the pointer rests on the quota column. The collapsed
    /// banner has to stay on screen for its tooltip, so the owner holds
    /// hover-open while this is true.
    var onQuotaHover: (Bool) -> Void = { _ in }
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var monitor = AIActivityMonitor.shared

    var body: some View {
        HStack(spacing: 10) {
            ActivityMascot(activity: activity, animate: settings.animateAIMascots)
                .id(activity.provider.rawValue + "/" + activity.session)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(activity.provider.name).font(.caption.bold())
                Text(activity.provider == .antigravity ? (monitor.chatTitle ?? activity.title) : activity.title).font(.caption2)
                    .foregroundStyle(activity.phase == "done" ? Color.green : Color.white.opacity(0.8))
                    .lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 4)
            if settings.showAIQuota {
                quotaColumn
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var quotaColumn: some View {
        if activity.provider == .opencode, let tokens = monitor.tokens5h {
            quotaText(compactTokens(tokens), caption: opencodeCaption,
                      help: opencodeHelp)
        } else if let remaining = percent.map({ 100 - $0 }) {
            percentQuotaView(remaining: remaining)
        } else {
            quotaText("—", caption: dashCaption, help: noDataHelp)
        }
    }

    private var percentCaption: String {
        if activity.provider == .antigravity, let model = monitor.modelName, !model.isEmpty {
            return model
        }
        return "คงเหลือ / 5 ชม."
    }

    private var dashCaption: String {
        if activity.provider == .antigravity, let model = monitor.modelName, !model.isEmpty {
            return model
        }
        return "5 ชม."
    }

    private func percentQuotaView(remaining: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("\(remaining)%").font(.caption.bold()).monospacedDigit()
            Text(percentCaption).font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 150, alignment: .trailing)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 52, height: 4)
                RoundedRectangle(cornerRadius: 2)
                    .fill(barColor(for: remaining))
                    .frame(width: 52 * CGFloat(min(max(remaining, 0), 100)) / 100.0, height: 4)
            }
            .frame(width: 52, height: 4)
        }
        .help(resetHelp)
        .onHover { onQuotaHover($0) }
        .onDisappear { onQuotaHover(false) }
    }

    private func barColor(for remaining: Int) -> Color {
        if remaining >= 50 { return .green }
        if remaining >= 20 { return .orange }
        return .red
    }

    private var opencodeCaption: String {
        guard let model = monitor.modelName else { return "tokens / 5 ชม." }
        let name = model.hasSuffix("-free") ? String(model.dropLast(5)) : model
        return "\(name) · 5 ชม."
    }

    private var opencodeHelp: String {
        var sections: [String] = []
        if monitor.models5h.isEmpty {
            sections.append("ประมาณการจากผลรวม input + output ของเซสชันที่อัปเดตในช่วง 5 ชั่วโมงที่ผ่านมา ในเครื่องนี้เท่านั้น ไม่ใช่โควตาจากผู้ให้บริการ")
        } else {
            let lines = monitor.models5h.map(opencodeModelLine)
            sections.append((["ใช้ไปใน 5 ชม. แยกตามโมเดล (input+output ไม่รวม cache ในยอดรวม):"] + lines).joined(separator: "\n"))
        }
        if let go = monitor.goUsage {
            sections.append(goSection(go))
        }
        return sections.joined(separator: "\n\n")
    }

    private func opencodeModelLine(_ usage: OpenCodeModelUsage) -> String {
        guard let b = usage.breakdown else { return "\(usage.model): \(compactTokens(usage.tokens))" }
        return "\(usage.model): in \(compactTokens(b.input)) · out \(compactTokens(b.output)) · cache \(compactTokens(b.cacheRead)) · reasoning \(compactTokens(b.reasoning)) · \(compactTokens(b.steps)) ครั้ง"
    }

    private func goSection(_ go: GoUsage) -> String {
        var lines = ["OpenCode Go (ใช้ร่วมทุกโมเดล):"]
        if let meter = go.rolling {
            lines.append("5 ชม.: \(goMeterState(meter)) · รีเซ็ตใน \(countdown(to: meter.reset))")
        }
        if let meter = go.weekly {
            lines.append("สัปดาห์: \(goMeterState(meter)) · รีเซ็ต \(meter.reset.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))")
        }
        if let meter = go.monthly {
            lines.append("เดือน: \(goMeterState(meter)) · รีเซ็ต \(meter.reset.formatted(.dateTime.day().month(.abbreviated).hour().minute()))")
        }
        return lines.joined(separator: "\n")
    }

    private func goMeterState(_ meter: GoMeter) -> String {
        meter.rateLimited ? "เต็มแล้ว" : "คงเหลือ \(100 - meter.percent)%"
    }

    private func quotaText(_ value: String, caption: String, help: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value).font(.caption.bold()).monospacedDigit()
            Text(caption).font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 150, alignment: .trailing)
        }
        .help(help)
        .onHover { onQuotaHover($0) }
        // The column can disappear under a resting pointer (banner timed out
        // or the notch expanded), which must not leave hover-open held.
        .onDisappear { onQuotaHover(false) }
    }

    private var resetHelp: String {
        guard let percent, let reset = monitor.quotaReset else { return "สัดส่วนโควตาที่เหลือในรอบ 5 ชั่วโมง" }
        var text = "ใช้ไปแล้ว \(percent)% · รีเซ็ตใน \(countdown(to: reset))"
        if activity.provider == .antigravity, let weekly = monitor.agyWeekly {
            let state = weekly.disabled ? "เต็มแล้ว" : "คงเหลือ \(100 - weekly.usedPercent)%"
            let date = weekly.reset.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
            text += "\nสัปดาห์: \(state) · รีเซ็ต \(date)"
        }
        return text
    }

    private var noDataHelp: String {
        switch activity.provider {
        case .claude, .codex: "เครื่องมือยังไม่ได้รายงานโควตา 5 ชั่วโมง"
        case .opencode:
            // The local database can be unavailable while the Go usage cache
            // is not; the fetched meters are still worth showing.
            "อ่านข้อมูล tokens จาก OpenCode ไม่ได้ (ไม่พบฐานข้อมูลหรือเข้าถึงไม่ได้)"
                + (monitor.goUsage.map { "\n\n" + goSection($0) } ?? "")
        case .gemini: "Gemini CLI ไม่รายงานโควตา 5 ชั่วโมง"
        case .antigravity: "Antigravity ไม่รายงานโควตา 5 ชั่วโมง"
        }
    }

    private func countdown(to reset: Date) -> String {
        let seconds = Int(min(max(reset.timeIntervalSinceNow, 0), 604_800))
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return hours > 0 ? "\(hours) ชม. \(minutes) นาที" : "\(minutes) นาที"
    }

    private func compactTokens(_ value: Int64) -> String {
        func scaled(_ amount: Double, _ unit: String) -> String {
            let rounded = amount < 10 ? (amount * 10).rounded() / 10 : amount.rounded()
            let number = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
            return number + unit
        }
        if value >= 1_000_000 { return scaled(Double(value) / 1_000_000, "M") }
        if value >= 1_000 { return scaled(Double(value) / 1_000, "K") }
        return value.formatted()
    }

}

private struct ActivityMascot: View {
    let activity: AIActivity
    let animate: Bool

    var body: some View {
        AIMascotView(
            provider: activity.provider,
            phase: AIMascotPhase(rawPhase: activity.phase),
            animate: animate
        )
        .frame(width: 32, height: 30)
    }
}
