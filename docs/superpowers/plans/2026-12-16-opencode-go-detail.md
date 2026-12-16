# OpenCode Go Detail Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend the OpenCode banner tooltip with detailed per-model DB usage (input/output/cache/reasoning/steps) and, when a Go personal API key is configured in `opencode.json`, the shared OpenCode Go allowance meters (rolling 5h / weekly / monthly remaining % + resets).

**Architecture:** Helper-side additions in `HappybarActivity/main.swift`: per-model breakdown format extended with reasoning/cache/steps, plus a throttled (60 s cache file) HTTPS GET to the fixed Go usage endpoint using the key read from the user's OpenCode config, posting three packed meter strings. Monitor/banner in `AIActivityBanner.swift` store `goUsage` and render the two-section tooltip. Builds on the per-model plan (sequential, same files); Claude/Codex/Gemini untouched.

**Tech Stack:** Swift 6 (Foundation URLSession + SwiftUI), system `sqlite3` read-only, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-opencode-go-detail-design.md` (exact endpoint, cache, formats, copy — implement from it verbatim)

## Global Constraints

- Go key source only: `provider."opencode-go".options.apiKey` literal in `$XDG_CONFIG_HOME/opencode/opencode.json` else `~/.config/opencode/opencode.json`; skip empty or `{`-prefixed template values. Token is never logged, never posted in userInfo, never written to the cache file.
- Endpoint is the constant `https://opencode.ai/inference/go/v1/usage`; 4 s timeout; fetch at most once per 60 s (cache file `~/Library/Caches/com.dompsk.happybar/go-usage-cache.json`, usage numbers only); failure → cached ≤10 min or omit Go fields entirely.
- Meters validated independently: percent clamped 0…100, ISO8601 dates with/without fractional seconds, `rate-limited` status preserved; unparseable meter dropped, others kept.
- Monitor: for `.opencode` notifications assign `goUsage` (nil when absent/unparseable) before the phase guard, like tokens5h/modelName; other providers never touch it.
- Extended breakdown line format: `"<modelId>\t<input>\t<output>\t<cacheRead>\t<reasoning>\t<steps>"`; headline `tokens5h` stays input+output per current model. Malformed lines are skipped by the parser, never crash.
- Banner layout 380×72 and headline caption/value behaviour from the per-model plan unchanged; Go detail appears only in the tooltip. Claude/Codex/Gemini columns unchanged.
- `swift build` passes with no new warnings in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Credential hygiene:** key read only from the one documented config path, never logged/posted/cached; URL is a constant (no config-supplied host/path); cache file contains numbers/dates only.
- **Throttle correctness:** helper runs per tool event — cache freshness (60 s) and stale limits (10 min) must bound network calls under event bursts; semaphore wait must not exceed the 4 s timeout or deadlock URLSession.
- **Failure silence:** dummy-key 401, missing key, missing cache dir, and malformed JSON all degrade to local-only tooltip with no crash/hang and no stale Go numbers beyond the 10-minute bound.
- **Extended format parsing:** monitor parser tolerates old-format lines (2 fields) and malformed lines without dropping the whole breakdown.
- **Tooltip accuracy:** per-field DB sums match direct CLI computation for the same window; rolling reset uses relative countdown, weekly/monthly localized dates.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift` — extend per-model SQL (reasoning/cache/steps), add config key read, cache read/write, throttled usage fetch, post `go5h`/`goWeekly`/`goMonthly` packed strings.
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — parse/store `goUsage`, extended breakdown parsing, two-section OpenCode tooltip.
- Modify: `README.md` — AI activity section: how to enable Go detail (personal API key in `opencode.json`), fetch throttling, no-key fallback.

## Task 1: Go detail layer (DB detail + usage API)

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: per-model plan's helper queries and `models5h`/`modelName`/`tokens5h` posting; config file above; fixed usage endpoint.
- Produces: notification keys `go5h`, `goWeekly`, `goMonthly` as `"<percentUsed>|<resetsAtEpochSeconds>|<status>"`; monitor `@Published goUsage` (three meters) consumed by the banner tooltip in the same file. No other callers.

- [ ] **Step 1: Helper — extended breakdown + Go usage fetch**

Per spec Design › Helper: extend per-model sums (input/output/cacheRead/reasoning/steps) and line format; add key read, 60 s cache, throttled fetch with 4 s timeout, per-meter validation, packed posting. Token never logged/posted/cached.

- [ ] **Step 2: Monitor + banner — goUsage store and tooltip**

Per spec: parse/store/clear `goUsage` for OpenCode events; parse extended breakdown lines (tolerate old 2-field lines); OpenCode tooltip gains the detailed per-model lines and the Go section (rolling relative countdown, weekly/monthly localized dates, rate-limited wording) exactly per spec copy/format.

- [ ] **Step 3: README**

Add the Go-detail enablement subsection per spec Docs (key location, console link concept from spec, throttling/cache behaviour, no-key fallback). Keep existing AI activity text accurate about the new tooltip contents.

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 5: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `README.md`, `docs/superpowers/specs/2026-12-16-opencode-go-detail-design.md`, `docs/superpowers/plans/2026-12-16-opencode-go-detail.md`.
Message: `feat(ai-activity): detailed OpenCode usage and Go allowance in tooltip`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 6: Controller verification — failure paths + numbers**

Install via `Scripts/install.sh`. (a) No key configured (current
machine state): fire OpenCode event → banner shows per-model value +
name, tooltip data present in cache/notification (Go section absent).
(b) Dummy key in a temp `XDG_CONFIG_HOME` config → helper run exits
within timeout, no Go fields, local fields still posted, no hang.
(c) DB detail cross-check: CLI sums per model/field for the 5h window
vs helper-posted breakdown (via banner tooltip screenshot if hover
capture works, else cache/notification inspection). (d) If the user
has added a real key by then: screenshot tooltip Go section.

---
