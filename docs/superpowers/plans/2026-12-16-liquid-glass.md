# Liquid Glass Upgrade Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade the notch panel to macOS Control Center Liquid Glass style: real `NSGlassEffectView` on macOS 26+, high-quality fallback for 14–15, plus specular rim + smoked-glass scrim.

**Architecture:** Branch `NotchGlassBackground` on `#available(macOS 26.0, *)` to use `NSGlassEffectView` (real Liquid Glass engine) as the panel background, keeping the existing `ShapedVisualEffectView` (`.popover` material, alpha 1.0) as the fallback. Adjust the scrim opacity range to 0.18–0.42 and relabel the slider to reflect smoked-tint control.

**Tech Stack:** Swift 6, SwiftUI/AppKit, macOS 14+ (26+ for glass effect).

**Spec:** `docs/superpowers/specs/2026-12-16-liquid-glass-design.md` (exact values — implement from it verbatim)

## Global Constraints

- `NSGlassEffectView` is `@available(macOS 26.0, *)`; use `#available(macOS 26.0, *)` guard with runtime `NSClassFromString` check.
- Fallback path must keep working on macOS 14–15 (current minimum target).
- Scrim opacity range: 0.18…0.42 (mapping clarity 0.20…0.95 → tint 0.42…0.18).
- No new settings keys; reuse existing `notchGlassEnabled/Opacity/Height/RimHighlight`.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **macOS 26+ path correctness:** NSGlassEffectView created with cornerRadius/tintColor/style/contentView; fallback still works on 14–15.
- **Scrim range:** 0.18…0.42 mapping, blur stays full strength.
- **Specular rim:** diagonal specular stroke unchanged (already implemented).
- **No layout/feature regressions:** panel expands/collapses, tabs, glass toggle still work.

---

## File Structure

- Modify: `Sources/Happybar/Views/NotchGlassBackground.swift` — branch on macOS 26 for NSGlassEffectView.
- Modify: `Sources/Happybar/Views/ContentView.swift` — scrim opacity range 0.18…0.42.
- Modify: `Sources/Happybar/Views/SettingsView.swift` — slider label "Smoked glass tint", range stays 0.20…0.95.

## Task 1: Liquid Glass upgrade

**Files:**
- Modify: `Sources/Happybar/Views/NotchGlassBackground.swift`
- Modify: `Sources/Happybar/Views/ContentView.swift`
- Modify: `Sources/Happybar/Views/SettingsView.swift`

**Interfaces:**
- Consumes: existing `NotchGlassBackground` representable API (`usePillMode`, `topCornerRadius`, `bottomCornerRadius`, `clarity`).
- Produces: same API; on macOS 26+ uses NSGlassEffectView internally.

- [ ] **Step 1: NSGlassEffectView branch in NotchGlassBackground**

Per spec Design › NotchGlassBackground: branch on `#available(macOS 26.0, *)`, create NSGlassEffectView with cornerRadius/tintColor/style/contentView (shaped mask view); fallback path unchanged for 14–15.

- [ ] **Step 2: Scrim opacity range in ContentView**

Per spec Design › ContentView: map clarity 0.20…0.95 → tint 0.42…0.18 (range 0.18…0.42).

- [ ] **Step 3: Slider label in SettingsView**

Rename "Glass translucency" → "Smoked glass tint"; range stays 0.20…0.95.

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(NotchGlassBackground|ContentView|SettingsView)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 5: Commit (implementer)**

Stage exactly: `Sources/Happybar/Views/NotchGlassBackground.swift`, `Sources/Happybar/Views/ContentView.swift`, `Sources/Happybar/Views/SettingsView.swift`, `docs/superpowers/specs/2026-12-16-liquid-glass-design.md`, `docs/superpowers/plans/2026-12-16-liquid-glass.md`.
Message: `feat(ui): Liquid Glass notch panel (macOS 26+)`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 6: Controller verification — visual comparison**

Install via `Scripts/install.sh`. Open panel over a text-heavy window
on the current macOS; compare creamy blur/specular rim with Control
Center. Toggle glass on/off, adjust smoked-tint slider, verify tabs
still work.

---
