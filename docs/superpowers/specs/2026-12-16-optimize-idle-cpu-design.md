# Idle CPU Optimization — Design

Date: 2026-12-16
Status: Approved by user (all 7 items; subagent-driven with free models)

## Intent

Idle CPU for Happybar is ~1% (measured with `sample`), but several
timers and polling loops run more often than necessary, and pinned
clipboard images are unbounded. The user asked for a single optimization
pass covering seven concrete items.

## Goals

1. **Trackpad watchdog adaptive interval** — replace the fixed 0.12 s
   timer (8 wakeups/s, creates a `Task` per tick) with a 0.5 s timer
   that only runs while sliding, stopped entirely when idle.
2. **Clipboard poll interval 1 s → 3 s** with jittered baseline reset.
3. **Downloads/Screenshots fallback scan 30 s → 90 s** (watcher is the
   primary path; fallback is safety net).
4. **AX poll timer 1.5 s → 5 s** while untrusted; invalidate on
   grant as before.
5. **Cap pinned clipboard images at 6** (unpinned already capped at 6).
6. **Lengthen Battery/Bluetooth fallback timers 30 s → 60 s / 45 s → 90 s.**
7. **Code signing / stable Accessibility trust** — document the manual
   `codesign` step and add an `--ad-hoc` install option that reuses a
   stable signature; no automatic signing (requires Apple Developer ID).

## Non-goals

- No private-API removal (MediaRemote/Multitouch/KeyboardBrightness
  remain guarded).
- No clipboard logic migration to HappybarCore (separate task).
- No changes to banner/mascot/quota/calendar logic.

## Constraints

- Preserve all existing behavior (thresholds unchanged, just cadence).
- Watchdog must still detect a stopped sliding within ≤0.5 s.
- Build clean, no new warnings in touched files.

## Design

### 1. Trackpad watchdog
- `startBridge`: timer interval 0.5 s, tolerance 0.15 s.
- `tickWatchdog`: if `!engine.isSliding`, invalidate timer and set
  `watchdogTimer = nil` (re-armed on next slide start via the existing
  `startBridge` path; if bridge already running, re-arm when sliding
  resumes by checking in `process(samples:)`).
- Re-arm logic: in `process`, after `engine.tick`, if `engine.isSliding`
  and `watchdogTimer == nil`, call `armWatchdog()`.

### 2. Clipboard poll
- Change interval from 1.0 to 3.0, tolerance 0.5.

### 3. Downloads/Screenshots fallback
- Change 30.0 → 90.0 (both monitors), tolerance 5.0.

### 4. AX poll
- Change 1.5 → 5.0, tolerance 1.0.

### 5. Pinned clipboard images cap
- Add `maxPinnedImages = 6`; in `sortAndTrim`, when counting pinned
  images, drop new pinned image entries beyond the cap (oldest last).

### 6. Battery/Bluetooth fallback
- Battery 30.0 → 60.0, Bluetooth 45.0 → 90.0, tolerances 5.0/10.0.

### 7. Code signing documentation
- Add `Scripts/sign-local.sh` that ad-hoc signs with a stable
  identifier and `--install` option; document in README and
  INSTALLATION.md. Do not auto-sign in install.sh (unsigned default
  stays for dev builds).

## Verification

- `swift build` clean in touched files.
- Install; sample CPU idle should drop; trackpad gestures still
  responsive; clipboard still captures within 3 s; downloads still
  refresh.
- README documents signing option.
