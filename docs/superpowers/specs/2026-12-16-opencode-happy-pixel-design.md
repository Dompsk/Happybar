# OpenCode Happy Pixel Mascot — Design

Date: 2026-12-16
Status: Approved by user (Approach B, front view)

## Intent

The OpenCode mascot currently shows the pixel Happy sprite
(`Resources/ai-activity/opencode.png`, a blue winged cat) as a static PNG
moved as one piece: gentle bob in `start`, faster bob in `tool`, a small
hop in `done`. Against Claude's four random articulated variants per phase,
OpenCode has almost no pose variety and no readable expression change.

## Goals

- Redraw the character in code as front-facing pixel art closely matching
  the sprite: big blue head, pointed ears with pink inners, small white
  wings behind the body sides, dangling legs/paws, white fang cheek dots.
- Articulated parts that move independently: wings flap around shoulder
  pivots, one paw can wave/paddle, ears wiggle/droop, eyes and mouth change
  per phase (alert/blink → determined → happy closed → sleepy).
- Claude-style variant system: `variant` 0..<4 chosen per phase change,
  4 poses for `start`, 4 for `tool`, 3 for `done`, 1 for `interrupted`.
- Pixel-art look throughout (blocky rects/stepped polygons, no gradients),
  matching the Claude/Codex mascots.

## Non-goals

- No change to Claude/Codex/Gemini drawings, banner, settings, hooks, helper.
- No new image assets. `opencode.png` stays in Resources (install.sh still
  copies it) as the source reference, but the app no longer renders it.
- No side-view pose (user chose front view); no tail (not visible in sprite).
- No sprite frames / PNG editing.

## Constraints

- Same `Canvas`, 32×30 frame, 30 fps `TimelineView`, `staticElapsed` reduced
  poses, and silhouette contract as the other mascots.
- Signature change allowed internally: `drawOpenCode` gains `variant: Int`
  (private function; call site passes `timing.variant` like `drawClaude`).
- Everything must fit 32×30 with hover/tilt offsets; wing tips at full flap
  stay inside the frame.
- `swift build` must pass with no new warnings in `AIMascotView.swift`.

## Approaches considered

- **A. Keep exact PNG sprite, add whole-body variant transforms** (rejected
  by user). Pixel-perfect fidelity, but wings/paws/eyes cannot move
  independently, so poses stay limited to bob/tilt/spin/squash.
- **B. Redraw articulated pixel Happy in Canvas (chosen).** Separate wing,
  paw, ear, eye and mouth pieces animated per phase/variant like Claude's
  pixel crab. Trade-off: hand-drawn blocks approximate the sprite rather
  than copying it pixel-for-pixel; mitigated by matching its palette,
  proportions and identity cues (pink inner ears, white wings, fang dots).
- **C. Additional PNG sprite frames** (rejected). Needs pixel-exact frame
  art we cannot produce reliably; asset churn for the installer.

## Character design (32×30, points, centre 16,15)

Palette sampled from `opencode.png`:

- main blue `#40A3C2` = (0.251, 0.639, 0.761)
- dark blue `#266E82` = (0.149, 0.431, 0.510) — body, chin shade
- deep outline `#114A56` = (0.067, 0.290, 0.337) — face strokes where black is too harsh (eyes/mouth stay black as in sprite)
- wing light `#FFFFFF`, wing shade `#C0B0B4` = (0.753, 0.690, 0.706)
- inner-ear pink `#C07A8A` = (0.753, 0.478, 0.541)
- silhouette: `.white` for every shape, face details omitted.

Geometry (before hover/tilt transforms):

- Wings (behind everything): pivots (9.5, 15.5) left / (22.5, 15.5) right.
  Left wing polygon relative to pivot, pointing left:
  (0,0) → (−6.5,−2.6) → (−8.2,−0.6) → (−5.4,0.4) → (−7.2,2.2) → (−2.8,3.0) → close.
  Right wing mirrors x. Fill wing light; shade: smaller polygon along the
  lower edge in wing shade. Wing rotation = flap angle around pivot.
  At flap 0, tips reach x 1.3 / 30.7 — inside frame.
- Head: rounded rect (7.5, 5.5, 17, 13), radius 3.5, main blue; chin shade
  inset rect (10, 17.0, 12, 1.6) dark blue.
- Ears: left polygon (8.5,7) → (9.5,2.2) → (13.5,5.2) close; inner pink
  (9.8,6.2) → (10.4,3.6) → (12.4,5.4) close. Right ear mirrors around x=16.
  Each ear in its own layer rotated around its base point for wiggle/droop.
- Body: rounded rect (12.5, 18, 7, 5.5), radius 2, dark blue.
- Legs (dangling): front-left (10.8, 21.5, 2.6, 5.5), front-right
  (18.6, 21.5, 2.6, 5.5) — this paw is the waving/paddling one; hind-left
  (13.6, 23, 2.2, 3.8), hind-right (16.2, 23, 2.2, 3.8) in main blue.
  All radius 1.2.
- Face (head interior; eyes centres (12.3, 12.3) / (19.7, 12.3), mouth ≈ (16, 15.3)):
  - `start`: slanted content eyes (black rects 3.2×1.1 rotated ∓14°,
    sprite-like) + small w-mouth (two arcs, lw 1).
  - `tool`: determined eyes (black ovals 3×1.7) + angled brow rects
    (3×0.9, dark blue, rotated ∓22° inward) + flat mouth line (2.6×0.9).
  - `done`: happy closed eyes (∧∧ arc strokes, lw 1.3) + open smile
    (filled dark semicircle ≈3×1.8).
  - `interrupted`: sleepy line eyes (3×0.9 rects) + tiny flat mouth (1.8×0.8).
  - Nose: tiny dark rect (15.6, 14.2, 0.9, 0.8) in all phases.
  - Fang cheek dots: white rects (10.2, 14.6, 1.3, 1.3) and
    (20.5, 14.6, 1.3, 1.3), all phases (identity cue from sprite).
  - Face/pink/fangs omitted in silhouette.

## Animation (variant % 4 for start/tool, % 3 for done; Claude-style wave constants when reduced)

Common outputs per variant: `hoverX`, `hoverY`, `tiltDeg` (whole-cat layer
around centre), `wingFlapDeg` (left +, right mirrored), `rightPawY`,
`earWiggleDeg`, `alpha`, plus phase face choice.

- `start` (thinking):
  0. Gentle hover: flap-first hover, `hoverY = −abs(sin(t·3.2))·1.4`,
     `wing = sin(t·3.2)·18`.
  1. Curious tilt + idea sparkles: `tilt = sin(t·2.6)·7`, right-ear wiggle
     `sin(t·5)·6`, two yellow pixel squares (1.4²) above right ear blinking
     when `sin(t·5) > 0`.
  2. Side drift: `hoverX = sin(t·2.2)·2.2`, `hoverY = −1 + sin(t·3.8)·0.8`,
     asymmetric flap (left `sin(t·5)·16`, right `sin(t·5+0.7)·16` → wing
     params become per-wing angles).
  3. Blink hover: slow flap `sin(t·2.8)·14`, eyes blink
     (`sin(t·2.0) > 0.94` → eye height 0.5), tiny bob.
- `tool` (working):
  0. Fast flight flap: `wing = sin(t·11)·26`, `hoverY = −abs(sin(t·11))·2`,
     front paws paddle alternately (`±sin(t·11)·1.6` on both front legs).
  1. Paw-wave work: right paw `hoverY` on that leg `−max(0,sin(t·9))·3`,
     wing `sin(t·9)·20`, `tilt = sin(t·9)·4`.
  2. Dash lean: constant `tilt = 10°` toward travel, `hoverX = sin(t·6)·2.6`,
     wings swept back (base flap −18 + `sin(t·12)·6`), 3 trailing speed
     lines (rects 3×0.9, wing-shade at 0.7 opacity) on the side opposite
     the current x direction, y = 11/14/17.
  3. Dance wiggle: `tilt = sin(t·8)·9`, `hoverY = −abs(sin(t·8))·1.8`, ears
     wiggle opposite signs `±sin(t·8)·7`, front paws alternate `±1.4`.
- `done`: `p = min(1, t/0.6)` (1 when reduced), happy face always.
  0. Cheer hop: `hoverY = −sin(p·π)·3 − 0.8`, wings spread (flap −24),
     both front paws raised `−2.4`.
  1. Double hop: `hoverY = −abs(sin(p·π·2))·2.4·(1−0.4p)`, flap `sin(t·10)·16`
     settling as p→1 (amplitude ×(1−p·0.6)).
  2. Happy spin: whole-cat rotation `p·360°` around centre + hop
     `−sin(p·π)·2`; ends upright.
- `interrupted`: `hoverY = +1.6`, `tilt = −6°`, wings droop (flap +20),
  ears droop (rotate outward 8°), sleepy face, `alpha = 0.72`.

Reduced motion: every `sin(...)` becomes its constant mid-value as in
`drawClaude` (wave 0.5 etc.), so poses are static per variant; done `p = 1`.

## Wiring

- `AIMascotView.body`: OpenCode always goes through Canvas
  `drawOpenCode(..., variant: timing.variant)`; delete the sprite branch,
  `openCodeSpriteView`, and `openCodeImage`. Gemini/Claude/Codex untouched.
- File doc comment + MARK comment updated to describe the pixel Happy.

## Verification

- `swift build` passes, no new warnings in `AIMascotView.swift`.
- Install, fire simulated OpenCode events (start/tool/done via helper),
  screenshot each phase (repeat tool/done a few times to sample random
  variants), confirm pixel likeness to the sprite and no edge clipping.
