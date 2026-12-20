# Idle CPU Optimization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce idle wakeups and cap pinned clipboard images; document a stable-signature local signing option.

**Architecture:** Cadence changes in six service files (trackpad watchdog adaptive, clipboard/battery/bluetooth/downloads/screenshots timers), a pinned-image cap in ClipboardManager, and a new `Scripts/sign-local.sh` plus docs. No logic/feature changes.

**Tech Stack:** Swift 6, SwiftUI, macOS 14+, zsh.

**Spec:** `docs/superpowers/specs/2026-12-16-optimize-idle-cpu-design.md` (exact intervals and cap — implement from it verbatim)

## Global Constraints

- Intervals: trackpad watchdog 0.5 s (armed only while sliding); clipboard 3.0 s; downloads/screenshots 90.0 s; AX 5.0 s; battery 60.0 s; bluetooth 90.0 s. Tolerances as in spec.
- Pinned clipboard images capped at 6 (unpinned already 6).
- `Scripts/sign-local.sh` ad-hoc signs with `--identifier com.dompsk.happybar` and `--install` option; does not modify `Scripts/install.sh` default (unsigned dev builds stay).
- No private-API changes; no clipboard-core migration.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Watchdog responsiveness:** 0.5 s cadence must still detect a stopped slide within 0.5 s and re-arm on next slide.
- **No timer leaks:** sources/timers invalidated on disable and on idle; no periodic wakeups when idle.
- **Clipboard cap correctness:** pinned images cannot exceed 6; oldest unpinned dropped first.
- **Signing script safety:** ad-hoc signing only, never touches Apple Developer credentials; documents Accessibility stability.

---

## File Structure

- Modify: `Sources/Happybar/MacbookHub/TrackpadController.swift` (watchdog adaptive)
- Modify: `Sources/Happybar/Services/ClipboardManager.swift` (poll 3s + pinned cap 6)
- Modify: `Sources/Happybar/Services/DownloadsMonitor.swift` (90s fallback)
- Modify: `Sources/Happybar/Services/ScreenshotsMonitor.swift` (90s fallback)
- Modify: `Sources/Happybar/Services/BatteryMonitor.swift` (60s)
- Modify: `Sources/Happybar/Services/BluetoothBatteryMonitor.swift` (90s)
- Modify: `Sources/Happybar/AppDelegate.swift` (AX poll 5s)
- Create: `Scripts/sign-local.sh`
- Modify: `README.md`, `INSTALLATION.md` (signing docs)

## Task 1: Idle CPU optimization pass

**Files:** listed above.

**Interfaces:** No API changes; only cadence/cap constants and a new script.

- [ ] **Step 1: Cadence + cap changes**

Per spec: trackpad watchdog 0.5 s adaptive (stop when not sliding, re-arm on next slide), clipboard 3 s + pinned cap 6, downloads/screenshots 90 s, AX 5 s, battery 60 s, bluetooth 90 s.

- [ ] **Step 2: sign-local.sh + docs**

Create `Scripts/sign-local.sh` (ad-hoc stable identifier + --install), document in README and INSTALLATION.md.

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(TrackpadController|ClipboardManager|DownloadsMonitor|ScreenshotsMonitor|BatteryMonitor|BluetoothBatteryMonitor|AppDelegate)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly the 9 files listed. Message: `perf: reduce idle wakeups and cap pinned clipboard images`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 5: Controller verification — CPU + functional smoke**

Install via `Scripts/install.sh`. Sample CPU idle (should drop below
prior 1% baseline); trackpad gestures still responsive; clipboard
captures within 3 s; downloads refresh; battery/bluetooth unchanged;
sign-local.sh runs and reports stable signature.

---
