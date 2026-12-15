# Gemini Modern Star Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the pixel-stepped Gemini mascot with a smooth modern gradient sparkle star whose twinkle/orbit/burst animation differs clearly by phase (thinking / working / done / interrupted).

**Architecture:** Single-function change inside the existing SwiftUI `Canvas` drawing in `AIMascotView.swift`. `drawGemini` keeps its exact signature and the existing 30 fps `TimelineView`; only its internal drawing changes: a parametric concave 4-point sparkle path filled with a drifting blue→purple gradient, phase-offset mini-sparkle twinkles, elliptical orbiters, and a done-phase burst (pop + glow ring + 6 radiating sparkles).

**Tech Stack:** Swift 6, SwiftUI `Canvas`/`GraphicsContext`/`Path`, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-gemini-modern-star-design.md`

## Global Constraints

- Frame stays 32×30 pt; `TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsContinuousTimeline))` unchanged.
- `drawGemini(in:size:phase:t:reduced:silhouette:)` signature unchanged; Claude/Codex/OpenCode drawing untouched.
- `reduced == true` (Reduce Motion or Animate-mascots off): static, pretty pose per phase using existing `staticElapsed` values (start 0.35, tool 0.45, done 0.6, interrupted 0.0).
- `silhouette == true`: solid white shapes only — no gradient, no glow ring.
- `interrupted` has no continuous timeline; its frozen pose must look intentional.
- All orbit/burst geometry must fit inside 32×30 (centre 16,15; orbiter ellipse rx ≤ 12, ry ≤ 10; burst travel ≤ 13 pt).
- No new files/assets in `Sources/`; pure vector drawing. (Spec/plan docs under `docs/superpowers/` are the only new files.)
- Working tree already contains the uncommitted AI Activity feature that this file belongs to (`AIMascotView.swift` is untracked and references `AIProvider` from the also-untracked `AIActivityBanner.swift`). Never commit `AIMascotView.swift` alone — it would break the build at that commit. The final commit stages the whole AI Activity set together (see Task 1 Step 6).

## Review Focus

- **Reduce Motion / Animate-mascots off:** star must render as a finished static pose (upright-ish, twinkles visible at mid-scale), never a frozen mid-spin/mid-burst frame. → Task 1 Step 5 screenshots static pose.
- **Silhouette mode:** glow ring and gradient must not leak; shape must read as a clean white star + dots. → Task 1 Step 3 code check (every fill guarded by `silhouette`).
- **Interrupted frozen pose:** grey, smaller, tilted star with twinkles off — must read as "stopped/dim", not broken. → Task 1 Step 5 screenshot.
- **Done phase lasts ~5 s in the banner:** burst finishes by ~1.1 s, then gentle twinkle only — no looping bursts, no dead freeze. → Task 1 Step 5 screenshot ~3 s into done.
- **Frame clipping at 32×30:** orbiters and burst sparkles near edges must not clip awkwardly or collide with banner text. → Task 1 Step 5 screenshots.

---

## File Structure

- Modify: `Sources/Happybar/Views/AIMascotView.swift`
  - Lines 25–27: doc comment for `AIMascotView` (Gemini description).
  - Lines 594–734: `// MARK: - 4. Gemini ...` and `drawGemini(...)` — replace whole body.
  - Nothing else in the file changes.
- Create: this plan and the spec (already written, docs only).

## Task 1: Replace `drawGemini` with modern gradient sparkle

**Files:**
- Modify: `Sources/Happybar/Views/AIMascotView.swift:594-734`

**Interfaces:**
- Consumes: existing `drawGemini(in: inout GraphicsContext, size: CGSize, phase: AIMascotPhase, t: Double, reduced: Bool, silhouette: Bool)`; `AIMascotPhase` cases `.start/.tool/.done/.interrupted`; `t` = seconds since phase start (or `staticElapsed` when reduced); centre `(size.width*0.5, size.height*0.5)` = (16,15).
- Produces: same signature, no new external symbols (helpers stay local functions inside `drawGemini`, following the existing `drawSteppedRay` local-helper pattern).

- [ ] **Step 1: Capture baseline**

Run the installed app, open Settings → AI Activity, press Preview on
Gemini, screenshot `start`, `tool`, and `done` frames.
Expected: baseline pixel star images saved for before/after comparison.

- [ ] **Step 2: Implement the new `drawGemini`**

Replace the MARK comment and function body (lines 594–734) with:

- Local helper `sparklePath(center: CGPoint, outerR: CGFloat, innerR: CGFloat, rotDeg: Double, yStretch: CGFloat) -> Path`: 4 outer points at angles −90°, 0°, 90°, 180° (rotated), 4 inner points at the diagonals; connect outer→inner→outer with `addQuadCurve(to:control:)` where the control point sits pulled toward the centre (control ≈ centre + (innerPoint − centre)·0.35) to get concave Gemini curves.
- Local palette: `sky = Color(0.35,0.62,1.00)`, `violet = Color(0.62,0.45,0.98)`, `highlight = Color(0.85,0.80,1.00)`; interrupted greys `(0.62,0.64,0.70)` / `(0.45,0.47,0.55)`; silhouette → `.white` everywhere.
- Phase parameters (exact values from spec):
  - `start`: `scale = 1 + 0.05·sin(t·2.4)`, `rot = 4·sin(t·1.8)`, twinkle speed 3.2, orbit speed 0.9 rad/s, `sparkleBoost` 0.65–1.0 by breathe wave.
  - `tool`: `rot = t·55` degrees, outer radius modulated by `1 + 0.10·sin(t·9)` (point elongation pulse), twinkle speed 7.5, `sparkleBoost = 1.0`, orbit speed 2.2 rad/s.
  - `done`: `p = min(1, t/1.1)` (1.0 when reduced); pop `scale = 1 + 0.18·sin(p·π)`; glow ring radius `4 + 10·p`, opacity `(1−p)·0.8`, stroke width 1.2; 6 burst sparkles at angles `i·60° + 15°`, distance `3 + 9·p`, radius `1.6·(1−p)+0.4`, opacity `1−p`; after `p == 1` only gentle twinkle (speed 3.2, boost 0.8). Rotation settles to 0.
  - `interrupted`: grey palette, `scale = 0.85`, `rot = −12°`, `alpha = 0.65`, twinkles/orbiters/burst off.
  - When `reduced`: use the same formulas with `t = staticElapsed` (already passed in) so poses are the spec's static values — no `t`-driven spinning because `t` is constant.
- Layers, back to front:
  1. Glow: main sparkle path scaled 1.35, fill violet opacity 0.35·boost (skip in silhouette/interrupted).
  2. Done glow ring (done phase only, skip in silhouette/reduced-end state).
  3. Burst sparkles (done phase, `p < 1`, skip in silhouette).
  4. Corner twinkles: 4 fixed positions as today ((cx∓12.2, cy∓10.5) family), drawn as filled mini sparkles (outerR 2.0–2.4 · (0.55+0.45·tw), innerR = 0.25·outerR), opacity `tw·sparkleBoost`, colour near-white blue `(0.82,0.96,1.00)`; skip when opacity ≤ 0.12, when silhouette, and when interrupted.
  5. Orbiters: 2 mini sparkles (outerR 1.5) at angle `a = t·orbitSpeed + k·π` (k = 0,1), position `(cx + cos(a)·12, cy + sin(a)·10)`; behind-main-star pass when `sin(a) < 0` is optional — simple version draws both above glow, below main star. Skip in silhouette/interrupted.
  6. Main star: `sparklePath(center, outerR: 11.5·scale (·elongation on tool), innerR: 11.5·0.16·scale, rot, yStretch: 1.12)`, fill `.linearGradient(stops sky→violet→highlight-ish, start/end points rotated by gradient drift angle `t·20°` in start/tool, fixed −45° otherwise)`. Vertical elongation: apply y-scale 1.12 inside the path helper (outer points y multiplied) rather than layer transform, so inner points stay consistent.
  7. Core: filled circle radius 1.6 white opacity 0.95 at centre (silhouette: white).
- Update file doc comment (line 27) Gemini clause to: "Gemini (smooth blue→purple gradient sparkle star + twinkling/orbiting mini-sparkles, burst on done)".

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*AIMascotView|Build complete"`
Expected: `Build complete!`, no new warnings for `AIMascotView.swift`.
(Pre-existing warnings in `DeviceInfo.swift`/`LevelStore.swift` are unrelated.)

- [ ] **Step 4: Install**

Run: `bash Scripts/install.sh`, relaunch `Happybar`, confirm Accessibility
prompt handling is unchanged (existing behaviour).
Expected: `Installed /Applications/Happybar.app`, app running.

- [ ] **Step 5: Visual verification (screenshots)**

Settings → AI Activity → Preview (Gemini) cycles start→tool→done at 1.5 s
each. Capture: (a) start mid-breathe, (b) tool, (c) done at ~0.4 s (burst),
(d) done at ~3 s equivalent — use a longer preview by capturing the real
banner if needed, or note the 1.5 s preview limit, (e) with
"Animate mascots" off (reduced pose), (f) interrupted is not reachable from
Preview — verify by code inspection + static pose values only.
Expected per Review Focus: modern gradient star, twinkles offset, no clipping
at 32×30 edges, reduced pose static and pretty, burst visible then settled.

- [ ] **Step 6: Commit the whole AI Activity set (after user visual approval)**

Stage exactly: `Sources/Happybar/Views/AIMascotView.swift`,
`Sources/Happybar/Views/AIActivityBanner.swift`, `Sources/HappybarActivity/main.swift`,
`Sources/Happybar/Views/ContentView.swift`, `Sources/Happybar/Views/SettingsView.swift`,
`Sources/Happybar/Services/SettingsManager.swift`, `Package.swift`,
`Scripts/install.sh`, `Scripts/connect-ai.py`, `Resources/ai-activity/`,
`README.md`, `docs/superpowers/specs/2026-12-16-gemini-modern-star-design.md`,
`docs/superpowers/plans/2026-12-16-gemini-modern-star.md`.
Commit message: `feat(ai-activity): show agent activity in the notch` with body
summarising banner/mascots/helper/hooks/settings, noting Gemini smooth
gradient star. Do not push unless user asks.
