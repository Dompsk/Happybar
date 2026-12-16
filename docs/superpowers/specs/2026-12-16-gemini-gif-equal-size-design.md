# Gemini GIF Equal Star Size — Design

Date: 2026-12-16
Status: Approved by user (Approach A: height-equalized in code, subagent-driven)

## Intent

The two bundled Gemini star GIFs render at visibly different sizes in
the 32×30 banner slot because their frames have different padding:

- `gemini-star-red.gif` (200×185): star alpha bbox 191×176 (95%×95% fill).
- `gemini-star-small.gif` (200×200): star alpha bbox 188×128 (94%×64%
  fill), with the star sitting low (bbox y 64…192, centre +28px below
  canvas centre).

Fitted into 32×30, the red star is ≈28pt tall while the small star is
≈19pt tall. The user wants the stars the same size.

## Goals

- Small star visually matches the red star's height (≈28pt) when shown.
- No asset modification: adjustment is presentation-only in code.
- No change to pick rule, animation playback, reduced/silhouette
  semantics, layout size, or other providers.

## Non-goals

- No re-cropping/re-encoding of the GIF files.
- No width equalization (small star is wider aspect; height equality
  intentionally lets its side points extend a few points into the
  banner's 10pt side gaps — transparent background, no text collision).
- No changes to the Canvas fallback star.

## Design

In the Gemini GIF branch of `AIMascotView` (the `gemini-star-small`
selection only), wrap `AnimatedGIFStarView` with:

- `.scaleEffect(1.47)` — height ratio 28.2pt ÷ 19.2pt ≈ 1.47, so the
  small star's rendered height equals the red star's.
- `.offset(y: -6)` — compensates the star's below-centre position in
  its canvas (bbox centre +28px × fit scale 0.15 × 1.47 ≈ +6.2pt),
  keeping the enlarged star centred in the slot.

The red GIF gets no transform (scale 1.0). Existing interrupted
`.rotationEffect(-7)` / `.opacity(0.65)` modifiers remain outermost.
SwiftUI `scaleEffect` does not change layout size, so the 32×30 slot
and banner metrics are unchanged; overflow is transparent padding
plus star tips extending ≤5pt into the side gaps.

## Verification

- `swift build` clean in `AIMascotView.swift`.
- Install; fire Gemini events until both GIFs have appeared; screenshots
  show both stars at matching heights inside the banner, small star's
  side tips not touching title/quota text.
- Reduced-motion and silhouette paths unchanged (scale applies to the
  same representable in those modes too).
