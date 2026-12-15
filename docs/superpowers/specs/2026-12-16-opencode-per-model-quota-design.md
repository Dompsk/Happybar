# OpenCode Per-Model Token Usage — Design

Date: 2026-12-16
Status: Approved by user (Approach A: local DB breakdown, no fabricated %)

## Intent

The OpenCode quota column currently shows one aggregate number (tokens
from sessions updated in the last 5 hours, cache-inclusive session
totals). The user wants OpenCode usage broken down **by model**, with
the current model's name shown, and used vs remaining amounts.

Research on this machine established:

- Per-message records in `opencode.db` (`session_message`, type
  `assistant`) carry `model.id`, `tokens.input/output`, and a ms
  `time_created`, so a precise sliding 5-hour per-model sum is computable
  locally (e.g. now: muse-ember ≈358K, glm-5.4 ≈230K, kimi ≈198K,
  haiku ≈34K, input+output, cache excluded).
- There is **no local quota limit** for OpenCode models: `cost` is
  recorded as 0 for opencode-go usage, and no ceiling exists in local
  data. A remaining-% cannot be computed honestly from local data, and
  the user approved not fabricating one (no provider API/credential use).

## Goals

- Helper computes, from the local OpenCode DB (read-only):
  1. the current session's model (latest assistant message in that session),
  2. that model's precise 5-hour token usage (input+output, per-message),
  3. the per-model breakdown for all models used in the window (top 6).
- Banner OpenCode column shows the current model's compact token value
  and its shortened model name; tooltip lists every model's usage.
- When the session's model is unknown yet (no assistant message), fall
  back to the all-models total with the generic caption.
- On DB failure the fields are absent and the monitor clears previous
  values (extending the stale-clear fix from the quota plan), showing `—`.

## Non-goals

- No remaining-% for OpenCode (no denominator exists locally); no network
  calls, no account tokens, no hard-coded plan limits.
- No changes to Claude/Codex/Gemini quota paths, banner layout (380×72),
  mascot animation, settings, or the `showAIQuota` gate.
- No cost/$ display (recorded cost is 0 for opencode-go).

## Constraints

- Helper remains Foundation + system `sqlite3` (`mode=ro`), failing
  silently to absent fields on any error; session/model strings are
  local data but SQL string literals must escape single quotes (`''`).
- Window: `time_created >= (now − 18000) * 1000` (ms epoch) over
  `session_message` rows with `type='assistant'`.
- Token definition changes from the previous session-total sum to
  per-message `tokens.input + tokens.output` (cache read/write and
  reasoning excluded, matching `opencode stats`). The displayed number
  will drop versus the cache-inclusive session sum; tooltip discloses
  the definition.
- Breakdown transfer format in the notification userInfo: `models5h` as
  one String of lines `"<modelId>\t<tokens>"`, ordered by tokens desc,
  max 6 lines. `modelName` is the current session's full model id.
  `tokens5h` semantics become "tokens for `modelName` (or all models
  when modelName is nil)".

## Design

### Helper (`Sources/HappybarActivity/main.swift`)

Replace `opencodeTokens5h()` with `opencodeUsage(sessionID:) -> (currentModel: String?, currentTokens: Int64, breakdown: [(String, Int64)])?`:

Queries (single sqlite3 invocation per query is acceptable; three small queries):

1. Current model:
   `SELECT json_extract(data,'$.model.id') FROM session_message WHERE type='assistant' AND session_id='<sid-escaped>' ORDER BY time_created DESC LIMIT 1;`
2. Per-model sums:
   `SELECT json_extract(data,'$.model.id') AS m, COALESCE(SUM(json_extract(data,'$.tokens.input')+json_extract(data,'$.tokens.output')),0) AS t FROM session_message WHERE type='assistant' AND time_created >= <cutoffMs> AND m IS NOT NULL GROUP BY m ORDER BY t DESC LIMIT 6;`
3. `currentTokens` = the breakdown entry matching current model, else
   the sum of all breakdown entries (which equals the all-models total
   when ≤6 models; when >6 models, still use the current model's own
   entry if present, else sum of returned entries — tooltip shows the
   same top-6 list so numbers stay consistent with what is displayed).

Post `tokens5h` (currentTokens), `modelName` (when known), and
`models5h` (joined lines) for `opencode` source events only.

### Monitor (`Sources/Happybar/Views/AIActivityBanner.swift`)

- Add `@Published private(set) var modelName: String?` and
  `@Published private(set) var models5h: [(model: String, tokens: Int64)]`.
- In `receive()`, for `.opencode` notifications assign all three
  (tokens5h, modelName, models5h) from optionals — nil/empty when
  absent or unparseable — before the phase guard (extends the
  stale-clear behaviour; Claude/Codex events do not touch them).
- Parse `models5h` string: split lines, then `\t`, Int64 value.

### Banner view

OpenCode branch of the right column:

- Value: existing `compactTokens(tokens5h)`.
- Caption: shortened model name + window when known, e.g.
  "muse-ember · 5 ชม."; otherwise existing "tokens / 5 ชม.".
  Shortening: strip a trailing "-free" suffix only (full id stays in
  tooltip). Caption is single-line truncation-safe.
- Help tooltip: when breakdown is non-empty:
  "ใช้ไปใน 5 ชม. แยกตามโมเดล (input+output ไม่รวม cache):\n<modelId>: <compact>\n…"
  with the current model first? Keep tokens-desc order from helper.
  When empty: existing unavailable text.

## Verification

- `swift build` passes, no new warnings in touched files.
- Install; fire OpenCode event with a real recent DB session id →
  screenshot shows that session's model name + tokens matching a direct
  sqlite3 CLI computation for the same model/window (± small drift).
- Fire with empty `XDG_DATA_HOME` → column clears to `—`.
- Claude/Codex/Gemini screenshots unchanged from previous verification.
