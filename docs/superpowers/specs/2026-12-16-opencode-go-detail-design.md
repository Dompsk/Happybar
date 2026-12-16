# OpenCode Go Detail (Local Breakdown + Account Usage) — Design

Date: 2026-12-16
Status: Approved by user (Approach C: DB detail + Go API when a key is configured)

## Intent

The per-model OpenCode task (companion spec
`2026-12-16-opencode-per-model-quota-design.md`) shows each model's
5-hour token total. The user also asked to pull the **existing OpenCode
Go** data for a more detailed view, including remaining allowance.

Research findings:

- **Official usage endpoint exists:** `GET https://opencode.ai/inference/go/v1/usage`
  with `Authorization: Bearer <key>` (the same personal/service-account
  key used for Go). Response: `usage.rolling` (5-hour), `usage.weekly`,
  `usage.monthly`, each `{status: "ok"|"rate-limited", percent: Int 0-100
  used, resetsAt: ISO8601}`. All paid Go models draw on one shared
  allowance; the meters are account-level, not per-model.
- **No readable Go key exists on this machine today:** `opencode.json`
  has only an `nvidia` provider key; `auth.json` does not exist; the
  `account` DB table is empty; OpenCode credentials live in Keychain
  ("OpenCode Safe Storage") which a separate helper binary cannot read.
  Authenticated provider keys for OpenCode are conventionally placed at
  `provider.<id>.options.apiKey` in `opencode.json` — the helper will
  read the Go key from there when the user configures one.
- **Richer local detail is available:** per-message records carry
  `tokens.input/output/reasoning`, `tokens.cache.read/write`, and each
  assistant message is one step — enough for a detailed per-model
  breakdown without any network.

## Goals

- Tooltip for OpenCode shows, per model used in the last 5 hours:
  input, output, cache-read, reasoning tokens and step count
  (compact formatting), replacing the totals-only line format.
- When a Go API key is configured in `opencode.json`, the tooltip also
  shows the shared Go allowance: remaining % and reset time for the
  rolling (5-hour), weekly, and monthly meters, with "เต็มแล้ว"
  (rate-limited) when status says so.
- Without a key or on any fetch failure, behaviour is exactly the local
  detail only — silent, no error UI.

## Non-goals

- No per-model remaining-% (Go allowance is shared across models; the
  API meters are account-level by design).
- No credential storage by Happybar: the key is read from the user's
  existing OpenCode config; Happybar never writes it anywhere, never
  logs it, never includes it in notifications. Cache files contain
  usage numbers only.
- No settings UI for the key in v1 (documented in README instead).
- No change to Claude/Codex/Gemini quota paths or banner layout.

## Constraints

- Endpoint is fixed HTTPS `https://opencode.ai/inference/go/v1/usage`;
  no redirects to other hosts are followed for the token (URLSession
  default redirect handling is acceptable only because the URL is a
  constant — implementer must not parametrise host/path from config).
- Key source: `provider."opencode-go".options.apiKey` in
  `$XDG_CONFIG_HOME/opencode/opencode.json` (else
  `~/.config/opencode/opencode.json`), used only when it is a non-empty
  literal not starting with `{` (template/env placeholders are skipped).
- Fetch throttling: helper is invoked per hook event, so it fetches at
  most once per 60 s using a cache file
  `~/Library/Caches/com.dompsk.happybar/go-usage-cache.json`
  (`{fetchedAt, rolling, weekly, monthly}` — no token). Fresh cache is
  posted as-is; stale cache triggers one fetch attempt (4 s timeout);
  failure posts nothing (monitor clears Go fields, local detail stays).
- Date parsing accepts ISO8601 with or without fractional seconds;
  reject non-finite/out-of-range percents (clamp 0…100) and unparseable
  dates per meter independently.
- DB detail queries extend the per-model plan's queries with
  `tokens.reasoning`, `tokens.cache.read`, and `COUNT(*)` steps; the
  `models5h` line format becomes
  `"<modelId>\t<input>\t<output>\t<cacheRead>\t<reasoning>\t<steps>"`.
  The headline `tokens5h` (current model) stays input+output.

## Design

### Helper (`Sources/HappybarActivity/main.swift`)

- `opencodeUsage(sessionID:)` (from the per-model plan) additionally
  selects reasoning/cache/steps per model; breakdown string uses the
  extended line format above.
- `goUsage() -> GoUsage?`:
  1. Read cache file; if `fetchedAt` within 60 s, return it.
  2. Else read key from config (above). Absent → return cache if
     ≤10 min old, else nil.
  3. GET the fixed endpoint with Bearer key, 4 s timeout, semaphore-
     synchronised. On 200 + parseable meters: write cache, return.
     On any failure: return cache if ≤10 min old, else nil.
- For `opencode` events, post `go5h`, `goWeekly`, `goMonthly` each as
  `"<percentUsed>|<resetsAtEpoch>|<status>"` when available (same
  string-packing style as `models5h`); absent otherwise. The token and
  key never enter userInfo.

### Monitor (`AIActivityBanner.swift`)

- Add `@Published private(set) var goUsage: GoUsage?` where GoUsage
  holds the three meters (percent used, reset Date, rateLimited Bool).
- For `.opencode` notifications, assign `goUsage` from the three keys
  on every accepted event (nil when absent/unparseable), before the
  phase guard — same clearing semantics as tokens; other providers do
  not touch it.

### Banner tooltip (OpenCode branch)

Help text becomes multi-section, e.g.:

```
ใช้ไปใน 5 ชม. แยกตามโมเดล (input+output ไม่รวม cache ในยอดรวม):
muse-ember-1.1-free: in 291K · out 67K · cache 25M · reasoning 58K · 149 ครั้ง
glm-5.4: …

OpenCode Go (ใช้ร่วมทุกโมเดล):
5 ชม.: คงเหลือ 70% · รีเซ็ตใน 2 ชม. 14 นาที
สัปดาห์: คงเหลือ 45% · รีเซ็ต จ. 21 ธ.ค. 00:00
เดือน: คงเหลือ 80% · รีเซ็ต 1 ม.ค. 00:00
```

- Detailed per-model line (extended format) replaces the totals-only
  line from the per-model plan; headline value/caption unchanged.
- Rolling meter uses the existing relative countdown style; weekly/
  monthly use localized short date+time. `rate-limited` renders
  "เต็มแล้ว" instead of a remaining %.
- Go section omitted entirely when no Go data (no key/failure).

### Docs

- README AI activity section gains: how to enable Go detail (create a
  personal API key at opencode.ai/console, add it as
  `provider."opencode-go".options.apiKey` in `~/.config/opencode/opencode.json`),
  what the helper fetches/throttles, and that without a key only local
  DB detail is shown.

## Verification

- `swift build` clean in touched files.
- Helper with a dummy key in a temp config → 401 path: no Go fields
  posted, no crash/hang (>4 s), local fields still posted.
- Helper with no key → local detail only (current behaviour).
- If/when the user adds a real key: install, fire OpenCode event,
  screenshot tooltip area is not capturable — verify via banner right
  column unchanged + Go fields present by checking the cache file
  contents (numbers only) and, if feasible, a screenshot of the
  expanded tooltip via mouse hover.
- DB detail numbers cross-checked against direct CLI sums per model.
