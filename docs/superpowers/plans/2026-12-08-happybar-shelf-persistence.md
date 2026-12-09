# Happybar Shelf Persistence Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Keep Shelf entries across relaunches and safely represent files that cannot currently be resolved.

**Architecture:** Add a small Foundation-only `HappybarCore` target with Codable Shelf records, bookmark resolution, and an atomic JSON store. Keep `ShelfManager` and UI in the existing app target; map persisted records into display items and preserve unresolved records.

**Tech Stack:** Swift 6, Swift Package Manager, Foundation, SwiftUI/AppKit, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-08-happybar-quality-improvements-design.md`

## Global Constraints

- Minimum supported version: macOS 14.0.
- Do not add third-party dependencies or App Sandbox entitlements.
- Preserve current YouTube, AirDrop, keyboard shortcut, notch, and Mini Player behavior.
- Clipboard data remains memory-only.
- Build and install with `Scripts/install.sh`.

## Review Focus

- Missing store file: load an empty Shelf and save creates the parent directory (Task 1 tests).
- Malformed bookmark with a valid last path: resolve by path if the file still exists (Task 2 tests).
- Missing/offline file: retain the record and expose it as unavailable instead of deleting it (Task 2 tests).
- Duplicate path through relative path spelling: deduplicate by standardized resolved URL (Task 1 and Task 3 tests).
- Corrupt JSON: preserve the old data in a recoverable backup before starting an empty Shelf (Task 1 tests).

---

### Task 1: Create testable Shelf persistence core

**Files:**
- Modify: `Package.swift`
- Create: `Sources/HappybarCore/ShelfRecord.swift`
- Create: `Sources/HappybarCore/ShelfPersistenceStore.swift`
- Create: `Tests/HappybarCoreTests/ShelfPersistenceStoreTests.swift`

**Interfaces:**
- Produces `public struct ShelfRecord: Codable, Equatable, Identifiable, Sendable` with `id: UUID`, `name: String`, `lastKnownPath: String`, and `bookmarkData: Data?`.
- Produces `ShelfRecord.mostRecentUnique(_ records: [ShelfRecord]) -> [ShelfRecord]`, a public static method preserving input order and keeping the first record for each standardized `lastKnownPath`.
- Produces `public struct ShelfPersistenceStore` with `init(fileURL: URL)`, `load() throws -> [ShelfRecord]`, and `save(_ records: [ShelfRecord]) throws`.
- Package targets: `HappybarCore`, app executable depending on it, and `HappybarCoreTests` depending on it.

- [ ] **Step 1: Add failing core tests** named `testMissingStoreLoadsEmpty`, `testSaveLoadPreservesOrderAndFields`, `testCorruptStoreIsBackedUpBeforeReturningEmpty`, and `testMostRecentUniqueKeepsFirstStandardizedPath`; assert the missing file returns `[]`, round-trip equality preserves order and every field, corrupt data is retained as a backup, and duplicate standardized paths keep only their first record.
- [ ] **Step 2: Run `swift test --filter ShelfPersistenceStoreTests`** and confirm the tests fail because the core target/store are not implemented.
- [ ] **Step 3: Add the core and test targets and implement the records/store** using versioned JSON and atomic writes. If decoding fails, move the corrupt file to a timestamped sibling backup before returning an empty list.
- [ ] **Step 4: Run `swift test --filter ShelfPersistenceStoreTests`** and confirm all store tests pass.

### Task 2: Implement standard bookmark resolution

**Files:**
- Create: `Sources/HappybarCore/ShelfBookmarkResolver.swift`
- Create: `Tests/HappybarCoreTests/ShelfBookmarkResolverTests.swift`
- Modify: `Sources/HappybarCore/ShelfRecord.swift`

**Interfaces:**
- Produces `public struct ShelfBookmarkResolution: Sendable` with `url: URL?` and `refreshedBookmarkData: Data?`.
- Produces `public enum ShelfBookmarkResolver` with `static func makeRecord(for url: URL, id: UUID = UUID()) -> ShelfRecord` and `static func resolve(_ record: ShelfRecord) -> ShelfBookmarkResolution`.

- [ ] **Step 1: Add failing resolver tests** in `Tests/HappybarCoreTests/ShelfBookmarkResolverTests.swift`, named `testValidBookmarkResolves`, `testMalformedBookmarkFallsBackToExistingPath`, and `testMissingBookmarkAndPathRemainsUnavailable`; assert the first returns the file URL, the second returns the existing fallback URL, and the third returns `url == nil` while the input record remains intact.
- [ ] **Step 2: Run `swift test --filter ShelfBookmarkResolverTests`** and confirm the resolver tests fail before implementation.
- [ ] **Step 3: Implement standard (non-security-scoped) bookmark creation and resolution**; refresh stale bookmark data when Foundation reports it stale; retain name/path when resolution fails.
- [ ] **Step 4: Run `swift test --filter ShelfBookmarkResolverTests`** and confirm the tests pass.

### Task 3: Connect persisted records to Shelf UI

**Files:**
- Modify: `Sources/Happybar/Services/ShelfManager.swift`
- Modify: `Sources/Happybar/Views/ShelfView.swift`
- Test: `Tests/HappybarCoreTests/ShelfPersistenceStoreTests.swift`

**Interfaces:**
- `ShelfManager.items` remains the UI-facing list; each item has a stable persisted ID, name, optional resolved URL, and availability state.
- `ShelfManager` loads records at startup and persists add/remove/clear mutations through `ShelfPersistenceStore`.

- [ ] **Step 1: Add failing persistence-flow test** `testShelfReloadPreservesMostRecentFirstOrder`; save records, reload them, prepend a newer record, and assert order/deduplication using `ShelfRecord.mostRecentUnique(_:)`.
- [ ] **Step 2: Run `swift test --filter testShelfReloadPreservesMostRecentFirstOrder`** and confirm it fails before the integration is wired.
- [ ] **Step 3: Wire `ShelfManager` to `~/Library/Application Support/Happybar/Shelf/items.json`**, refresh stale bookmarks, preserve unavailable records, and deduplicate by standardized resolved path. Update `ShelfView` to show unavailable items and disable open/drag actions for them while retaining remove/clear actions.
- [ ] **Step 4: Run `swift test`, `swift build`, then `bash Scripts/install.sh`; reopen `/Applications/Happybar.app` and smoke-test add, relaunch/restore, remove, clear, and unavailable-item behavior.**
