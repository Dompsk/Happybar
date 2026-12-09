# Happybar quality improvements — design

## Intent

Improve the reliability and everyday usability of Shelf, Files, and Clipboard without disturbing the existing YouTube, AirDrop, notch animation, or Mini Player behavior. Keep the project native, lightweight, and dependency-free.

## Goals

- Restore File Shelf items after relaunch and handle stale or temporarily unavailable file URLs safely.
- Make Recent Downloads easier to navigate with search and type filters.
- Give users clear control over Clipboard capture and deletion.
- Add automated checks for the state and filtering logic that is practical to test.

## Non-goals

- Import or port more boring.notch modules.
- Persist Clipboard contents, capture images/files from the clipboard, or collect clipboard data while tracking is paused.
- Change YouTube, AirDrop, keyboard shortcuts, or overall notch layout beyond controls needed for these improvements.
- Add third-party dependencies.

## Current state and constraints

- `ShelfManager` currently stores file URLs in memory only. Its items disappear when the app exits.
- `ClipboardManager` captures non-empty text, keeps at most 20 entries in memory, and checks the pasteboard once per second. It has no pause control.
- Files are already split into recent images and non-image downloads. Rows already support open, Reveal in Finder, Copy Path, and drag-out; search/filter is additive.
- `Package.swift` currently has one executable target and no test target.
- The app is a native SwiftUI/AppKit macOS app and should continue to build/install using `Scripts/install.sh`.
- The package and generated app bundle declare macOS 14.0 as the minimum. The install script assembles the app directly in `/Applications`; no App Sandbox entitlement or Mac App Store distribution setup was found. Use standard bookmarks without adding sandbox entitlements; bookmark creation or resolution failure must keep an unavailable record with its last known path.

## Approaches considered

1. **Incremental native changes (selected).** Add small persistence/filter/history components, retain existing UI and behavior, and test the pure logic. This limits risk to existing features and avoids new dependencies.
2. **Port more boring.notch modules.** Reuse more upstream code but adds coupling and migration work; not needed to solve these four concrete gaps.

## Design

### 1. Persistent File Shelf

- Store ordered Shelf records as JSON under `~/Library/Application Support/Happybar/Shelf/`.
- Each record has a stable ID and a standard bookmark for its file URL. Since the current app is not sandboxed, do not request security-scoped bookmark entitlements; retain the last known path as a fallback for unavailable items.
- Resolve bookmarks when displaying/opening/dragging items and refresh stale bookmark data. Keep resource access scoped to the operation when needed.
- Deduplicate by standardized resolved URL while preserving most-recently-added-first order.
- Do not silently discard unresolved records at launch: show them as unavailable and let the user remove them. This preserves items on temporarily disconnected volumes.
- Keep current add, remove, clear, open, and drag-out interactions.

### 2. Recent Downloads search and filters

- Add a compact search field and filter chips: `All`, `Images`, and `Files`.
- Search case-insensitively by filename and apply it to the existing recent-download sets (up to 10 images and 15 other files).
- Keep newest-first ordering and current open, drag, Reveal in Finder, and Copy Path actions.
- Show an explicit empty state for no downloads versus no search/filter matches.

### 3. Clipboard privacy controls

- Keep clipboard history text-only, in-memory, and limited to 20 entries; never write clipboard contents to disk.
- Add a visible Pause/Resume control and Clear action on the Clipboard page.
- Persist only the tracking-enabled preference, defaulting to enabled for existing users.
- When paused, stop the polling timer. On resume, reset the pasteboard change-count baseline and wait for a new copy rather than capturing the already-present clipboard value.
- Clear removes current entries immediately; an empty-state view confirms the result.

### 4. Tests and verification

- Add a small `HappybarCore` target for testable, UI-independent shelf persistence, download filtering, and clipboard-history logic; keep AppKit/SwiftUI views in the app target.
- Add a SwiftPM test target for JSON round-tripping/order and stale-record handling, search/filter matching, and clipboard deduplication/capacity/pause semantics.
- Verify `swift test`, `swift build`, and the existing install script. Manually smoke-test the three affected tabs and ensure YouTube, AirDrop, and Mini Player still launch and respond.

## Implementation order

1. Extract/add testable core logic and tests.
2. Implement Shelf persistence and unavailable/stale bookmark handling.
3. Add Files search and filters.
4. Add Clipboard pause/resume and clear controls.
5. Run tests/build, install the app, and smoke-test affected and neighboring features.

## Open implementation choices

- The builder may choose JSON schema details, test fixture layout, and exact compact control styling, provided the behavior above is preserved.
- No extra features or dependencies should be introduced without approval.
