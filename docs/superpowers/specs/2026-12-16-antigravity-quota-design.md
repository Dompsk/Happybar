# Antigravity Quota Remaining — Design

Date: 2026-12-16
Status: Approved by user (Approach A: opportunistic API pull when the local OAuth token is valid)

## Intent

Antigravity activity shows in the banner, but its quota column is
always `—`. The user asked why the remaining quota is not shown.
Root cause: the Antigravity integration (previous plan) deliberately
posted no quota fields, and no local quota source was known then.

Research on this machine (2026-12-16):

- The live quota API for Antigravity 2.x is
  `POST https://daily-cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary`
  with body `{"project":"aicode-consumers"}` and a Google OAuth access
  token. It returns pooled dual-window buckets under `groups[].buckets[]`:
  `gemini-5h`, `gemini-weekly`, `3p-5h`, `3p-weekly`, each with
  `remainingFraction`, `resetTime`, and a `disabled` flag (a 5h bucket
  is `disabled` when its weekly pool is exhausted). There is no daily
  bucket in this schema.
- `~/.gemini/oauth_creds.json` currently holds an access token whose
  `expiry_date` has passed; a live read-only POST with it returned 401.
  Antigravity's own fresh token lives in encrypted Keychain storage
  that the helper cannot read. Gemini CLI use refreshes
  `oauth_creds.json`, so the file's token is sometimes valid.

## Goals

- When a still-valid access token exists in `oauth_creds.json`, the
  banner's Antigravity quota column shows the remaining % of the
  relevant 5-hour pool (Gemini pool for Gemini models, 3p pool for
  Claude/GPT models) with the existing reset-countdown tooltip, plus
  the weekly remaining % in the tooltip.
- When the token is expired/missing or the fetch fails, behaviour is
  exactly today's: antigravity quota column `—`, no errors, no hangs.
- Fetching is throttled like the Go layer (claim-before-fetch under a
  cross-process lock, 60 s throttle, ≤10 min stale fallback) so hook
  events never spam Google's endpoint.

## Non-goals

- No token refresh flow (no client secret handling), no Keychain
  reading, no credential storage beyond reading the existing file.
- No per-model quotas (pools are shared by design); no daily bucket
  (the API has none — 5h + weekly only).
- No changes to activity/phase handling, mascot, or other providers.

## Constraints

- Token source: `access_token` string in `~/.gemini/oauth_creds.json`
  only. Skip fetching entirely when `expiry_date` (ms epoch) is in the
  past. Token is never logged, posted in notifications, or written to
  any cache file.
- Endpoint is the constant HTTPS URL above; POST with
  `Content-Type: application/json`, `Authorization: Bearer <token>`,
  `User-Agent: antigravity/2.24.0 Darwin/arm64`; 4 s timeout; at most
  one fetch per 60 s across helper processes via a lock+claim cache in
  `~/Library/Caches/com.dompsk.happybar/` (separate `agy-*` files;
  numbers/dates/status only, generation-checked publish like the Go
  layer).
- Bucket parsing: `remainingFraction` missing + `resetTime` present →
  remaining 0 (proto3 omission means exhausted); `disabled == true` →
  remaining 0 regardless of fraction; percent clamped 0…100; invalid
  date drops that meter only.
- Pool selection from the hook payload `modelName` (lowercased):
  contains `claude` or `gpt` → 3p buckets; otherwise (incl. missing)
  → gemini buckets.
- Posted fields reuse existing plumbing: `used` (= 100 − remaining% of
  the 5h bucket, rounded like other providers) and `reset` (epoch
  seconds) feed the monitor quota store unchanged; weekly meter posts
  as packed `agyWeekly` = `"<percentUsed>|<resetsAtEpoch>|<disabled 0/1>"`.
- Monitor: for `.antigravity` notifications, `agyWeekly` is assigned
  (nil when absent/unparseable) alongside the existing quota handling;
  other providers never touch it.

## Design

### Helper (`Sources/HappybarActivity/main.swift`, antigravity branch)

1. Read token file; if token missing or `expiry_date <= now`, skip
   fetching (still post activity fields; clear quota by omission —
   monitor's existing per-session quota expiry handles display).
2. Else `agyUsage(modelName:)` with the lock/claim/cache pattern
   mirroring the Go layer:
   - Fresh cache (≤60 s) → return it.
   - Under lock: reread, fresh-clock checks; claim by persisting
     `attemptedAt` before networking; fetch outside the lock;
     publish only if `attemptedAt` still equals the claim.
   - Failure → ≤10 min cached meters or nil.
3. Parse buckets, select pool by modelName, compute:
   - 5h remaining% → `notice["used"]`, `notice["reset"]`.
   - Weekly → `notice["agyWeekly"]` packed string.
4. Stdout contract unchanged (exactly one JSON object per event).

### Monitor + banner (`AIActivityBanner.swift`)

- `@Published private(set) var agyWeekly: (usedPercent: Int, reset: Date, disabled: Bool)?`,
  assigned on every accepted antigravity notification (nil when absent).
- Antigravity quota tooltip (percent branch): existing
  used%/reset-countdown text plus, when `agyWeekly` exists, a second
  line: weekly remaining % (or "เต็มแล้ว" when disabled) with its
  localized reset date. Dash branch unchanged when no quota at all.

## Verification

- `swift build` clean in touched files.
- Helper shell tests: expired-token file → no fetch attempted (fast
  exit, activity still posted, stdout exact); dummy future-expiry
  token → exactly one throttled fetch attempt pattern (401 tolerated,
  cache holds only attemptedAt/meters-if-any, token absent from cache
  files); burst of parallel helpers → single claim.
- Install; simulated antigravity event with the real (expired) token →
  banner shows activity with `—` (no regression, no crash/hang).
- If the token later becomes valid (e.g. after Gemini CLI use), banner
  shows remaining %; weekly line appears in tooltip (manual check).
