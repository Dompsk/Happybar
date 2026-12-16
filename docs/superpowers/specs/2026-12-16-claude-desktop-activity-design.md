# Claude Desktop Activity (File-Watch) — Design

Date: 2026-12-16
Status: Approved by user (Approach A: watch desktop app storage writes, coarse activity only)

## Intent

The user uses the Claude desktop app (free account, "Happy · Free") and
nothing shows in Happybar while Claude is thinking. Root cause
(verified on this machine):

- Claude Code CLI is not installed (`claude` not found), so the
  existing Claude hooks in `~/.claude/settings.json` never fire.
- The Claude desktop app has no hook system; Happybar cannot connect
  through any supported API.
- The desktop app continuously writes its chat state to
  `~/Library/Application Support/Claude/IndexedDB/https_claude.ai_0.indexeddb.leveldb/`
  (and `Local Storage/leveldb/`) while generating — verified live:
  `.log`/blob files modified during a "กำลังครุ่นคิด" (thinking) turn.
- Free-account quota has no local source (`plan-usage-history.json`
  samples carry empty usage objects), so quota stays `—`.

## Goals

- While the Claude desktop app is actively generating, the banner
  shows Claude activity ("กำลังประมวลผลงาน"); when writes stop, it
  shows "คิดเสร็จแล้ว" once.
- Detection uses filesystem events only — never file contents.
- Short/noisy writes (opening chats, quick answers) do not flash the
  banner: activity must be sustained (≥2.5 s span, ≥3 write events)
  before it shows.
- Toggleable in Settings (default on); disabling stops watching and
  clears any synthetic display state via the normal event expiry.

## Non-goals

- No phase/tool detail (no tool names, no per-message state) — the
  desktop app exposes none locally.
- No quota % for free accounts (no source).
- No Claude Code CLI changes (existing hooks path untouched; if both
  desktop watcher and CLI hooks are active, synthetic session
  `claude-desktop` is distinct from CLI sessions and uses the existing
  activity queue).
- No content reading of any Claude files (metadata/events only).

## Constraints

- Watch via `DispatchSource.makeFileSystemObjectSource` per directory
  (existing DownloadsMonitor pattern), utility queue → MainActor.
  Watched dirs (only if present):
  `~/Library/Application Support/Claude/IndexedDB/https_claude.ai_0.indexeddb.leveldb`
  and `~/Library/Application Support/Claude/Local Storage/leveldb`.
  `~/Library` needs no TCC prompt (unlike Downloads/Desktop).
- Posting synthetic events reuses `AIActivityMonitor.receive([:])` with
  provider `claude`, session `claude-desktop`, phase `start`/`done`,
  tool `""` — all existing queue/timer/preview semantics preserved.
- Detection state machine (1 s evaluation timer, started on first
  candidate write, stopped when idle again):
  - write event → record `lastWrite`, increment count, stamp
    `candidateSince` on first write of a burst.
  - tick: if not active and span ≥2.5 s and count ≥3 → active, post
    `start`, remember post time.
  - tick: if active and ≥2 s since last post → repost `start`
    (keeps the 3.5 s display timer alive during long generations).
  - tick: if active and ≥4 s since last write → post `done` once,
    deactivate, reset counters, stop timer.
- Settings key `claudeDesktopActivityEnabled` (default true) in
  SettingsManager; Settings → AI Activity gains a toggle row;
  toggling off stops sources and timer; on (re)starts watching.
- Monitor starts at app launch when enabled (AppDelegate), like other
  always-on monitors; no lazy-first-use requirement.

## Design

### New service: `Sources/Happybar/Services/ClaudeDesktopMonitor.swift`

`@MainActor final class ClaudeDesktopMonitor` (singleton `shared`):

- `startIfNeeded()` — opens watch sources for existing dirs (reuses
  DownloadsMonitor's open/DispatchSource pattern per directory,
  multiple sources supported).
- `setEnabled(_:)` — start/stop sources + evaluation timer; stopping
  cancels sources (closing fds) and resets state.
- Write handler (utility queue → MainActor task): updates counters.
- Evaluation timer (1 s, tolerance 0.2 s, only while candidate/active).
- Posts via `AIActivityMonitor.shared.receive(...)` synthetic dicts as
  Constraints above. Also cancels any preview on synthetic posts —
  inherited from `receive()` semantics, consistent with real events.

### App/settings wiring

- `SettingsManager`: `@AppStorage("claudeDesktopActivityEnabled") var claudeDesktopActivityEnabled = true`.
- `AppDelegate`: start monitor at launch when enabled.
- `ContentView`: `.onChange(of: settings.claudeDesktopActivityEnabled)`
  → `ClaudeDesktopMonitor.shared.setEnabled($0)` (mirrors the existing
  aiActivityEnabled observation pattern).
- `SettingsView` AI Activity page: toggle row "Claude desktop app activity"
  in the Notifications card.

### Docs

- README AI activity section: Claude desktop app support is
  file-activity based (metadata only, coarse phases, no quota).

## Verification

- `swift build` clean in touched files.
- Install; with Claude desktop app generating a long reply, banner
  shows Claude กำลังประมวลผลงาน within ~3 s of sustained writes and
  คิดเสร็จแล้ว (green) after writes stop; opening/scrolling old chats
  briefly does not latch a long banner (sustained-write gate).
- Toggle off in Settings → sources stop (no further synthetic posts);
  Claude Code CLI events (simulated via helper) still show normally.
- CPU check: idle watcher costs no periodic wakeups (timer runs only
  during candidate/active windows).
