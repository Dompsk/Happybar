import SwiftUI

enum AIProvider: String, CaseIterable {
    case claude, codex, opencode, gemini

    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .opencode: "OpenCode"
        case .gemini: "Gemini"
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
        case "read", "read_file", "read_many_files": "กำลังอ่านไฟล์"
        case "write", "edit", "write_file", "apply_patch", "replace": "กำลังแก้ไขไฟล์"
        case "grep", "glob", "search", "search_file_content": "กำลังค้นหาในโปรเจกต์"
        case "bash", "exec_command", "run_shell_command": "กำลังรันคำสั่ง"
        case "websearch", "webfetch", "web_search", "google_web_search": "กำลังค้นข้อมูลออนไลน์"
        case "exec": "กำลังเรียกใช้เครื่องมือ"
        default: tool.isEmpty ? "กำลังใช้เครื่องมือ" : "กำลังใช้ \(tool)"
        }
    }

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
    @Published private(set) var models5h: [(model: String, tokens: Int64)] = []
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

    private func parseModels(_ text: String?) -> [(model: String, tokens: Int64)] {
        guard let text else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1)
            guard parts.count == 2, let tokens = Int64(parts[1]) else { return nil }
            return (model: String(parts[0]), tokens: tokens)
        }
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
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var monitor = AIActivityMonitor.shared

    var body: some View {
        HStack(spacing: 10) {
            ActivityMascot(activity: activity, animate: settings.animateAIMascots)
                .id(activity.provider.rawValue + "/" + activity.session)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(activity.provider.name).font(.caption.bold())
                Text(activity.title).font(.caption2)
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
            quotaText("\(remaining)%", caption: "คงเหลือ / 5 ชม.", help: resetHelp)
        } else {
            quotaText("—", caption: "5 ชม.", help: noDataHelp)
        }
    }

    private var opencodeCaption: String {
        guard let model = monitor.modelName else { return "tokens / 5 ชม." }
        let name = model.hasSuffix("-free") ? String(model.dropLast(5)) : model
        return "\(name) · 5 ชม."
    }

    private var opencodeHelp: String {
        guard !monitor.models5h.isEmpty else {
            return "ประมาณการจากผลรวม input + output ของเซสชันที่อัปเดตในช่วง 5 ชั่วโมงที่ผ่านมา ในเครื่องนี้เท่านั้น ไม่ใช่โควตาจากผู้ให้บริการ"
        }
        let lines = monitor.models5h.map { "\($0.model): \(compactTokens($0.tokens))" }
        return (["ใช้ไปใน 5 ชม. แยกตามโมเดล (input+output ไม่รวม cache):"] + lines).joined(separator: "\n")
    }

    private func quotaText(_ value: String, caption: String, help: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value).font(.caption.bold()).monospacedDigit()
            Text(caption).font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 150, alignment: .trailing)
        }
        .help(help)
    }

    private var resetHelp: String {
        guard let percent, let reset = monitor.quotaReset else { return "สัดส่วนโควตาที่เหลือในรอบ 5 ชั่วโมง" }
        return "ใช้ไปแล้ว \(percent)% · รีเซ็ตใน \(countdown(to: reset))"
    }

    private var noDataHelp: String {
        switch activity.provider {
        case .claude, .codex: "เครื่องมือยังไม่ได้รายงานโควตา 5 ชั่วโมง"
        case .opencode: "อ่านข้อมูล tokens จาก OpenCode ไม่ได้ (ไม่พบฐานข้อมูลหรือเข้าถึงไม่ได้)"
        case .gemini: "Gemini CLI ไม่รายงานโควตา 5 ชั่วโมง"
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
