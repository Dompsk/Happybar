# Liquid Glass Upgrade (macOS 26+ NSGlassEffectView + fallback) — Design

Date: 2026-12-16
Status: Approved by user (implement the markdown plan)

## Intent

Upgrade Happybar's notch panel to macOS Control Center Liquid Glass style:
real `NSGlassEffectView` on macOS 26+, with a high-quality fallback for
macOS 14–15, plus a specular rim stroke and smoked-glass scrim whose
thickness is controlled by the `Glass translucency` slider.

## Goals

1. On macOS 26+: use `NSGlassEffectView` (real Liquid Glass engine) as
   the panel background with a `contentView` carrying the shape mask.
2. Fallback (macOS 14–15): keep `NSVisualEffectView` with `.popover`
   material and `alphaValue = 1.0` (already in place), plus a smoked
   glass tint overlay whose opacity is driven by the clarity slider
   (range 0.18–0.42 of smoked tint, blur stays full-strength).
3. Specular rim: 3D diagonal specular stroke (white 0.28 → 0.06 → 0.20).
4. Inner frost sheen already present.
5. Keep the standard notch shadow.
6. Slider `Glass translucency` controls smoked-tint thickness (blur
   always full, never sharp).
7. Keep `Apply glass on tabs` and `Glass height` sliders unchanged.

## Non-goals

- No changes to mascot/animation/quota/calendar logic.
- No new settings keys (reuse `notchGlassEnabled/Opacity/Height/RimHighlight`).
- No install.sh change.

## Constraints

- `NSGlassEffectView` is `@available(macOS 26.0, *)`; compile-time
  availability via `#available(macOS 26.0, *)` guard, plus runtime
  availability via `NSClassFromString("NSGlassEffectView")`.
- Fallback path must keep working on macOS 14–15 (current minimum).
- `swift build` clean in touched files.

## Design

### NotchGlassBackground (NSViewRepresentable)

Branch on `#available(macOS 26.0, *)`:
- macOS 26+: create `NSGlassEffectView`, set `cornerRadius` (bottom),
  `tintColor` (smoked glass tint from clarity), `style = .regular`,
  `contentView` = a mask view shaped to `NotchShape`/pill.
- macOS 14-15: existing `ShapedVisualEffectView` with `.popover`
  material, alphaValue 1.0, plus the smoked tint is applied by the
  SwiftUI scrim layer (already present).

### ContentView notchShellBackground

- Adjust `lowerTintOpacity` range to 0.18…0.42 (plan's target) by
  mapping clarity 0.20…0.95 → tint 0.42…0.18.
- Keep sheen and specular rim.

### SettingsView

- Rename slider label "Glass translucency" → "Smoked glass tint"
  (optional clarity improvement); range stays 0.20…0.95 controlling
  tint 0.42…0.18.
- Keep "Glass height" and "Apply glass on tabs".

## Verification

- `swift build` clean.
- Install; open panel over text-heavy window; compare with Control
  Center (creamy blur, specular rim, readable text).
- Settings toggles still work.
