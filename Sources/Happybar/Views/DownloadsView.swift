import SwiftUI
import HappybarCore

private final class DownloadsViewState: ObservableObject {
    @Published var searchText: String = ""
    @Published var filter: DownloadFilter = .all
}

struct DownloadsView: View {
    @StateObject private var monitor = DownloadsMonitor.shared
    @StateObject private var screenshots = ScreenshotsMonitor.shared
    @StateObject private var state = DownloadsViewState()

    private var filteredImages: [DownloadItem] {
        DownloadFiltering.filteredImages(monitor.recentImages, filter: state.filter, searchText: state.searchText)
    }

    private var filteredFiles: [DownloadItem] {
        DownloadFiltering.filteredFiles(monitor.recentFiles, filter: state.filter, searchText: state.searchText)
    }

    /// Screenshots are images, so they follow the Images side of the filter
    /// (shown for All/Images, hidden for Files) and the search text.
    private var filteredScreenshots: [DownloadItem] {
        guard state.filter.includesImages else { return [] }
        return screenshots.recentScreenshots.filter {
            DownloadFiltering.matches($0, searchText: state.searchText)
        }
    }

    private var hasAnyDownloads: Bool {
        !monitor.recentImages.isEmpty || !monitor.recentFiles.isEmpty
    }

    private var hasDownloadMatches: Bool {
        !filteredImages.isEmpty || !filteredFiles.isEmpty
    }

    private var hasSearchText: Bool {
        !state.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Left-pane empty message: distinguish "search found nothing" from
    /// "this filter simply has no items" (and never show an empty quote).
    private var downloadsEmptyMessage: String {
        if hasSearchText {
            return "No matches for “\(state.searchText)”"
        }
        switch state.filter {
        case .images: return "No recent images"
        case .files: return "No recent files"
        case .all: return "No recent downloads"
        }
    }

    /// Right-pane empty title/subtitle. `filteredScreenshots` is also empty
    /// when the Files filter hides screenshots entirely — that must not be
    /// reported as "No matches" while the header still shows a count.
    private var screenshotsEmptyTitle: String {
        if !state.filter.includesImages {
            return "Hidden by filter"
        }
        return screenshots.recentScreenshots.isEmpty ? "No screenshots yet" : "No matches"
    }

    private var screenshotsEmptySubtitle: String? {
        if !state.filter.includesImages {
            return "Switch to All or Images to see screenshots"
        }
        if screenshots.recentScreenshots.isEmpty {
            return "Press ⌘⇧3 to capture"
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            searchField
            filterChips

            if let error = monitor.lastError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
            }

            HStack(alignment: .top, spacing: 14) {
                downloadsPane
                    .frame(maxWidth: .infinity, alignment: .leading)

                Divider()
                    .background(Color.white.opacity(0.1))

                screenshotsPane
                    .frame(width: 252, alignment: .leading)
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Search & filters (full width)

    private var searchField: some View {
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
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private var filterChips: some View {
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
                .accessibilityLabel("Filter: \(option.rawValue)")
            }
            Spacer()
        }
    }

    // MARK: - Left: Recent Downloads

    private var downloadsPane: some View {
        Group {
            if !hasAnyDownloads {
                Text("No recent downloads")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .padding(.vertical, 6)
            } else if !hasDownloadMatches {
                Text(downloadsEmptyMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
                    .padding(.vertical, 6)
            } else {
                VStack(alignment: .leading, spacing: 10) {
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

    // MARK: - Right: Latest screenshots (⌘⇧3)

    private var screenshotsPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Screenshots")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(screenshots.recentScreenshots.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
            }

            if let error = screenshots.lastError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
            }

            if filteredScreenshots.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 24))
                        .foregroundStyle(.white.opacity(0.35))
                    Text(screenshotsEmptyTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    if let subtitle = screenshotsEmptySubtitle {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.45))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(screenshotsEmptySubtitle.map { "\(screenshotsEmptyTitle). \($0)" } ?? screenshotsEmptyTitle)
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)
                        ],
                        spacing: 10
                    ) {
                        ForEach(filteredScreenshots) { item in
                            VStack(spacing: 4) {
                                FileThumbnail(item: item, size: 64)
                                Text(item.name)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity)
                            }
                            .contentShape(Rectangle())
                            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
                            .onTapGesture { NSWorkspace.shared.open(item.url) }
                            .contextMenu {
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                }
                                Button("Copy Path") {
                                    let pasteboard = NSPasteboard.general
                                    pasteboard.clearContents()
                                    pasteboard.setString(item.url.path, forType: .string)
                                }
                            }
                            .help("\(item.name) · \(DownloadDateText.string(from: item.modifiedDate))")
                            .accessibilityLabel("\(item.name), \(DownloadDateText.string(from: item.modifiedDate))")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}
