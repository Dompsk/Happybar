# Happybar Downloads Search and Filters Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Help users quickly find a recent download while retaining current ordering and file actions.

**Architecture:** Put filename/category matching in the existing `HappybarCore` module and test it independently. Add a focused Files page view that filters the existing image and non-image lists before rendering the current strip/list components.

**Tech Stack:** Swift 6, Swift Package Manager, Foundation, SwiftUI, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-08-happybar-quality-improvements-design.md`

## Global Constraints

- Minimum supported version: macOS 14.0.
- Do not add third-party dependencies or App Sandbox entitlements.
- Keep current download scan limits: up to 10 images and 15 non-image files, newest first.
- Preserve open, drag, Reveal in Finder, and Copy Path actions.
- Build and install with `Scripts/install.sh`.

## Review Focus

- Empty query: retain every item matching the selected category (Task 1 tests).
- Mixed-case query and Unicode filename: match case-insensitively without changing the displayed name (Task 1 tests).
- Filter transition to zero results: show a no-matches state distinct from no downloads (Task 2 smoke test).
- Image/file boundary: image files appear only in Images/All and non-images only in Files/All (Task 1 tests).
- Existing item actions after filtering: filtered items remain draggable/openable and retain context actions (Task 2 smoke test).

---

### Task 1: Add pure download filtering and tests

**Files:**
- Create: `Sources/HappybarCore/DownloadFilter.swift`
- Create: `Tests/HappybarCoreTests/DownloadFilterTests.swift`

**Interfaces:**
- Produces `public enum DownloadKindFilter: String, CaseIterable, Sendable` with `.all`, `.images`, and `.files`.
- Produces `public enum DownloadFilter` with `static func matches(name: String, isImage: Bool, query: String, kind: DownloadKindFilter) -> Bool`.

- [ ] **Step 1: Write failing tests** named `testAllMatchesBothKinds`, `testKindFiltersExcludeOtherKind`, `testEmptyQueryMatchesCategory`, `testSearchIsCaseInsensitive`, `testUnicodeFilenameSearch`, and `testNonmatchingQueryReturnsFalse`; assert each exact matching/non-matching result.
- [ ] **Step 2: Run `swift test --filter DownloadFilterTests`** and confirm tests fail before implementation.
- [ ] **Step 3: Implement matching** with whitespace-trimmed, case-insensitive filename search and image/category matching; do not mutate or sort the input.
- [ ] **Step 4: Run `swift test --filter DownloadFilterTests`** and confirm tests pass.

### Task 2: Add the Files page search and filter controls

**Files:**
- Create: `Sources/Happybar/Views/FilesView.swift`
- Modify: `Sources/Happybar/Views/ContentView.swift`
- Use: `Sources/Happybar/Views/ImageStrip.swift`
- Use: `Sources/Happybar/Views/FileListView.swift`

**Interfaces:**
- `FilesView` receives `images: [DownloadItem]` and `files: [DownloadItem]`; it owns query and selected filter state and delegates matching to `DownloadFilter`.
- `ContentView` replaces the inline Files `VStack` with `FilesView(images: monitor.recentImages, files: monitor.recentFiles)`.

- [ ] **Step 1: Build the page with an empty query and `.all` filter** and confirm it presents the existing image strip and file list unchanged.
- [ ] **Step 2: Add a compact search field and All / Images / Files chips**; filter both arrays before passing them to existing views.
- [ ] **Step 3: Add explicit empty states**: distinguish no recent downloads from a search/category with no matches; preserve current open/drag/context-menu behavior.
- [ ] **Step 4: Run `swift test`, `swift build`, then `bash Scripts/install.sh`; reopen the app and smoke-test all filters, search, empty states, drag-out, open, Reveal in Finder, and Copy Path.**
