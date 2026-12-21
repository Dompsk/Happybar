import Combine
import HappybarCore

@MainActor
final class AIActivityHistoryStore: ObservableObject {
    static let shared = AIActivityHistoryStore()
    @Published private(set) var history = AIActivityHistory()

    func record(_ activity: AIActivity) {
        guard SettingsManager.shared.recordAIActivityHistory else { return }
        var updated = history
        if updated.append(AIActivityRecord(provider: activity.provider.rawValue, session: activity.session,
                                           phase: activity.phase, tool: activity.tool, summary: activity.title)) {
            history = updated
        }
    }

    func clear() { history.clear() }
}
