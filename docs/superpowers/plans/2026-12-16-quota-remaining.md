# Five-Hour Quota Remaining Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show remaining five-hour quota % (with reset countdown) for Claude/Codex, approximate 5-hour token usage for OpenCode, and a clear no-data state for Gemini, in the AI Activity notch banner.

**Architecture:** End-to-end quota pipeline change in two files: the `HappybarActivity` helper gains a Codex rollout-by-session-id fallback and an OpenCode DB token sum (via system `sqlite3`, read-only), and `AIActivityBanner`'s monitor/view gains a tokens5h value plus remaining-% display. No settings, banner layout, or phase handling changes.

**Tech Stack:** Swift 6 (Foundation + SwiftUI), system `sqlite3` CLI invoked by the helper, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-quota-remaining-design.md` (exact values, queries, and copy — implement from it verbatim)

## Global Constraints

- Real percentages only where the client reports them (Claude statusLine `rate_limits.five_hour`, Codex rollout `rate_limits.primary` 300-minute window). Never fabricate a % for OpenCode/Gemini.
- OpenCode tokens: `SUM(tokens_input + tokens_output)` from `session_v2` where `time_updated >= (now − 18000s) * 1000`; DB at `$XDG_DATA_HOME/opencode/opencode.db` or `~/.local/share/opencode/opencode.db`, opened `mode=ro`; any failure → field absent, banner shows `—`.
- Codex fallback: when `transcript_path` is missing/unreadable, find the newest file under `~/.codex/sessions/` whose filename contains the event `session_id`, then apply the existing tail-read.
- Notification numbers may arrive as `NSNumber`; accept `Int` and `NSNumber` for `tokens5h`.
- Right column remains gated by existing `showAIQuota`; no layout width changes (banner stays 380×72).
- Claude statusLine prints remaining: `5h · <remaining>% left`.
- `swift build` must pass with no new warnings in touched files; `swift test` cannot run on this CLT-only machine (pre-existing).

## Review Focus

- **Codex fallback picks the wrong rollout:** session ids are UUIDs, but filename-contains matching + newest-mtime selection must not return another session's stale window. Verify against a known recent rollout's `used_percent`.
- **`sqlite3` spawn cost/failure on every OpenCode tool event:** must fail silently to no-value (never block or crash the helper) and stay fast while OpenCode holds the WAL open.
- **NSNumber bridging:** `tokens5h` posted as Int must actually land in the monitor (screenshot proves it, not just code reading).
- **Remaining-% rounding:** remaining = 100 − Int(used.rounded()) (existing `usedPercent` rounding); 92.0 used → 8% remaining.
- **Stale reset display:** after `resets_at` passes with no new event, percent must disappear (existing `reset > Date()` guard) rather than showing 0%/negative.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift`
  - `codexWindow(_:)` → also take session id; add rollout-by-session-id search fallback.
  - Add `opencodeTokens5h()` (Process → `/usr/bin/sqlite3`, read-only query from spec); set `notice["tokens5h"]` for `opencode` source.
  - `claude-status` print: remaining % (`100 − used`).
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`
  - `AIActivityMonitor`: add `tokens5h` published value + receive handling; add `remainingPercent` / `quotaReset` for current activity.
  - `AIActivityBanner` view: right-column branches (tokens / remaining% / dash) with spec captions and help texts; compact token formatter local to the view.

## Task 1: Quota remaining pipeline (helper + banner)

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`

**Interfaces:**
- Consumes: existing hook JSON on stdin (`session_id`, `transcript_path`, `tool_name`, `rate_limits`); existing `DistributedNotification` name `com.dompsk.happybar.ai-activity`.
- Produces: notification userInfo gains optional `tokens5h` (Int); monitor exposes `tokens5h: Int64?`, `remainingPercent: Int?`, `quotaReset: Date?` consumed by `AIActivityBanner` in the same file. No other callers.

- [ ] **Step 1: Helper changes (`main.swift`)**

Per spec Design › Helper: session-id rollout fallback for Codex; `opencodeTokens5h()` via `/usr/bin/sqlite3` read-only query (spec SQL/path/window verbatim), silent nil on any failure; Claude prints remaining %.

- [ ] **Step 2: Monitor + banner changes (`AIActivityBanner.swift`)**

Per spec Design › Monitor/Banner: store `tokens5h` in `receive()` before the phase guard (accept Int/NSNumber); expose `remainingPercent`/`quotaReset`; right column branches in spec order (OpenCode tokens → remaining% → dash) with spec captions/help and the compact token formatter. `showAIQuota` gating unchanged.

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `docs/superpowers/specs/2026-12-16-quota-remaining-design.md`, `docs/superpowers/plans/2026-12-16-quota-remaining.md`.
Message: `feat(ai-activity): show five-hour quota remaining and OpenCode tokens`. Do not push (push is the user's call; note the pre-push hook will require a VERSION bump).

- [ ] **Step 5: Controller verification — helper + screenshots**

Install via `Scripts/install.sh`. Shell-drive the helper: (a) simulated
Claude statusline payload → stdout shows remaining %; (b) Codex start
event with only a real recent `session_id` (from a rollout filename,
no `transcript_path`) → banner screenshot shows Codex + remaining %
matching that rollout; (c) OpenCode plugin-style events → screenshot
shows compact tokens value; (d) Gemini event → screenshot shows `—`.
Expected: all three data paths visible and correct, no layout breakage.

---
