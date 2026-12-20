import SwiftUI
import HappybarCore
import AppKit

private final class DownloadsViewState: ObservableObject {
    @Published var searchText: String = ""
    @Published var filter: DownloadFilter = .all
}

struct DownloadsView: View {
    @StateObject private var monitor = DownloadsMonitor.shared
    @StateObject private var screenshots = ScreenshotsMonitor.shared
    @StateObject private var state = DownloadsViewState()
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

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

    /// Screen recordings are video files, so they follow the Files side of
    /// the filter (shown for All/Files, hidden for Images) and the search text.
    private var filteredRecordings: [DownloadItem] {
        guard state.filter.includesFiles else { return [] }
        return screenshots.recentRecordings.filter {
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

    /// Screenshots empty title/subtitle. `filteredScreenshots` is also empty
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
                    .background(theme.isTerminal ? theme.border : Color.white.opacity(0.1))

                capturesPane
                    .frame(width: 252, alignment: .leading)
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
        .onAppear {
            monitor.startIfNeeded()
            // Always rescan on entry so a screenshot taken since the last
            // visit is reflected even if its watcher event was missed.
            screenshots.refresh()
        }
    }

    // MARK: - Search & filters (full width)

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.textMuted)
            TextField("Search downloads, screenshots, and recordings", text: $state.searchText)
                .textFieldStyle(.plain)
                .font(theme.font(size: 12))
                .foregroundStyle(theme.textPrimary)
            if !state.searchText.isEmpty {
                Button {
                    state.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.isTerminal ? theme.surface : Color.clear))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(theme.isTerminal ? theme.border : Color.white.opacity(0.08), lineWidth: 0.8)
        )
    }

    private var filterChips: some View {
        HStack(spacing: 6) {
            ForEach(DownloadFilter.allCases, id: \.self) { option in
                Button {
                    state.filter = option
                } label: {
                    Text(option.rawValue)
                        .font(theme.font(size: 10.5, weight: .medium))
                        .foregroundStyle(state.filter == option ? (theme.isTerminal ? theme.accentPrimary : .white) : theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(state.filter == option ? theme.accentPrimary.opacity(theme.isTerminal ? 0.22 : 0.35) : Color.clear)
                        )
                        .overlay(
                            Capsule().stroke(
                                state.filter == option && theme.isTerminal ? theme.accentPrimary.opacity(0.55) : Color.clear,
                                lineWidth: 0.8
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(state.filter == option ? .isSelected : [])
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

    // MARK: - Right: Captures (latest screenshots ⌘⇧3 + screen recordings ⌘⇧5)

    private var capturesPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Captures")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(filteredScreenshots.count + filteredRecordings.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.gray)
            }

            if let error = screenshots.lastError {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Recordings first (they are usually the newest captures):
                    // always shown for Files (they are the Files-side content
                    // here); for All only when there is at least one.
                    if state.filter == .files || !filteredRecordings.isEmpty {
                        recordingsSection
                    }

                    screenshotsSection
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func sectionHeader(title: String, count: Int) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
            Text("\(count)")
                .font(.system(size: 10.5))
                .foregroundStyle(.gray)
        }
    }

    private var screenshotsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title: "Screenshots", count: screenshots.recentScreenshots.count)

            if filteredScreenshots.isEmpty {
                if !state.filter.includesImages {
                    Text(screenshotsEmptyTitle + " — switch to All or Images")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.vertical, 4)
                } else {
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
                    .frame(maxWidth: .infinity, minHeight: 140, maxHeight: 170)
                    .accessibilityLabel(screenshotsEmptySubtitle.map { "\(screenshotsEmptyTitle). \($0)" } ?? screenshotsEmptyTitle)
                }
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    ForEach(filteredScreenshots) { item in
                        ScreenshotCardView(item: item) {
                            screenshots.refresh()
                        }
                    }
                }
            }
        }
    }

    private var recordingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title: "Screen Recordings", count: screenshots.recentRecordings.count)

            if filteredRecordings.isEmpty {
                Text(screenshots.recentRecordings.isEmpty
                     ? "No recordings yet — press ⌘⇧5 to record"
                     : "No matches")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(filteredRecordings) { item in
                        recordingRow(item)
                    }
                }
            }
        }
    }

    private func recordingRow(_ item: DownloadItem) -> some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                FileThumbnail(item: item, size: 56)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.white)
                    .background(Circle().fill(Color.black.opacity(0.45)))
                    .padding(3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(DownloadDateText.fileSize(item.size)) · \(DownloadDateText.string(from: item.modifiedDate))")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.clear))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
            Button("Add to Shelf") {
                ShelfStore.shared.add(urls: [item.url])
            }
            Divider()
            Button("Move to Trash", role: .destructive) {
                FileQuickActions.trashFile(at: item.url) {
                    screenshots.refresh()
                }
            }
        }
        .help("\(item.name) · \(DownloadDateText.string(from: item.modifiedDate))")
        .accessibilityLabel("\(item.name), \(DownloadDateText.string(from: item.modifiedDate))")
    }
}

enum FileQuickActions {
    @MainActor
    static func copyImage(at url: URL) -> Bool {
        guard let image = NSImage(contentsOf: url) else { return false }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([image])
        SettingsManager.shared.performHaptic(.generic)
        return true
    }

    @MainActor
    static func trashFile(at url: URL, completion: () -> Void) {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            SettingsManager.shared.performHaptic(.generic)
            completion()
        } catch {
            print("Failed to trash file: \(error)")
        }
    }
}

private final class ScreenshotCardState: ObservableObject {
    @Published var isHovered = false
    @Published var didCopy = false
}

private struct ScreenshotCardView: View {
    let item: DownloadItem
    let onTrashed: () -> Void
    @StateObject private var card = ScreenshotCardState()

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                FileThumbnail(item: item, size: 64)

                if card.isHovered || card.didCopy {
                    HStack(spacing: 3) {
                        Button {
                            if FileQuickActions.copyImage(at: item.url) {
                                card.didCopy = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                                    card.didCopy = false
                                }
                            }
                        } label: {
                            Image(systemName: card.didCopy ? "checkmark" : "doc.on.doc.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(card.didCopy ? .green : .white)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.black.opacity(0.75)))
                                .contentShape(Circle())
                        }
                        .buttonStyle(NotchPressButtonStyle())
                        .help("Copy Image")

                        Button {
                            FileQuickActions.trashFile(at: item.url, completion: onTrashed)
                        } label: {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.red.opacity(0.95))
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.black.opacity(0.75)))
                                .contentShape(Circle())
                        }
                        .buttonStyle(NotchPressButtonStyle())
                        .help("Move to Trash")
                    }
                    .padding(3)
                    .transition(.opacity)
                }
            }

            Text(item.name)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                card.isHovered = hovering
            }
        }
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
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(item.url.path, forType: .string)
            }
            Divider()
            Button("Move to Trash", role: .destructive) {
                FileQuickActions.trashFile(at: item.url, completion: onTrashed)
            }
        }
        .help("\(item.name) · \(DownloadDateText.string(from: item.modifiedDate))")
        .accessibilityLabel("\(item.name), \(DownloadDateText.string(from: item.modifiedDate))")
    }
}
