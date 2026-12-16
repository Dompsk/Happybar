# Targeted Media Playback Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Send MediaRemote transport commands to the originating app (by bundle id) so resuming a paused browser YouTube video never hijacks to Apple Music.

**Architecture:** Single-file change in `NowPlayingController.sendCommand`: known non-Music bundle → dlopen MediaRemote + `MRMediaRemoteSendCommandToApp` (cached handle/symbol, silent no-op on failure, no untargeted fallback); Music/empty bundle → existing perl adapter path unchanged.

**Tech Stack:** Swift 6 (Foundation/Darwin dlopen+dlsym), macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-targeted-playback-design.md` (routing rules and live-test acceptance — implement from it verbatim)

## Global Constraints

- Targeted path only when `bundleIdentifier` is non-empty, whitespace-free, and != `com.apple.Music`; otherwise existing untargeted adapter send byte-identical.
- Targeted failure (dlopen/dlsym/call unavailable) = silent no-op for non-Music bundles — never fall through to the untargeted send.
- Optimistic UI updates in togglePlay/play/pause unchanged; all transport commands (play 0, pause 1, toggle 2, next 4, previous 5) route through the single `sendCommand` change.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched file (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Fallback safety:** every failure exit on the targeted path returns without sending; only Music/empty-bundle reaches the adapter.
- **dlopen hygiene:** handle/symbol resolved once and cached safely (no per-command dlopen/dlclose churn, no force-unwraps, no crashes on missing symbol).
- **Command semantics:** command IDs passed through unchanged (0/1/2/4/5); CFString creation/release correct.
- **No plumbing drift:** streaming, payload parsing, artwork, progress timers untouched.

---

## File Structure

- Modify: `Sources/Happybar/Services/NowPlayingController.swift` — `sendCommand` routing + targeted MediaRemote helper (dlopen/dlsym cache).

## Task 1: Targeted transport commands by originating bundle

**Files:**
- Modify: `Sources/Happybar/Services/NowPlayingController.swift`

**Interfaces:**
- Consumes: published `bundleIdentifier` (existing, from now-playing payload stream); system MediaRemote framework at `/System/Library/PrivateFrameworks/MediaRemote.framework/Versions/A/MediaRemote`.
- Produces: no API changes; `sendCommand(_:)` internal routing only.

- [ ] **Step 1: Targeted send path**

Per spec Design: bundle guard → dlopen/dlsym `MRMediaRemoteSendCommandToApp` (cached), silent no-op on any failure for non-Music bundles; Music/empty → existing adapter send unchanged.

- [ ] **Step 2: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*NowPlayingController|Build complete"`
Expected: `Build complete!`, no new NowPlayingController warnings.

- [ ] **Step 3: Commit (implementer)**

Stage exactly: `Sources/Happybar/Services/NowPlayingController.swift`, `docs/superpowers/specs/2026-12-16-targeted-playback-design.md`, `docs/superpowers/plans/2026-12-16-targeted-playback.md`.
Message: `fix(media): send transport commands to the originating app`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 4: Controller verification — live YouTube resume**

Install via `Scripts/install.sh`. With a YouTube video paused in the
browser: pause via panel if needed, wait ≥10s, press Play in the
panel (GUI click) → browser resumes, Apple Music does not front
(frontmost app check via screenshot menu bar). If targeted call is
inert (no resume, no Music), record it — acceptance then is
"Music never fronts" and browser-automation becomes the follow-up.

---
