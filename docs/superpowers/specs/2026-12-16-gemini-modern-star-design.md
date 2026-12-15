# Gemini Modern Star — Design

Date: 2026-12-16
Status: Approved by user (Approach A)

## Intent

The Gemini mascot in the AI Activity notch banner currently renders as a stepped
pixel 8-point star (ice-blue stacked boxes) with `+`-shaped corner sparkles.
It reads chunky/retro and its per-phase motion differs only slightly
(slow breathe vs spin vs settle), so Gemini does not stand out from the other
pixel mascots (Claude crab, Codex CRT, OpenCode cat).

## Goals

- Replace the pixel star with a smooth, modern 4-point Gemini-style sparkle:
  concave curved points, blue → purple gradient fill.
- Twinkling mini-sparkles around the main star, phase-offset so they shimmer
  independently rather than pulsing in unison.
- Distinct animation per phase, so the state is readable at 32×30 pt:
  - `start` (thinking): slow breathing scale, gradient hue drift, small
    sparkles slowly orbiting the main star.
  - `tool` (working): faster rotation, points rhythmically elongate/shrink,
    denser/faster twinkles.
  - `done`: one pop-scale burst on phase entry, an expanding glow ring, and
    6 mini sparkles radiating outward and fading, then settling back to a
    gentle twinkle.
  - `interrupted`: desaturated grey, smaller, slightly tilted, dim.
- Keep Gemini visually unique in the set: the others stay pixel-art; Gemini
  becomes the smooth modern gradient one.

## Non-goals

- No changes to Claude/Codex/OpenCode mascots.
- No changes to `AIActivityMonitor`, banner layout, settings, hooks, or the
  `HappybarActivity` helper.
- No new assets/images; pure SwiftUI Canvas vector drawing as today.
- No change to the 30 fps `TimelineView`, frame size (32×30), or
  Reduce Motion / silhouette behaviour contracts.

## Constraints

- Drawn inside the existing `Canvas` in
  `Sources/Happybar/Views/AIMascotView.swift` (`drawGemini`), frame 32×30 pt.
- Must respect `reduced` (Reduce Motion or Animate-mascots off): static,
  pretty pose per phase (using existing `staticElapsed` values).
- Must respect `silhouette` mode: all-white shapes, no gradient/glow rings.
- `interrupted` has no continuous timeline (`needsContinuousTimeline == false`),
  so its pose must look right frozen.
- No clipped drawing: orbit/burst radii must fit the 32×30 frame.

## Approaches considered

- **A. Smooth modern gradient sparkle (chosen).** 4-point concave-curve star
  with blue→purple gradient, phase-offset twinkles, orbiting sparkles, and
  per-phase motion (breathe/orbit, spin/pulse, burst-ring, dim-tilt).
  Trade-off: departs from the set's pixel theme — deliberately, to be unique.
- **B. Keep pixel star, polish it.** Anti-aliased stepped rays + glow, same
  phase split. Cohesive with the set, but not modern/distinct enough.
- **C. Neon outline star.** Thin glowing outline. Risky legibility at 32×30.

## Design details (Approach A)

- Main star: parametric 4-point sparkle path (outer radius R, inner radius
  ~0.16R at 45° between points) with quadratic curves bowed toward the centre
  for the concave Gemini look; slight vertical elongation (Gemini's star is
  taller than wide). Filled with a linear gradient (sky blue → violet →
  soft pink highlight) whose angle drifts slowly with time in `start`/`tool`.
  Soft outer glow: same path scaled ~1.35 at low opacity behind the star.
- Twinkles: 4 fixed sparkle positions near the corners (as today) drawn as
  filled 4-point mini-sparkles; scale/opacity from `sin(t·speed + offset)`,
  offset per star. Plus 2 orbiters travelling on an elliptical path around
  the main star (slow in `start`, faster in `tool`).
- Phase motion:
  - `start`: scale `1 + 0.05·sin(t·2.4)`; rotation `4°·sin(t·1.8)`; orbiters
    angular speed 0.9 rad/s; twinkle speed ~3.2.
  - `tool`: continuous rotation `t·55°` (capped visually by symmetry);
    point elongation pulses `sin(t·9)` modulating outer radius ±10%;
    twinkle speed ~7.5, sparkleBoost 1.0; orbit angular speed 2.2 rad/s.
  - `done`: burst progress `p = min(1, t/1.1)`; main star pop
    `1 + 0.18·sin(p·π)`; glow ring radius grows `4 → 14` pt fading out;
    6 radiating mini-sparkles travel outward along fixed angles, shrink and
    fade with `p`; after `p == 1`, gentle twinkle continues.
  - `interrupted`: grey gradient, scale 0.85, rotation −12°, alpha 0.65,
    twinkles off (static pose).
- Center: small white core dot (kept, slightly soft) for the bright centre.

## Verification

- `swift build` passes with no new warnings in `AIMascotView.swift`.
- Install via `Scripts/install.sh`, open Settings → AI Activity, play the
  Gemini Preview, and screenshot-capture the `start` / `tool` / `done`
  phases to visually confirm the new star, twinkles, and burst.
