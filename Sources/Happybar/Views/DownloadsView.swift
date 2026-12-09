import SwiftUI
import HappybarCore

private final class DownloadsViewState: ObservableObject {
    @Published var searchText: String = ""
    @Published var filter: DownloadFilter = .all
}

struct DownloadsView: View {
    @StateObject private var monitor = DownloadsMonitor.shared
    @StateObject private var state = DownloadsViewState()

    private var filteredImages: [DownloadItem] {
        DownloadFiltering.filteredImages(monitor.recentImages, filter: state.filter, searchText: state.searchText)
    }

    private var filteredFiles: [DownloadItem] {
        DownloadFiltering.filteredFiles(monitor.recentFiles, filter: state.filter, searchText: state.searchText)
    }

    private var hasAnyDownloads: Bool {
        !monitor.recentImages.isEmpty || !monitor.recentFiles.isEmpty
    }

    private var hasMatches: Bool {
        !filteredImages.isEmpty || !filteredFiles.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.5))
                TextField("Search downloads", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .foregroundStyle(.white)
                if !state.searchText.isEmpty {
                    Button {
                        state.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))

            HStack(spacing: 6) {
                ForEach(DownloadFilter.allCases, id: \.self) { option in
                    Button {
                        state.filter = option
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(state.filter == option ? .white : .white.opacity(0.65))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(state.filter == option ? Color.blue.opacity(0.35) : Color.white.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            if let error = monitor.lastError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
            }

            if !hasAnyDownloads {
                Text("No recent downloads")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .padding(.vertical, 6)
            } else if !hasMatches {
                Text("No matches for “\(state.searchText)”")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .padding(.vertical, 6)
            } else {
                if state.filter.includesImages && !filteredImages.isEmpty {
                    ImageStrip(items: filteredImages)
                }
                if state.filter == .all && !filteredImages.isEmpty && !filteredFiles.isEmpty {
                    Divider().background(Color.white.opacity(0.1))
                }
                if state.filter.includesFiles && !filteredFiles.isEmpty {
                    FileListView(items: filteredFiles)
                }
            }
        }
    }
}