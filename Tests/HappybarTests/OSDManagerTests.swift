import Testing
@testable import Happybar

@Test @MainActor
func osdReplacesQueuedDismissalAndClearsLatestEvent() async throws {
    let osd = OSDManager(isEnabled: { true })
    defer { osd.dismiss() }
    osd.show(.keepAwake(active: true))
    #expect(osd.event == .keepAwake(active: true))
    try await Task.sleep(for: .milliseconds(1000))

    let latest = OSDEvent.timerFinished(label: "Focus")
    osd.show(latest)
    try await Task.sleep(for: .milliseconds(900))
    #expect(osd.event == latest)

    try await Task.sleep(for: .milliseconds(1000))
    #expect(osd.event == nil)

    let disabled = OSDManager(isEnabled: { false })
    disabled.show(latest)
    #expect(disabled.event == nil)
}
