import SwiftUI
import HappybarCore

/// Shared formatter for download/screenshot timestamps (system locale,
/// e.g. "9 Dec 2026 at 14:32"). One static instance shared by all rows/views.
enum DownloadDateText {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    static func fileSize(_ bytes: Int64) -> String {
        let sizeFormatter = ByteCountFormatter()
        sizeFormatter.allowedUnits = [.useKB, .useMB, .useGB]
        sizeFormatter.countStyle = .file
        return sizeFormatter.string(fromByteCount: bytes)
    }
}

struct FileListView: View {
    let items: [DownloadItem]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Recent Downloads")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(items.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
            }
            if items.isEmpty {
                Text("No recent files")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(items) { item in
                            HStack(spacing: 10) {
                                FileThumbnail(item: item, size: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Text("\(formatSize(item.size)) · \(DownloadDateText.string(from: item.modifiedDate))")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.5))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .help("\(item.name) · \(DownloadDateText.string(from: item.modifiedDate))")
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.clear))
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
                            .onTapGesture { NSWorkspace.shared.open(item.url) }
                            .contextMenu {
                                Button("Add to Shelf") {
                                    ShelfStore.shared.add(urls: [item.url])
                                }
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                }
                                Button("Copy Path") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(item.url.path, forType: .string)
                                }
                                Divider()
                                Button("Move to Trash", role: .destructive) {
                                    FileQuickActions.trashFile(at: item.url) {
                                        DownloadsMonitor.shared.refresh()
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 240)
            }
        }
    }

    private func formatSize(_ bytes: Int64) -> String {
        DownloadDateText.fileSize(bytes)
    }
}
