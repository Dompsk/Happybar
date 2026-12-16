# Claude Desktop Activity (File-Watch) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show coarse Claude activity in the banner while the Claude desktop app is generating, by watching its local storage directories for sustained writes — metadata only, no content reading.

**Architecture:** New `ClaudeDesktopMonitor` service (DownloadsMonitor DispatchSource pattern) with a sustained-write state machine that posts synthetic start/done activities through the existing `AIActivityMonitor.receive` path; SettingsManager toggle + Settings AI page row + AppDelegate launch start.

**Tech Stack:** Swift 6, SwiftUI/AppKit, DispatchSourceFileSystemObject, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-claude-desktop-activity-design.md` (exact dirs, thresholds, posting contract — implement from it verbatim)

## Global Constraints

- Watch only: `~/Library/Application Support/Claude/IndexedDB/https_claude.ai_0.indexeddb.leveldb` and `~/Library/Application Support/Claude/Local Storage/leveldb` (if present). Never read file contents — filesystem events only.
- State machine: candidate on first write; 1 s evaluation timer only while candidate/active; activate at span ≥2.5 s and ≥3 writes; repost `start` every ≥2 s while active; post `done` once at ≥4 s since last write, then reset and stop timer.
- Synthetic posts go through `AIActivityMonitor.shared.receive` with provider `claude`, session `claude-desktop`, phase `start`/`done`, tool `""`. No new monitor APIs.
- Toggle: `claudeDesktopActivityEnabled` default true; off stops sources+timer immediately; on restarts watching. Launch start only when enabled.
- No changes to Claude Code CLI hooks/helper paths, quota handling, mascot, or other monitors.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **False-positive gating:** brief UI writes (opening chats) must not latch the banner — verify the ≥2.5 s / ≥3 writes gate and single done-post on quiet.
- **Resource hygiene:** sources/fds/timer fully released on disable and on deactivation; no periodic timer when idle; no wakeups in the long-idle case.
- **Queue interaction:** synthetic `claude-desktop` session must not starve or corrupt real Claude Code session activities in the existing queue (distinct session id, same receive path).
- **Privacy:** watcher touches metadata only (no file reads, no path content logging beyond directory names already in code).
- **Toggle wiring:** off→on transitions restart cleanly without duplicate sources.

---

## File Structure

- Create: `Sources/Happybar/Services/ClaudeDesktopMonitor.swift` — watcher sources, state machine, synthetic posting.
- Modify: `Sources/Happybar/Services/SettingsManager.swift` — `claudeDesktopActivityEnabled` AppStorage key.
- Modify: `Sources/Happybar/AppDelegate.swift` — start monitor at launch when enabled.
- Modify: `Sources/Happybar/Views/ContentView.swift` — observe toggle → setEnabled.
- Modify: `Sources/Happybar/Views/SettingsView.swift` — AI Activity toggle row.
- Modify: `README.md` — Claude desktop file-watch note.

## Task 1: Claude desktop file-watch monitor

**Files:**
- Create: `Sources/Happybar/Services/ClaudeDesktopMonitor.swift`
- Modify: `Sources/Happybar/Services/SettingsManager.swift`
- Modify: `Sources/Happybar/AppDelegate.swift`
- Modify: `Sources/Happybar/Views/ContentView.swift`
- Modify: `Sources/Happybar/Views/SettingsView.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: existing DispatchSource watcher pattern (DownloadsMonitor); `AIActivityMonitor.shared.receive([:])` synthetic dicts; SettingsManager AppStorage pattern.
- Produces: `ClaudeDesktopMonitor.shared` with `startIfNeeded()` / `setEnabled(_:)`; synthetic provider-`claude` activities under session `claude-desktop`. No other callers affected.

- [ ] **Step 1: ClaudeDesktopMonitor service**

Per spec Design: sources per existing dir, candidate/active state machine with 1 s timer, synthetic start/done posts via receive(), full stop/reset on disable.

- [ ] **Step 2: Settings key + wiring**

SettingsManager key (default true), AppDelegate launch start, ContentView onChange → setEnabled, SettingsView AI Activity toggle row, README note.

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(ClaudeDesktopMonitor|SettingsManager|AppDelegate|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly: `Sources/Happybar/Services/ClaudeDesktopMonitor.swift`, `Sources/Happybar/Services/SettingsManager.swift`, `Sources/Happybar/AppDelegate.swift`, `Sources/Happybar/Views/ContentView.swift`, `Sources/Happybar/Views/SettingsView.swift`, `README.md`, `docs/superpowers/specs/2026-12-16-claude-desktop-activity-design.md`, `docs/superpowers/plans/2026-12-16-claude-desktop-activity.md`.
Message: `feat(ai-activity): detect Claude desktop activity by file watch`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 5: Controller verification — live desktop activity**

Install via `Scripts/install.sh`. With the Claude desktop app
generating a long reply: banner shows Claude กำลังประมวลผลงาน within
~3 s of sustained writes and คิดเสร็จแล้ว after writes stop. Brief
chat-switching does not latch. Toggle off → no synthetic posts;
simulated Claude Code helper event still shows normally.

---
