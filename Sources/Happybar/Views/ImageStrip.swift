import SwiftUI
import HappybarCore

struct ImageStrip: View {
    let items: [DownloadItem]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Recent Images")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(items.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
            }
            if items.isEmpty {
                Text("No recent images")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items) { item in
                            VStack(spacing: 5) {
                                FileThumbnail(item: item, size: 54)
                                Text(item.name)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(width: 62)
                                Text(DownloadDateText.string(from: item.modifiedDate))
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(.white.opacity(0.4))
                                    .lineLimit(1)
                                    .frame(width: 62)
                                    .help("\(item.name) · \(DownloadDateText.string(from: item.modifiedDate))")
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 4)
                            .contentShape(Rectangle())
                            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
                            .onTapGesture { NSWorkspace.shared.open(item.url) }
                            .contextMenu {
                                Button("Copy Image") {
                                    _ = FileQuickActions.copyImage(at: item.url)
                                }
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
                    .padding(.horizontal, 4)
                }
            }
        }
    }
}
