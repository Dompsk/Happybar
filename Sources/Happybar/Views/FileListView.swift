import SwiftUI
import HappybarCore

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
                                    Text(formatSize(item.size))
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
                            .onTapGesture { NSWorkspace.shared.open(item.url) }
                            .contextMenu {
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                }
                                Button("Copy Path") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(item.url.path, forType: .string)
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
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
