# Five-Hour Quota Remaining — Design

Date: 2026-12-16
Status: Approved by user (Approach A)

## Intent

The AI Activity banner shows quota as "used %" for the five-hour window,
but only when data happens to flow, and two providers always show `—`.
The user wants the **remaining** quota for each agent, as real as each
client's local data allows:

- Claude Code and Codex have a real five-hour rate-limit window locally.
- OpenCode has no five-hour quota locally, but per-session token totals
  exist in its database.
- Gemini CLI has no usable local usage source on this machine (and its
  quota model is per-day requests, not a five-hour token window).

## Findings (verified on this machine, 2026-12-16)

- **Claude:** `~/.claude/settings.json` statusLine runs
  `HappybarActivity claude-status`; a simulated statusline payload with
  `rate_limits.five_hour{used_percentage, resets_at}` made the helper
  print the quota correctly. Plumbing works.
- **Codex:** rollout JSONL contains `token_count` records with
  `rate_limits.primary{used_percent, window_minutes: 300, resets_at}`
  (latest sample: 92% used). The helper reads this only via
  `event["transcript_path"]`; if a hook payload omits it, quota is lost.
- **OpenCode:** `~/.local/share/opencode/opencode.db` table
  `session_v2` has per-session `tokens_input`, `tokens_output`,
  `tokens_reasoning`, `tokens_cache_read/write`, `cost`, and
  `time_updated` (ms epoch). Sessions updated in the last 5 h currently
  sum to ≈2.9M input+output tokens. No provider quota exists locally.
- **Gemini:** no usage files found under `~/.gemini` (only install logs);
  nothing reliable to read.

## Goals

- Claude/Codex: banner right column shows **remaining %** of the 5-hour
  window (`100 − used`), caption "คงเหลือ / 5 ชม.", tooltip with used %
  and time until reset.
- Codex: find the rollout by `session_id` when `transcript_path` is
  missing, so the number appears reliably.
- OpenCode: banner shows approximate tokens used in the last 5 hours
  (sessions updated in the window), formatted compactly (e.g. `2.9M`),
  caption "tokens / 5 ชม.", tooltip disclosing it is a local estimate,
  not provider quota.
- Gemini: unchanged `—`, with a tooltip saying it does not report a
  five-hour quota.
- Claude statusLine text switches to remaining % for consistency
  (`5h · NN% left`).

## Non-goals

- No fabricated percentage for OpenCode/Gemini (no invented denominators).
- No network/API calls to providers, no credential use. All data is local
  files the clients already wrote.
- No settings changes: the existing "Show five-hour quota" toggle gates
  the whole right column as today.
- No change to banner layout, mascot animation, or event/phase handling.

## Constraints

- Helper stays Foundation-only Swift; OpenCode DB read via the system
  `/usr/bin/sqlite3` CLI in read-only URI mode, failing silently to "no
  value" on any error (missing binary/DB, locked, parse failure).
- OpenCode window: sliding 5 hours (18 000 s) on `session_v2.time_updated`
  (ms epoch ≥ cutoff); sum is `tokens_input + tokens_output` only
  (excludes reasoning/cache tokens) — disclosed in tooltip.
- DB path: `$XDG_DATA_HOME/opencode/opencode.db` if set, else
  `~/.local/share/opencode/opencode.db`.
- DistributedNotification userInfo numbers may arrive as `NSNumber`;
  monitor must accept both `Int` and `NSNumber`.
- Quota values already stored per provider/session keep the existing
  reset-time expiry cleanup.

## Design

### Helper (`Sources/HappybarActivity/main.swift`)

- Codex rollout lookup: `codexWindow(transcriptPath:sessionID:)`.
  1. If `transcript_path` exists, current tail-read behaviour.
  2. Else search `~/.codex/sessions/` (enumerate date subdirectories,
     newest files first) for a filename containing the session id;
     read its tail the same way. No match → nil.
- OpenCode tokens: `opencodeTokens5h() -> Int64?` runs
  `/usr/bin/sqlite3 "file:<db>?mode=ro" "SELECT COALESCE(SUM(tokens_input+tokens_output),0) FROM session_v2 WHERE time_updated >= <cutoffMs>;"`,
  parses a single integer line. Only for `opencode` source, on every
  event (cheap indexed-ish scan over session rows). Adds
  `notice["tokens5h"]` when non-nil.
- Claude statusLine print: `5h · <remaining>% left` where
  remaining = 100 − used (rounded like today).

### Monitor (`Sources/Happybar/Views/AIActivityBanner.swift`)

- Add `@Published private(set) var tokens5h: Int64?`; `receive()` stores
  it whenever `info["tokens5h"]` is present (before the phase guard,
  same spot as quota storage), accepting `Int` or `NSNumber`.
- Add `remainingPercent: Int?` (= `usedPercent.map { 100 - $0 }`) and
  `quotaReset: Date?` for the current provider/session key.

### Banner view (`AIActivityBanner`)

Right column (still gated by `showAIQuota`), in order:

1. OpenCode with `tokens5h`: compact token text (≥1M → `2.9M`/`12M`,
   ≥1K → `850K`, else grouped decimal), caption "tokens / 5 ชม.",
   help: approximate local estimate disclosure (Thai).
2. Percent quota present: "\(remaining)%" bold, caption
   "คงเหลือ / 5 ชม.", help: "ใช้ไปแล้ว X% · รีเซ็ตใน Y" where Y formats
   the countdown to `resets_at` (e.g. "2 ชม. 14 นาที", under 1 h as
   "45 นาที").
3. No data: "—", caption "5 ชม.", help per provider: Claude/Codex
   waiting-for-data text, OpenCode DB-unavailable text, Gemini
   not-reported text (Thai, matching existing copy style).

## Verification

- `swift build` passes, no new warnings in touched files.
- Helper shell checks: simulated Claude statusline prints remaining %;
  simulated Codex start event carrying only a real recent `session_id`
  (no `transcript_path`) makes the banner show Codex activity with a
  remaining % matching that rollout's `used_percent`.
- Install + simulated events for Claude (statusline sample), Codex
  (session_id-only), OpenCode (plugin-style event) → screenshots of the
  banner right column for all three plus Gemini `—`.
