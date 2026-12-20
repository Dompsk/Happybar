import SwiftUI

private enum ClipboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case images = "Images"

    var id: String { rawValue }
}

private final class ClipboardUIState: ObservableObject {
    @Published var copiedId: UUID?
    @Published var searchText: String = ""
    @Published var filter: ClipboardFilter = .all
}

struct ClipboardView: View {
    @StateObject private var clipboard = ClipboardManager.shared
    @StateObject private var ui = ClipboardUIState()
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    private var filteredEntries: [ClipboardEntry] {
        let query = ui.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return clipboard.entries.filter { entry in
            switch ui.filter {
            case .all: break
            case .pinned: if !entry.isPinned { return false }
            case .images: if !entry.isImage { return false }
            }
            if query.isEmpty { return true }
            if let text = entry.textValue {
                return text.lowercased().contains(query)
            }
            return "image screenshot photo".contains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: search bar + filter pills + clear
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textMuted)
                    TextField("Search clipboard…", text: $ui.searchText)
                        .textFieldStyle(.plain)
                        .font(theme.font(size: 11))
                        .foregroundStyle(theme.textPrimary)
                    if !ui.searchText.isEmpty {
                        Button {
                            ui.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(theme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.isTerminal ? theme.surface : Color.white.opacity(0.08)))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(theme.isTerminal ? theme.border : Color.clear, lineWidth: 0.8)
                )
                .frame(maxWidth: 220)

                HStack(spacing: 3) {
                    ForEach(ClipboardFilter.allCases) { f in
                        Button {
                            ui.filter = f
                        } label: {
                            Text(f.rawValue)
                                .font(theme.font(size: 10, weight: ui.filter == f ? .semibold : .medium))
                                .foregroundStyle(ui.filter == f ? (theme.isTerminal ? theme.accentPrimary : .white) : theme.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule().fill(ui.filter == f ? (theme.isTerminal ? theme.accentPrimary.opacity(0.20) : Color.white.opacity(0.16)) : Color.clear)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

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

            if filteredEntries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: ui.filter == .images ? "photo.on.rectangle" : "doc.on.clipboard")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.35))
                    Text(ui.searchText.isEmpty ? "No clipboard items yet" : "No matching items")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(filteredEntries) { entry in
                            clipboardRow(entry)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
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
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture {
            clipboard.copy(entry)
            ui.copiedId = entry.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if ui.copiedId == entry.id {
                    ui.copiedId = nil
                }
            }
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
