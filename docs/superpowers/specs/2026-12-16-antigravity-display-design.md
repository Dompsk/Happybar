# Antigravity Display Enhancements — Design

Date: 2026-12-16
Status: Approved by user (model-name caption + chat title + quota progress bar; subagent-driven with free models)

## Intent

Antigravity activity now shows in the banner, but sparely: provider name,
generic phase status, star GIF, and quota `—`/remaining%. The user
selected three display additions for Antigravity:

1. **Model name in the caption** (from the hook payload's `modelName`).
2. **Chat title** (conversation title from Antigravity's local
   summaries DB) shown in the banner.
3. **Quota progress bar** under the remaining-% value.

## Goals

- Antigravity banner caption shows the current model name (truncated
  safely) instead of the generic window caption when known.
- Banner subtitle shows the conversation title when known (falling
  back to the phase status text), keeping the done-state green tint.
- Percent quota column (all percent providers, incl. Antigravity)
  gains a thin progress bar filled by remaining %, colour-banded
  (green ≥50%, amber ≥20%, red <20%). No bar for token/dash states.
- All new data degrades silently: missing model/title/DB failure →
  today's behaviour exactly. No layout height change (380×72 banner).

## Non-goals

- No changes to activity/phase semantics, quota fetching, mascot,
  pick rules, or other providers' data paths (bar is presentation-only
  in the shared percent branch).
- No settings toggles for the new elements in v1 (model/title/bar
  follow the existing `showAIQuota`-adjacent display; bar only appears
  with a percent value).
- No tokens/steps display for Antigravity (not selected).

## Constraints

- Helper must never block an Antigravity hook: DB lookup for the title
  uses the existing sqlite3 read-only spawn pattern with silent nil on
  any failure; stdout contract and exit 0 unchanged for every event.
- Title string sanitised to one line (newlines → spaces), max 60 chars;
  model name max 48 chars, control characters stripped.
- Monitor fields `modelName` (shared with OpenCode per-model display)
  and `chatTitle` are assigned/cleared on every accepted antigravity
  notification before the phase guard; other providers' assignment
  behaviour unchanged (OpenCode still owns its modelName posting).
- Progress bar: width 52pt, height 4pt, rounded, track white 15%
  opacity; layout height grows by bar+spacing only within the existing
  72pt collapsed banner (screenshot-verified).

## Design

### Helper (`Sources/HappybarActivity/main.swift`, antigravity branch)

- `modelName`: payload `modelName` string (sanitised) → `notice["modelName"]`
  when non-empty. (Also used for pool selection as today.)
- `chatTitle`: sqlite3 CLI read-only query on
  `~/.gemini/antigravity/conversation_summaries.db`:
  `SELECT title FROM conversation_summaries WHERE conversation_id='<escaped>' LIMIT 1;`
  Non-empty result (single-line, ≤60 chars) → `notice["chatTitle"]`.
  Any failure/empty → field omitted.

### Monitor (`AIActivityBanner.swift`)

- `@Published private(set) var chatTitle: String?` — assigned from
  `info["chatTitle"]` (nil when absent) on accepted antigravity
  notifications before the phase guard; other providers untouched.
  (`modelName` published field already exists from the OpenCode
  per-model work; antigravity events now assign it the same way,
  nil when absent.)

### Banner view (`AIActivityBanner`)

- Subtitle line: for `.antigravity`, text is `chatTitle` when present,
  else the existing activity title; done-state green tint retained
  (tint follows phase, not text source). Other providers unchanged.
- Quota caption (percent anddash branches, antigravity only): when
  `modelName` is known, caption becomes the model name (existing
  caption truncation rules apply; no manual shortening list needed
  beyond a 48-char cap from the helper). Otherwise existing captions.
  OpenCode caption behaviour unchanged.
- Progress bar: in the percent branch under caption, `GeometryReader`-
  free fixed 52×4 bar: track white.opacity(0.15), fill width =
  52 × remainingFraction, colour by band above, corner radius 2.
  No bar in token/dash branches.

## Verification

- `swift build` clean in touched files.
- Helper shell tests: antigravity payload with modelName + a real
  conversationId from the local summaries DB → stdout exact, fields
  posted (banner shows model caption + chat title); payload without
  modelName/title → today's captions; malformed DB path (temp HOME
  not applicable — summarised by failure-silence: kill switch via
  bogus DB path is not available, so DB-failure path is code-reviewed
  plus the existing expired-token banner check).
- Install; simulated antigravity events → screenshots: model caption,
  chat-title subtitle, progress bar present only with quota %;
  Claude/Codex percent columns also show the bar (generic branch).
