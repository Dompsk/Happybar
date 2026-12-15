# OpenCode Happy Pixel Mascot Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the static OpenCode PNG sprite rendering with a hand-drawn articulated pixel Happy (front view, sprite-matched palette/proportions) whose wings, paw, ears, eyes and mouth animate in Claude-style random variants per phase.

**Architecture:** Single-function change in `Sources/Happybar/Views/AIMascotView.swift`: delete the `openCodeSpriteView`/`openCodeImage` sprite branch and rewrite `drawOpenCode` as a pixel-block Canvas drawing (like `drawClaude`) with a `variant` parameter driven by the existing `MascotTimingState.variant`. No other mascot, banner, settings or helper code changes; `opencode.png` asset stays in Resources as reference.

**Tech Stack:** Swift 6, SwiftUI `Canvas`/`GraphicsContext`/`Path`, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-opencode-happy-pixel-design.md` (contains exact palette, geometry coordinates, and per-variant motion values — implement from it verbatim)

## Global Constraints

- Frame stays 32×30 pt; 30 fps `TimelineView` and `staticElapsed` reduced poses unchanged.
- Claude/Codex/Gemini drawing code untouched; only OpenCode wiring + `drawOpenCode` + related comments change.
- Palette from spec (sampled from `opencode.png`): main blue (0.251,0.639,0.761), dark blue (0.149,0.431,0.510), deep outline (0.067,0.290,0.337), wing shade (0.753,0.690,0.706), inner-ear pink (0.753,0.478,0.541); silhouette = solid `.white`, no face details.
- All geometry + flap/tilt/hover extremes fit inside 32×30 (wings at rest reach x 1.3…30.7; no part may rely on overflow rendering).
- Reduced motion: Claude-style constant wave values, static pose per phase/variant; `done` progress `p = 1`.
- `interrupted`: no continuous timeline — frozen droopy pose must look intentional.
- No new assets/files in Sources; `Resources/ai-activity/opencode.png` is not deleted and install.sh copying stays unchanged.
- Sequencing: this plan edits the same file as the just-finished Gemini plan; start only after that plan's final review is clean. BASE for this task = current HEAD at dispatch (record it); implementer commits only `Sources/Happybar/Views/AIMascotView.swift` plus this plan's spec/plan docs if the controller has not already committed them.

## Review Focus

- **Sprite fidelity:** redrawn blocks must still read as the same character (pink inner ears, white side wings, fang cheek dots, dangling legs) — compare against enlarged `opencode.png` in screenshots, not just "a blue cat".
- **Wing-flap clipping:** fastest flap (tool variant 0, ±26°) + dash tilt (variant 2) must not push wing tips outside 32×30 or draw over banner text.
- **Face readability at 32 pt:** slanted start eyes, tool brows, done ∧∧ arcs must read as expressions, not muddy pixels.
- **Silhouette legibility:** all-white union (ears/head/wings/body/legs) must still read as winged cat head; no detail leaks.
- **Reduced static poses:** each variant freezes to a finished pose (no mid-spin done, no half-raised paw).
- **Done spin variant:** 360° whole-cat rotation must land upright and not look broken mid-spin in screenshots.

---

## File Structure

- Modify: `Sources/Happybar/Views/AIMascotView.swift`
  - Line 27 doc comment (OpenCode clause).
  - Lines 51–56: delete `openCodeImage` static.
  - Lines 61–62: sprite branch in `body` replaced by always-Canvas routing (pass `variant: timing.variant` at the `.opencode` Canvas case, line ~70).
  - Lines 93–125: delete `openCodeSpriteView`.
  - Lines 427–592: replace `drawOpenCode` body + MARK comment with the pixel version (signature gains `variant: Int = 0`).
- Docs only: spec + this plan under `docs/superpowers/`.

## Task 1: Pixel Happy `drawOpenCode` with variant poses

**Files:**
- Modify: `Sources/Happybar/Views/AIMascotView.swift` (regions above)

**Interfaces:**
- Consumes: `drawOpenCode` existing params (`in:size:phase:t:reduced:silhouette:`), `AIMascotPhase`, `MascotTimingState.variant` (0..<4, re-randomised on phase change), `pxRect` helper.
- Produces: `drawOpenCode(in:size:phase:t:reduced:silhouette:variant:)` with `variant` defaulting 0; no other symbol changes. Later tasks (none planned) may rely on the variant mapping in the spec.

- [ ] **Step 1: Implement the pixel `drawOpenCode` per spec**

Follow the spec's Character design and Animation sections verbatim: palette, wing polygons/pivots, head/ears/body/legs coordinates, per-phase face, and the variant tables (start 0–3, tool 0–3, done 0–2, interrupted pose), including per-wing flap angles for start variant 2 and front-paw paddling offsets for tool variants 0/3. Delete sprite branch/view/static; update doc + MARK comments. Keep helpers local to the function (following `drawClaude` patterns: `pxRect`, `drawLayer` pivots for wings/ears, whole-layer translate/rotate for hover/tilt/spin).

- [ ] **Step 2: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*AIMascotView|Build complete"`
Expected: `Build complete!`, no new `AIMascotView.swift` warnings.

- [ ] **Step 3: Commit (implementer)**

Stage only `Sources/Happybar/Views/AIMascotView.swift` (plus spec/plan docs only if controller instructs). Message: `feat(ai-activity): draw OpenCode mascot as articulated pixel Happy`. Do not push.

- [ ] **Step 4: Controller verification — install + screenshots**

`bash Scripts/install.sh`; relaunch; fire simulated OpenCode events via
`/Applications/Happybar.app/Contents/MacOS/HappybarActivity opencode`
(start → screenshot, tool → screenshot, done → screenshot; repeat tool/done
2–3 cycles to sample random variants). Compare against enlarged sprite.
Expected: pixel likeness + identity cues, readable faces, no clipping,
poses differ per variant, done settles upright.

- [ ] **Step 5: Reduced + silhouette spot-check (controller)**

With "Animate mascots" off, capture one static pose per phase and confirm
finished (non-mid-spin) poses. Silhouette mode is used for menu-bar icon
fallback paths; verify by code inspection that silhouette draws only white
shapes with no face/pink/sparkle leak.

---
