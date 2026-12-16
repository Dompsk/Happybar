# Gemini GIF Equal Star Size Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the small Gemini star render the same height as the red star in the 32×30 banner slot via a presentation-only 1.47× scale + offset compensation in code.

**Architecture:** Single conditional modifier change in the Gemini GIF branch of `AIMascotView.swift`: when the small GIF is selected, wrap `AnimatedGIFStarView` with `.scaleEffect(1.47)` and `.offset(y: -6)`. No asset, layout, or other-provider changes.

**Tech Stack:** Swift 6, SwiftUI, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-gemini-gif-equal-size-design.md` (measured fill ratios and factors — implement from it verbatim)

## Global Constraints

- Red GIF: no transform (scale 1.0, no offset). Small GIF only: scaleEffect(1.47) + offset(y: -6).
- Slot/layout unchanged (32×30, banner metrics); overflow is visual only via scaleEffect (transparent margins + star tips ≤5pt into side gaps, never over text).
- Pick rule, reduced/silhouette semantics, interrupted modifiers (outermost), both-assets gate, and Canvas fallback all unchanged.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched file (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Scale/offset correctness:** 1.47× derived from measured heights (red ≈28.2pt vs small ≈19.2pt in slot); −6pt offset compensates the small star's +28px canvas-centre bias (amplified ≈6.2pt). Verify arithmetic in code review.
- **Text collision:** enlarged small star tips must not reach title/quota text (10pt gaps); screenshot-verified by controller.
- **Modifier order:** interrupted rotation/opacity remain outermost; scale must not restart GIF playback (SwiftUI transform only, representable updateNSView unchanged).
- **Fallback untouched:** Canvas drawGemini path and missing-asset behaviour unchanged.

---

## File Structure

- Modify: `Sources/Happybar/Views/AIMascotView.swift` — Gemini GIF branch only (conditional scale/offset for the small GIF).

## Task 1: Equalize small star height

**Files:**
- Modify: `Sources/Happybar/Views/AIMascotView.swift`

**Interfaces:**
- Consumes: existing branch selection (`timing.variant % 2`), `AnimatedGIFStarView(name:animate:template:)`.
- Produces: same view API; visual size of small star matched to red star.

- [ ] **Step 1: Apply conditional scale + offset**

In the Gemini GIF branch, when the selected GIF is `gemini-star-small`, add `.scaleEffect(1.47)` and `.offset(y: -6)` to the GIF view (inside the interrupted modifiers). Red GIF unchanged. No other changes.

- [ ] **Step 2: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*AIMascotView|Build complete"`
Expected: `Build complete!`, no new AIMascotView warnings.

- [ ] **Step 3: Commit (implementer)**

Stage exactly: `Sources/Happybar/Views/AIMascotView.swift`, `docs/superpowers/specs/2026-12-16-gemini-gif-equal-size-design.md`, `docs/superpowers/plans/2026-12-16-gemini-gif-equal-size.md`.
Message: `fix(ai-activity): match small star GIF height to red star`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 4: Controller verification — visual size match**

Install via `Scripts/install.sh`. Fire Gemini events repeatedly until
both GIFs have appeared on screen; screenshots show both stars at
matching heights (~28pt), small star tips not overlapping title/quota
text. Optionally measure star bbox heights in captures with PIL and
confirm within ~2pt of each other. Reduced-motion spot-check unchanged.

---
