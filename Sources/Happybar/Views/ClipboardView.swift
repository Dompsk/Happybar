import HappybarCore
import SwiftUI

extension Notification.Name {
    static let clipboardFind = Self("HappybarClipboardFind")
    static let clipboardEscape = Self("HappybarClipboardEscape")
}

private final class ClipboardUIState: ObservableObject {
    @Published var copiedId: UUID?
    @Published var selectedID: UUID?
    @Published var searchText: String = ""
    @Published var filter: ClipboardFilter = .all
}

struct ClipboardView: View {
    @StateObject private var clipboard = ClipboardManager.shared
    @StateObject private var ui = ClipboardUIState()
    @FocusState private var searchFocused: Bool
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    private var filteredEntries: [ClipboardEntry] {
        ui.filter.search(clipboard.entries, query: ui.searchText, text: \.textValue,
                         isPinned: \.isPinned, isImage: \.isImage)
    }

    var body: some View {
        let results = filteredEntries
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                NotchSearchField(placeholder: "Search clipboard…", text: $ui.searchText, theme: theme, focus: $searchFocused)
                    .frame(maxWidth: 220)
                    .onKeyPress(.upArrow) { moveSelection(in: results, by: -1) }
                    .onKeyPress(.downArrow) { moveSelection(in: results, by: 1) }
                    .onSubmit {
                        if let entry = results.first(where: { $0.id == ui.selectedID }) ?? results.first {
                            copy(entry)
                        }
                    }

                HStack(spacing: 3) {
                    ForEach(ClipboardFilter.allCases) { filter in
                        NotchFilterChip(title: filter.rawValue, selected: ui.filter == filter, theme: theme) {
                            ui.filter = filter
                        }
                    }
                }

                Spacer(minLength: 2)

                if !ui.searchText.isEmpty {
                    Text("\(results.count) / \(clipboard.entries.count)")
                        .font(theme.font(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .monospacedDigit()
                        .fixedSize()
                        .accessibilityLabel("\(results.count) clipboard results")
                }

                if clipboard.entries.contains(where: { !$0.isPinned }) {
                    Button {
                        clipboard.clearUnpinned()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .help("Clear unpinned items")
                }
            }

            if results.isEmpty {
                NotchEmptyState(
                    title: ui.searchText.isEmpty && clipboard.entries.isEmpty ? "No clipboard items yet" : "No matching items",
                    icon: ui.filter == .images ? "photo.on.rectangle" : "doc.on.clipboard", theme: theme
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(results) { entry in
                                clipboardRow(entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onChange(of: ui.selectedID) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
        }
        .onChange(of: results.map(\.id)) { _, _ in ui.selectedID = nil }
        .onReceive(NotificationCenter.default.publisher(for: .clipboardFind)) { _ in
            searchFocused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .clipboardEscape)) { _ in
            if !ui.searchText.isEmpty || searchFocused {
                ui.searchText = ""
                searchFocused = false
                ui.selectedID = nil
            } else {
                AppState.shared.close(force: true, haptic: true)
            }
        }
    }

    private func moveSelection(in results: [ClipboardEntry], by offset: Int) -> KeyPress.Result {
        guard searchFocused, !results.isEmpty else { return .ignored }
        let current = results.firstIndex { $0.id == ui.selectedID } ?? (offset > 0 ? -1 : results.count)
        let next = min(results.count - 1, max(0, current + offset))
        ui.selectedID = results[next].id
        return .handled
    }

    @ViewBuilder
    private func clipboardRow(_ entry: ClipboardEntry) -> some View {
        let isCopied = ui.copiedId == entry.id
        HStack(spacing: 10) {
            if let thumb = entry.thumbnail {
                Image(nsImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 34, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
                    )
            } else {
                Image(systemName: isCopied ? "checkmark.circle.fill" : (entry.isPinned ? "pin.fill" : "doc.on.doc"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(isCopied ? (theme.isTerminal ? theme.accentSecondary : .green) : (entry.isPinned ? (theme.isTerminal ? theme.accentTertiary : .orange) : theme.textMuted))
                    .frame(width: 18)
            }

            if let text = entry.textValue {
                Text(text.replacingOccurrences(of: "\n", with: " "))
                    .font(theme.font(size: 11.5))
                    .foregroundStyle(theme.textPrimary.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                HStack(spacing: 5) {
                    Text(isCopied ? "Copied image!" : "Image")
                        .font(theme.font(size: 11.5, weight: .medium))
                        .foregroundStyle(isCopied ? (theme.isTerminal ? theme.accentSecondary : .green) : theme.textPrimary.opacity(0.9))
                    if let thumb = entry.thumbnail {
                        Text("\(Int(thumb.size.width))×\(Int(thumb.size.height))")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(theme.textMuted)
                    }
                }
            }

            Spacer(minLength: 6)

            Text(timeAgo(entry.date))
                .font(theme.font(size: 9.5))
                .foregroundStyle(theme.textMuted)

            // Pin / Unpin button
            Button {
                clipboard.togglePin(entry)
            } label: {
                Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10))
                    .foregroundStyle(entry.isPinned ? (theme.isTerminal ? theme.accentTertiary : .orange) : theme.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(entry.isPinned ? "Unpin" : "Pin snippet")

            // Remove button
            Button {
                clipboard.remove(entry)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 18, height: 18)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(theme.isTerminal
                    ? (isCopied ? theme.accentSecondary.opacity(0.16) : (entry.isPinned ? theme.surfaceElevated : theme.surface))
                    : Color.white.opacity(isCopied ? 0.14 : (entry.isPinned ? 0.08 : 0.05)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(theme.isTerminal ? (entry.isPinned ? theme.accentTertiary.opacity(0.35) : theme.border) : Color.clear, lineWidth: 0.7)
        )
        .overlay {
            if ui.selectedID == entry.id {
                RoundedRectangle(cornerRadius: NotchTabLayout.rowRadius)
                    .strokeBorder(theme.accentPrimary)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: NotchTabLayout.rowRadius))
        .onTapGesture { copy(entry) }
    }

    private func copy(_ entry: ClipboardEntry) {
        clipboard.copy(entry)
        ui.copiedId = entry.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if ui.copiedId == entry.id { ui.copiedId = nil }
        }
    }

    private func timeAgo(_ date: Date) -> String {
        let secs = Int(Date().timeIntervalSince(date))
        if secs < 60 { return "now" }
        let mins = secs / 60
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h"
    }
}
