# Antigravity Quota Remaining Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show Antigravity's remaining 5-hour quota % (and weekly % in the tooltip) in the banner whenever the locally stored Google OAuth token is still valid, degrading silently to `—` when it is not.

**Architecture:** Helper-side addition in the existing antigravity branch of `HappybarActivity/main.swift`: throttled, lock+claim-cached POST to the fixed `retrieveUserQuotaSummary` endpoint using the `oauth_creds.json` access token (skipped when expired), posting the current pool's numbers through the existing `used`/`reset` quota plumbing plus a packed `agyWeekly` string. Monitor/banner gain an `agyWeekly` value and one extra tooltip line. No other provider changes.

**Tech Stack:** Swift 6 (Foundation URLSession + SwiftUI), macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-antigravity-quota-design.md` (endpoint, bucket rules, cache/lock pattern, copy — implement from it verbatim)

## Global Constraints

- Token source only: `access_token` in `~/.gemini/oauth_creds.json`; skip fetching when `expiry_date` (ms) is past. Token never logged, posted, or written to cache files.
- Endpoint constant `https://daily-cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary`, POST `{"project":"aicode-consumers"}`, Bearer auth, UA `antigravity/2.24.0 Darwin/arm64`, 4 s timeout; throttle via cross-process lock + claim-before-fetch + generation-checked publish (mirror the Go layer pattern), cache `agy-usage-cache.json`/`agy-usage.lock` in `~/Library/Caches/com.dompsk.happybar/` (numbers/dates/status only), ≤10 min stale fallback.
- Bucket semantics: `disabled == true` → remaining 0; missing `remainingFraction` with `resetTime` present → remaining 0; percent clamped 0…100 (rounded as other providers); unparseable meter dropped independently.
- Pool by payload `modelName`: contains `claude`/`gpt` → 3p buckets, else gemini buckets. Posted `used` = 100 − remaining% of the 5h bucket; `agyWeekly` = `"<percentUsed>|<resetsAtEpoch>|<disabled 0/1>"`.
- Monitor: `agyWeekly` assigned (nil when absent) on every accepted antigravity notification before the phase guard; other providers never touch it. Banner layout/headline unchanged; weekly line only in tooltip.
- Stdout contract for antigravity events unchanged (exactly one JSON object, exit 0).
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Credential hygiene:** token read only from the documented file/expiry gate, never logged/posted/cached; fixed URL/UA; failure paths cannot leak it into notifications or cache contents.
- **Throttle correctness under bursts:** claim-before-fetch under lock with fresh-clock checks (the Go layer's round-2 lesson applies — entry-time clocks must not judge under-lock freshness).
- **Pool selection:** modelName substring rules match spec; missing modelName defaults to gemini pool; disabled weekly forces 5h remaining 0.
- **Graceful degradation:** expired/missing token, 401, timeout, malformed JSON, unwritable cache → activity still posts, quota fields absent, no hang beyond timeout, exit 0 with correct stdout.
- **Monitor clearing:** agyWeekly nil-assignment on antigravity events lacking the field; percent branch tooltip gains weekly line only when present.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift` — antigravity quota fetch (token read/expiry gate, lock+claim cache, endpoint POST, bucket parsing, `used`/`reset`/`agyWeekly` posting).
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — `agyWeekly` store + antigravity tooltip weekly line.

## Task 1: Antigravity quota fetch + display

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`

**Interfaces:**
- Consumes: antigravity hook payloads (incl. `modelName`); `~/.gemini/oauth_creds.json`; existing Go-layer lock/claim cache pattern in the same file.
- Produces: notification keys `used`/`reset` (existing quota plumbing) and `agyWeekly` packed string for antigravity events; monitor `agyWeekly` consumed by the banner tooltip in the same file.

- [ ] **Step 1: Helper quota fetch**

Per spec Design › Helper: token+expiry gate, lock/claim/cache fetch (mirror Go pattern with fresh under-lock clock), response bucket parsing + pool selection, posting `used`/`reset`/`agyWeekly`. Activity posting and stdout contract unchanged on every failure path.

- [ ] **Step 2: Monitor + tooltip weekly line**

Per spec Design › Monitor/banner: store/clear `agyWeekly` on antigravity notifications; append the weekly line to the antigravity percent-branch tooltip when present (remaining % or เต็มแล้ว when disabled, localized reset date).

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 4: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `docs/superpowers/specs/2026-12-16-antigravity-quota-design.md`, `docs/superpowers/plans/2026-12-16-antigravity-quota.md`.
Message: `feat(ai-activity): show Antigravity five-hour quota remaining`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 5: Controller verification — token paths + banner**

Install via `Scripts/install.sh`. (a) Current expired token: helper
exits fast with correct stdout, no quota posted, banner activity
shows `—`. (b) Dummy future-expiry token in a temp HOME config:
exactly-throttled single fetch attempt pattern (401 tolerated),
cache contains no token. (c) Parallel burst x4 → single claim (cache
attemptedAt only). (d) Simulated antigravity events → banner shows
Antigravity activity; quota shows remaining % only if a valid token
exists at test time (expected `—` on this machine today).

---
