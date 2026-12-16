# Antigravity Display Enhancements Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the Antigravity model name in the quota caption, the conversation title in the banner subtitle, and a remaining-quota progress bar in the percent column.

**Architecture:** Helper antigravity branch gains `modelName` posting (payload field, sanitised) and `chatTitle` posting (sqlite3 read-only lookup in conversation_summaries.db by conversationId, silent nil on failure). Monitor stores `chatTitle` (shared `modelName` field reused). Banner: antigravity subtitle prefers chat title, antigravity caption prefers model name, percent branch gains a 52×4 progress bar. No other behaviour changes.

**Tech Stack:** Swift 6 (Foundation helper + SwiftUI), system `sqlite3` CLI read-only, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-antigravity-display-design.md` (exact fields, caps, bar geometry/colours — implement from it verbatim)

## Global Constraints

- Helper stdout/exit contract for antigravity events unchanged (exactly one JSON object, exit 0); DB lookup failures are silent omissions, never blocks beyond the existing spawn pattern.
- Sanitisation: modelName ≤48 chars, control chars stripped; chatTitle single-line (newlines→spaces), ≤60 chars; SQL string literal single-quote escaped by doubling.
- Monitor: `chatTitle` assigned (nil when absent) on every accepted antigravity notification before the phase guard; `modelName` assigned the same way for antigravity (shared published field, OpenCode behaviour unchanged); other providers never touch `chatTitle`.
- Caption: antigravity shows modelName when known (existing truncation), else today's captions; OpenCode caption logic unchanged.
- Progress bar: percent branch only, 52×4pt, track white.opacity(0.15), fill = remaining fraction, colours green ≥50% / amber ≥20% / red <20%, corner radius 2. No bar in token/dash branches. Banner stays 380×72.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Hook safety:** DB lookup can never hang or fail an Antigravity hook (timeout behaviour of the existing sqlite spawn pattern, silent nil, stdout exactly one JSON object).
- **Field clearing:** stale modelName/chatTitle from a previous session/provider must not leak into the next antigravity display (nil assignment on absent fields, antigravity-scoped).
- **Subtitle semantics:** chat title replaces status text only for antigravity; done-green tint follows phase regardless of text source; other providers byte-identical behaviour.
- **Bar geometry:** fill fraction uses remaining% (100−used), clamped 0…1; no layout growth beyond the 72pt banner (screenshot-verified by controller).
- **Caption overflow:** long model names truncate within the existing caps without widening the banner.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift` — antigravity branch posts `modelName` + `chatTitle` (DB lookup).
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — `chatTitle` store, antigravity subtitle/caption choices, progress bar in percent branch.

## Task 1: Antigravity model caption, chat title, quota bar

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`

**Interfaces:**
- Consumes: antigravity payload fields `modelName`, `conversationId`; summaries DB at `~/.gemini/antigravity/conversation_summaries.db`.
- Produces: notification keys `modelName`, `chatTitle` (antigravity only); monitor `@Published chatTitle` + existing `modelName`; banner renders them. No other callers affected.

- [ ] **Step 1: Helper postings**

Per spec Design › Helper: sanitised modelName posting; chatTitle sqlite lookup with escaping/caps/silent failure. Stdout contract untouched.

- [ ] **Step 2: Monitor + banner rendering**

Per spec Design › Monitor/banner: chatTitle store/clear semantics, antigravity subtitle preference, antigravity caption preference, progress bar in percent branch (spec geometry/colours).

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `docs/superpowers/specs/2026-12-16-antigravity-display-design.md`, `docs/superpowers/plans/2026-12-16-antigravity-display.md`.
Message: `feat(ai-activity): show Antigravity model, chat title, and quota bar`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 5: Controller verification — fields + screenshots**

Install via `Scripts/install.sh`. Helper shell tests with sample
antigravity payloads (modelName present/absent, real conversationId
from summaries DB vs bogus id): stdout/exit exact, fields posted.
Simulated antigravity events → screenshots: model-name caption,
chat-title subtitle, progress bar visible with %. Claude sample →
bar also renders in percent branch; OpenCode tokens branch has no bar.

---
