import AppKit
import SwiftUI

struct AISettingsSection: View {
    @ObservedObject var settings: SettingsManager
    @ObservedObject private var store = AIActivityHistoryStore.shared

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard(title: "Notifications") {
                Toggle(isOn: $settings.aiActivityEnabled) {
                    Text("Show AI activity in the notch").frame(maxWidth: .infinity, alignment: .leading)
                }
                Toggle(isOn: $settings.claudeDesktopActivityEnabled) {
                    Text("Claude desktop app activity").frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: settings.claudeDesktopActivityEnabled) { _, newValue in
                    ClaudeDesktopMonitor.shared.setEnabled(newValue)
                }
                Divider()
                Toggle(isOn: $settings.animateAIMascots) {
                    Text("Animate mascots").frame(maxWidth: .infinity, alignment: .leading)
                }
                    .disabled(!settings.aiActivityEnabled)
                Toggle(isOn: $settings.showAIQuota) {
                    Text("Show five-hour quota").frame(maxWidth: .infinity, alignment: .leading)
                }
                    .disabled(!settings.aiActivityEnabled)
                Divider()
                Picker("Five-hour quota alert", selection: $settings.quotaAlertThreshold) {
                    Text("Off").tag(0)
                    ForEach([10, 20, 30], id: \.self) { Text("\($0)% remaining").tag($0) }
                }
                .onChange(of: settings.quotaAlertThreshold) { _, threshold in
                    if threshold > 0 { QuotaAlerts.requestPermission() }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Banner style")
                            .font(.system(size: 13, weight: .medium))
                        Text("Compact drops neatly below the notch; Slim stays inline with the menu bar.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Banner style", selection: $settings.aiBannerStyle) {
                        ForEach(AIBannerStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 140)
                }
                .disabled(!settings.aiActivityEnabled)
            }

            SettingsCard(title: "Agents") {
                ForEach(AIProvider.allCases, id: \.self) { provider in
                    HStack {
                        Text(provider.name)
                        Spacer()
                        Button("Preview") { AIActivityMonitor.shared.playPreview(provider) }
                            .controlSize(.small)
                            .disabled(!settings.showsAIProvider(provider))
                            .accessibilityLabel("Preview \(provider.name) activity")
                        Toggle("Show \(provider.name)", isOn: Binding(
                            get: { settings.showsAIProvider(provider) },
                            set: { settings.setAIProvider(provider, visible: $0) }
                        ))
                        .labelsHidden()
                    }
                }
            }
            .disabled(!settings.aiActivityEnabled)

            SettingsCard(title: "Session History") {
                ToggleRow(title: "Record activity", subtitle: "Keep up to 50 events until Happybar quits",
                          isOn: $settings.recordAIActivityHistory)
                let records = store.history.records()
                if records.isEmpty {
                    Text("No activity recorded").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Button("Clear History", role: .destructive) { store.clear() }
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(records) { record in
                            HStack {
                                Text(AIProvider(rawValue: record.provider)?.name ?? record.provider)
                                    .font(.subheadline.weight(.semibold))
                                Text(record.summary)
                                    .font(.subheadline)
                                Spacer()
                                Text(record.timestamp, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .toggleStyle(.switch)
    }
}
