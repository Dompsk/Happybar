# OpenCode Per-Model Token Usage Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the current OpenCode model's name and its precise 5-hour token usage in the banner, with a per-model breakdown in the tooltip, computed from local per-message DB records.

**Architecture:** Helper-side change in `HappybarActivity/main.swift` replacing the session-total token sum with per-message `session_message` queries (current model by session, per-model 5h sums), posting `modelName` + `tokens5h` (now per-model) + `models5h` breakdown string; monitor/banner in `AIActivityBanner.swift` store and render them. Claude/Codex/Gemini paths unchanged.

**Tech Stack:** Swift 6 (Foundation + SwiftUI), system `sqlite3` CLI read-only, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-opencode-per-model-quota-design.md` (exact SQL, window, formats, copy — implement from it verbatim)

## Global Constraints

- No fabricated OpenCode percentage: no limits, no API calls, no credentials, no network. Tokens only, definition = per-message `tokens.input + tokens.output` in the sliding 5 h window (cache/reasoning excluded), disclosed in tooltip.
- DB read via `/usr/bin/sqlite3` `mode=ro` at `$XDG_DATA_HOME/opencode/opencode.db` or `~/.local/share/opencode/opencode.db`; any failure → fields absent and monitor clears previous OpenCode values to `—`.
- SQL string literals for session/model ids escape single quotes by doubling them; numeric cutoff is Int64 arithmetic only.
- `tokens5h` notification semantics change to current-model tokens (all-models total only when current model unknown); monitor fields for OpenCode are reassigned (incl. nil/empty) on every accepted OpenCode notification, before the phase guard.
- Breakdown transfer: `models5h` String of `"<modelId>\t<tokens>"` lines, tokens-desc, max 6.
- Banner stays 380×72; `showAIQuota` gate unchanged; Claude/Codex/Gemini columns unchanged.
- `swift build` passes with no new warnings in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Wrong current model:** latest-assistant-message lookup must return the model actually producing the current session's messages (not a subagent's or a stale one); verify against the DB newest session.
- **Number mismatch:** banner tokens must match a direct CLI computation for the same model/window at the same moment (small drift from ongoing usage allowed).
- **SQL safety/perf:** escaped literals, window index usage, silent nil on locked/missing DB; helper runs per tool event so queries must stay sub-second on the real DB (~12k assistant rows).
- **Stale breakdown:** a later failed/absent-field OpenCode event must clear modelName/breakdown too, not only tokens (extend the quota plan's Finding-1 fix pattern).
- **Caption overflow:** long model ids (e.g. `claude-haiku-5-5 · 5 ชม.`) must truncate safely without breaking the 380pt banner layout.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift` — replace `opencodeTokens5h()` with `opencodeUsage(sessionID:)` per spec queries; post `tokens5h`/`modelName`/`models5h`.
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — monitor stores `modelName` + `models5h` (parse + clear semantics); banner OpenCode branch caption/tooltip per spec; model-shortening helper local to the view.

## Task 1: Per-model OpenCode usage pipeline

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`

**Interfaces:**
- Consumes: existing plugin event JSON (`session_id`); DB schema `session_message(type, session_id, time_created, data)` with `$.model.id`, `$.tokens.input/output`.
- Produces: notification keys `tokens5h` (Int, now per-current-model), `modelName` (String, optional), `models5h` (String lines, optional); monitor `@Published modelName: String?`, `models5h: [(model: String, tokens: Int64)]` consumed by `AIActivityBanner` in the same file.

- [ ] **Step 1: Helper — per-model usage query**

Replace the session-total sum with the spec's three queries and posting logic (current model, per-model sums top 6, currentTokens selection/fallback rules, silent nil on any failure, quote-escaping).

- [ ] **Step 2: Monitor + banner — model name and breakdown**

Store/clear `modelName` and parsed `models5h` for OpenCode notifications (before phase guard); OpenCode caption = shortened current model (strip trailing "-free") + " · 5 ชม." or generic caption; tooltip = breakdown list per spec copy when present, existing unavailable text otherwise.

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `docs/superpowers/specs/2026-12-16-opencode-per-model-quota-design.md`, `docs/superpowers/plans/2026-12-16-opencode-per-model-quota.md`.
Message: `feat(ai-activity): show OpenCode usage per model with model name`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 5: Controller verification — numbers + screenshots**

Install via `Scripts/install.sh`. Pick the newest DB session id + its
model via CLI, compute its precise 5h per-model sum via CLI, fire a
plugin-style event for that session, screenshot the banner (name +
value must match CLI within small drift). Fire with empty
`XDG_DATA_HOME` → column clears to `—`. Spot-check Claude remaining%
still renders.

---
