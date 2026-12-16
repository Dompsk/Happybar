# Gemini Animated GIF Star — Design

Date: 2026-12-16
Status: Approved by user (use the provided GIF files directly; random per-phase pick like Claude variants)

## Intent

Replace the Gemini mascot's current smooth gradient sparkle (Canvas-drawn
in `drawGemini`) with the user's own animated pixel-star GIFs, played
as-is instead of redrawn. The two GIFs already exist on this machine in
`~/Downloads`:

- `staffy-starfy.gif` — 200×185, 19 frames, transparent background,
  red-outlined yellow star with an excited open smile.
- `6cc614a6.gif` — 200×200, 24 frames, transparent background,
  small yellow star with squinting happy eyes and pink blush.

This supersedes the drawing method of
`2026-12-16-gemini-modern-star-design.md` (the smooth gradient star
remains in code as a fallback only).

## Goals

- Gemini banner mascot plays the actual GIF animation (NSImageView),
  randomly picking one of the two GIFs per phase change, mirroring
  Claude's variant randomisation (`MascotTimingState.variant`).
- Interrupted state is distinguishable: dimmed (opacity 0.65) and
  tilted −7°, GIF still playing underneath.
- Reduce Motion / Animate-mascots off: animation paused on the first
  frame (`animates = false`).
- Silhouette mode: first frame rendered as a white template tint.
- If a GIF resource is missing from the bundle, fall back to the
  existing Canvas `drawGemini` drawing (unchanged code path).

## Non-goals

- No redrawn pixel star, no face/expression changes, no speed control
  (GIF frame durations are intrinsic to the files).
- No third star GIF (`e4960c1d….gif`, big-eye star) — user asked for the
  two characters only.
- No changes to Claude/Codex/OpenCode mascots, banner layout, settings,
  or quota paths.

## Constraints

- Assets copied into `Resources/ai-activity/` with clean names
  (`gemini-star-red.gif`, `gemini-star-small.gif`); `Scripts/install.sh`
  already copies the whole `ai-activity` directory — no script change.
- GIF playback via `NSViewRepresentable` wrapping `NSImageView`
  (`imageScaling = .scaleProportionallyUpOrDown`, `animates` per
  reduced-motion), sized 32×30 like other mascots.
- The GIF view must NOT live inside the 30 fps `TimelineView` tick
  (would churn SwiftUI updates); the Gemini branch returns before it.
  `updateNSView` must only swap the image when the chosen GIF changes,
  so playback never restarts spuriously.
- Pick rule: `timing.variant % 2` (variant already re-randomised on
  appear and on phase change), 0 → red star, 1 → small star.
- Silhouette: `NSImage.isTemplate = true` first frame with white tint
  via the image view's `contentTintColor`; no animation.
- All rendering stays inside the 32×30 frame; interrupted transform is
  applied by SwiftUI modifiers around the representable.

## Design

### Assets

Copy from `~/Downloads` into `Resources/ai-activity/`:

- `staffy-starfy.gif` → `gemini-star-red.gif`
- `6cc614a6.gif` → `gemini-star-small.gif`

Both verified transparent-background on this machine (corner alpha 0).

### View structure (`AIMascotView.swift`)

- In `body`, before the `TimelineView`: if `provider == .gemini` and at
  least one GIF loads from the bundle, return the GIF branch:
  `AnimatedGIFStarView(name: variant % 2 == 0 ? "gemini-star-red" : "gemini-star-small", animate: !reduceMotion && !silhouetteOnly, template: silhouetteOnly)`
  with `.frame(width: 32, height: 30)` and, for `phase == .interrupted`,
  `.rotationEffect(-7°) .opacity(0.65)` modifiers.
- The existing `.onAppear` / `.onChange(of: phase)` timing modifiers
  stay outside the branch so `variant` still re-randomises per phase
  for both branches.
- `AnimatedGIFStarView: NSViewRepresentable` wrapping `NSImageView`:
  loads `NSImage` by name from bundle subdirectory `ai-activity`
  (cached static like `openCodeImage` pattern); coordinator tracks the
  loaded name + animates/template flags and only reconfigures when
  they change. Template mode sets `image.isTemplate = true` on a copy
  and `contentTintColor = .white`, `animates = false`.
- If neither GIF loads, fall through to the existing Canvas path
  (which includes current `drawGemini`).

### Docs

- README AI activity section: note Gemini now plays animated star GIFs
  (random pick per phase), files in `Resources/ai-activity/`.

## Verification

- `swift build` passes, no new warnings in touched files.
- Install; simulate Gemini events (start/tool/done) → screenshots show
  the animated star GIFs (different frames across captures), random
  pick varies between phases over repeated fires, interrupted dimmed.
- Settings Animate-mascots off → Gemini shows a static first frame.
- Bundle check: both GIFs present in the installed app resources.
