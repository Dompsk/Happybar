# Hide Quota Dash Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the `—` quota placeholder: when no quota amount is detectable the banner shows no quota column (Antigravity keeps a model-name-only caption), while detectable amounts render exactly as today.

**Architecture:** Single-file rendering change in `AIActivityBanner.swift`'s `quotaColumn`: replace the dash fallback branch with an antigravity-model-caption-only branch and an `EmptyView` fallback; delete orphaned dash helpers.

**Tech Stack:** Swift 6, SwiftUI, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-hide-quota-dash-design.md` (branch order and caption rules — implement from it verbatim)

## Global Constraints

- Branch order: OpenCode tokens → percent (with bar) → antigravity model-name caption-only → nothing.
- No fetching/detection changes: helper, monitor stores, quota plumbing, and other providers' rendering byte-identical outside the dash branch removal.
- No new settings keys; existing `showAIQuota` gate unchanged.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched file (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Orphaned code:** `dashCaption`/`noDataHelp` removed only after confirming no remaining callers (grep); a missed caller must be handled, not left dead.
- **Antigravity caption-only:** shows model name with existing truncation style, no value/bar/help; absent model name falls through to hidden column.
- **Percent/tokens regressions:** bar and token layouts byte-identical to before (no accidental branch reordering).

---

## File Structure

- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — `quotaColumn` branch replacement + orphaned-helper cleanup.

## Task 1: Hide quota column when undetectable

**Files:**
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`

**Interfaces:**
- Consumes: existing `monitor.tokens5h`, `percent` (remaining-derived), `monitor.modelName`, `activity.provider`.
- Produces: no API changes; rendering-only.

- [ ] **Step 1: Replace dash branch**

Per spec Design: antigravity+modelName → caption-only text; otherwise `EmptyView`. Grep-confirm and remove orphaned `dashCaption`/`noDataHelp` if now unused (keep any still referenced elsewhere).

- [ ] **Step 2: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*AIActivityBanner|Build complete"`
Expected: `Build complete!`, no new AIActivityBanner warnings.

- [ ] **Step 3: Commit (implementer)**

Stage exactly: `Sources/Happybar/Views/AIActivityBanner.swift`, `docs/superpowers/specs/2026-12-16-hide-quota-dash-design.md`, `docs/superpowers/plans/2026-12-16-hide-quota-dash.md`.
Message: `fix(ai-activity): hide quota placeholder when amount is undetectable`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 4: Controller verification — three banner states**

Install via `Scripts/install.sh`. (a) Antigravity event (expired
token): model-name caption only, no dash. (b) Claude Code percent
sample: % + bar unchanged. (c) Claude desktop probe appends: banner
with no quota column. (d) OpenCode event: tokens unchanged.

---
