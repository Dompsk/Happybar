# Gemini Animated GIF Star Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Play the user's two animated pixel-star GIFs as the Gemini AI Activity mascot, randomly picked per phase like Claude variants, with the existing gradient-star Canvas drawing kept only as a missing-asset fallback.

**Architecture:** Add an `NSViewRepresentable` GIF view (`NSImageView`) branched before the 30 fps `TimelineView` in `AIMascotView.body` for the Gemini provider; GIFs are copied into `Resources/ai-activity/` (already copied wholesale by install.sh). No other mascot or banner behaviour changes.

**Tech Stack:** Swift 6, SwiftUI + AppKit (`NSImageView`, `NSImage` animated GIF), macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-gemini-gif-star-design.md` (exact pick rule, template/reduced semantics, asset names — implement from it verbatim)

## Global Constraints

- Pick rule: `timing.variant % 2` — 0 → `gemini-star-red`, 1 → `gemini-star-small`; variant re-randomises on appear/phase change via existing modifiers (kept outside the branch).
- GIF branch must not sit inside the 30 fps `TimelineView` closure; `updateNSView` reconfigures the image only when name/animates/template actually change (no per-tick restarts).
- Reduced motion (`reduceMotion`): `animates = false` (first frame). Silhouette: template first frame, white tint, no animation.
- Interrupted: SwiftUI `.opacity(0.65)` + `.rotationEffect(.degrees(-7))` around the GIF view; animation continues underneath.
- Missing GIF resources → existing Canvas `drawGemini` fallback unchanged (do not delete or alter that function).
- Assets: `Resources/ai-activity/gemini-star-red.gif` (from `~/Downloads/staffy-starfy.gif`) and `gemini-star-small.gif` (from `~/Downloads/6cc614a6.gif`); no install.sh change needed (directory copied wholesale).
- Frame stays 32×30; banner layout and other providers unchanged. `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).
- Subagent model note: use one of the four free ∞ models (user direction after Go paid pool exhaustion) for implementer/reviewer dispatches on this plan.

## Review Focus

- **Playback restart churn:** SwiftUI updates (phase changes, banner re-renders) must not restart the GIF; coordinator change-detection must cover name + animates + template.
- **TimelineView isolation:** Gemini must not tick the 30 fps Canvas path while GIFs play; other providers unaffected.
- **Fallback integrity:** with GIFs absent from the bundle the old gradient star still renders (branch condition ordering).
- **Silhouette/reduced correctness:** template tint actually applied (first frame shape reads as white star), reduced shows a representative first frame not an empty/transparent frame.
- **Random pick wiring:** variant actually reaches the GIF branch (modifiers outside the branch) and flips across phase changes over repeated fires.

---

## File Structure

- Create: `Resources/ai-activity/gemini-star-red.gif`, `Resources/ai-activity/gemini-star-small.gif` (copied from Downloads; controller pre-copies before dispatch, implementer stages them).
- Modify: `Sources/Happybar/Views/AIMascotView.swift` — Gemini branch before `TimelineView`, `AnimatedGIFStarView` representable + coordinator, interrupted modifiers; `drawGemini` untouched as fallback.
- Modify: `README.md` — one AI-activity note that Gemini plays animated star GIFs.

## Task 1: GIF star branch for Gemini

**Files:**
- Create: `Resources/ai-activity/gemini-star-red.gif`, `Resources/ai-activity/gemini-star-small.gif`
- Modify: `Sources/Happybar/Views/AIMascotView.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: `timing.variant` (0..<4), `reduceMotion`, `silhouetteOnly`, `phase`; bundle resources in subdirectory `ai-activity`.
- Produces: private `AnimatedGIFStarView` (NSViewRepresentable); no external API changes. Fallback: existing Canvas path incl. `drawGemini` unchanged.

- [ ] **Step 1: Assets**

Ensure both GIFs exist in `Resources/ai-activity/` with the clean names above (copied from `~/Downloads/staffy-starfy.gif` and `~/Downloads/6cc614a6.gif` if not already present); verify each loads as a multi-frame animated NSImage with transparent background.

- [ ] **Step 2: GIF view + branch**

Implement per spec Design: branch before `TimelineView` (only when a GIF loads), coordinator change-detection, template/reduced handling, interrupted modifiers, timing modifiers outside the branch, Canvas fallback preserved.

- [ ] **Step 3: README note**

One or two sentences in the AI activity section per spec Docs.

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*AIMascotView|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 5: Commit (implementer)**

Stage exactly: `Sources/Happybar/Views/AIMascotView.swift`, `Resources/ai-activity/gemini-star-red.gif`, `Resources/ai-activity/gemini-star-small.gif`, `README.md`, `docs/superpowers/specs/2026-12-16-gemini-gif-star-design.md`, `docs/superpowers/plans/2026-12-16-gemini-gif-star.md`.
Message: `feat(ai-activity): play animated star GIFs for Gemini`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 6: Controller verification — playback + bundle**

Install via `Scripts/install.sh`; confirm both GIFs inside the installed
app bundle. Fire Gemini events repeatedly (start/tool/done): screenshots
show animated star frames differing between captures, pick varies across
fires, interrupted dimmed/tilted; Animate-mascots off shows a static
first frame. Claude/Codex/OpenCode banners unchanged.

---
