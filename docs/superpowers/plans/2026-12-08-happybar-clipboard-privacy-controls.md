# Happybar Clipboard Privacy Controls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Let users pause clipboard capture and clear current history while keeping clipboard contents memory-only.

**Architecture:** Extract history ordering/deduplication/capacity into `HappybarCore` and cover it with tests. Keep pasteboard polling and persisted tracking preference in the app manager/settings; stop the timer while paused and reset its change-count baseline on resume.

**Tech Stack:** Swift 6, Swift Package Manager, Foundation, AppKit, SwiftUI, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-08-happybar-quality-improvements-design.md`

## Global Constraints

- Minimum supported version: macOS 14.0.
- Do not add third-party dependencies or App Sandbox entitlements.
- Clipboard contents stay text-only, in-memory, and limited to 20 entries.
- Persist only whether tracking is enabled; never persist clipboard text.
- Build and install with `Scripts/install.sh`.

## Review Focus

- Paused capture receives a pasteboard change: history remains unchanged and polling stays stopped (Task 2 test/smoke test).
- Resume while clipboard already contains text: do not capture until the next pasteboard change (Task 2 test).
- Repeated text: move the existing entry to newest position without duplicating it (Task 1 test).
- More than 20 distinct copies: retain only the 20 newest (Task 1 test).
- Clear while tracking is enabled: clear the list without disabling tracking; next copy is captured normally (Task 2 test/smoke test).

---

### Task 1: Extract clipboard history logic into core

**Files:**
- Create: `Sources/HappybarCore/ClipboardHistory.swift`
- Create: `Tests/HappybarCoreTests/ClipboardHistoryTests.swift`
- Modify: `Sources/Happybar/Services/ClipboardManager.swift`

**Interfaces:**
- Produces `public struct ClipboardEntry: Identifiable, Hashable, Sendable` with stable `id`, `text`, and `date`.
- Produces `public struct ClipboardHistory: Sendable` with `static let capacity = 20`, `entries`, `mutating func record(_ text: String, at date: Date, enabled: Bool) -> Bool`, `mutating func remove(_ entry: ClipboardEntry)`, and `mutating func clear()`.
- Produces `public struct ClipboardCaptureGate: Sendable` with `init(enabled: Bool, baselineChangeCount: Int)`, `mutating func setEnabled(_ enabled: Bool, currentChangeCount: Int)`, and `mutating func observe(changeCount: Int) -> Bool`.

- [ ] **Step 1: Write failing tests** named `testBlankTextIsIgnored`, `testDuplicateMovesToNewestWithoutDuplicating`, `testHistoryKeepsOnlyTwentyNewestEntries`, `testDisabledCaptureDoesNotRecord`, `testRemoveEntry`, and `testClearEmptiesHistory`; assert entry count, order, and contents.
- [ ] **Step 2: Run `swift test --filter ClipboardHistoryTests`** and confirm tests fail before implementation.
- [ ] **Step 3: Implement the value-type history**; keep all contents in memory and return whether a record was added/updated.
- [ ] **Step 4: Connect `ClipboardManager` to the core history** while preserving its published `entries` interface and copy-to-pasteboard behavior.
- [ ] **Step 5: Run `swift test --filter ClipboardHistoryTests`** and confirm tests pass.

### Task 2: Add pause/resume preference and timer lifecycle

**Files:**
- Modify: `Sources/Happybar/Services/SettingsManager.swift`
- Modify: `Sources/Happybar/Services/ClipboardManager.swift`
- Test: `Tests/HappybarCoreTests/ClipboardHistoryTests.swift`

**Interfaces:**
- Add `@AppStorage("clipboardTrackingEnabled") var clipboardTrackingEnabled: Bool = true` to `SettingsManager`.
- Add `ClipboardManager.setTrackingEnabled(_ enabled: Bool)`; expose read-only tracking state to the view.
- On pause, invalidate and nil the timer. On resume, set `lastChangeCount = NSPasteboard.general.changeCount` and start the timer without capturing the existing clipboard value.

- [ ] **Step 1: Add a failing gate test** named `testResumeWaitsForNextPasteboardChange`; assert a paused gate ignores change-count changes, enabling resets the baseline, the unchanged baseline is ignored, and only the next increment is accepted.
- [ ] **Step 2: Run `swift test --filter ClipboardHistoryTests`** and verify it fails before the integration change.
- [ ] **Step 3: Implement persisted preference and timer start/stop lifecycle** using `ClipboardCaptureGate`; when tracking is disabled at launch, do not start a timer or capture the current pasteboard. On resume, reset the gate baseline and restart polling without reading/capturing the current value.
- [ ] **Step 4: Run the focused test** and verify pause/resume semantics pass.

### Task 3: Add Clipboard page controls

**Files:**
- Modify: `Sources/Happybar/Views/ClipboardView.swift`

**Interfaces:**
- The page reads `ClipboardManager` tracking state and calls `setTrackingEnabled(_:)`, `clear()`, and existing `copy(_:)`.

- [ ] **Step 1: Add a Pause/Resume control and visible tracking status** in the header; keep Clear visible when entries exist.
- [ ] **Step 2: Add a paused empty state** that explains capture is paused, distinct from the existing no-copied-text state.
- [ ] **Step 3: Verify Clear leaves tracking state unchanged and a later copy is captured.**
- [ ] **Step 4: Run `swift test`, `swift build`, then `bash Scripts/install.sh`; reopen the app and smoke-test first launch, pause, resume, clear, app restart while paused, and confirm clipboard contents are not written to disk.**
