# Hide Quota Dash When Undetectable — Design

Date: 2026-12-16
Status: Approved by user (remove the `—` amount when quota cannot be detected; keep display when it can)

## Intent

When no quota data is available, the banner's quota column currently
shows a `—` placeholder with a "5 ชม." caption. The user wants that
placeholder gone for Antigravity / Claude / Codex when the amount
cannot be detected, while keeping real amounts displayed whenever
they can be detected (Claude Code statusLine %, Codex rollout %,
Antigravity API % with a valid token, OpenCode tokens).

## Goals

- No quota data → no dash column: the quota column renders nothing,
  so the banner is just mascot + provider + status (+ chat title
  for Antigravity).
- Detectable amounts unchanged: percent branch (remaining % + bar)
  and OpenCode tokens branch render exactly as today.
- Antigravity exception: when the model name is known from the hook
  payload but quota is unavailable (e.g. expired token), show the
  model-name caption alone (no dash, no value, no bar) — the model
  was detected even though the amount was not.
- Gemini (never has quota data) consequently shows no quota column,
  same as the undetectable case for the named providers.

## Non-goals

- No change to quota fetching/detection itself (helper, token gates,
  statusLine, rollout parsing all untouched).
- No settings toggle for this behaviour in v1 (existing
  `showAIQuota` toggle still hides the whole column when off).
- No layout changes elsewhere; banner stays 380×72.

## Constraints

- Change is confined to `quotaColumn` rendering in
  `AIActivityBanner.swift`; monitor stores and posting are untouched.
- Hover-hold behaviour must stay correct: with no column rendered,
  there is nothing to hover (existing onHover/onDisappear wiring on
  the percent branch is unaffected; caption-only antigravity column
  does not need hover-hold since it has no tooltip content beyond
  the model name — keep it simple, no `.help` needed there).
- Dead code left orphaned by removing the dash branch
  (`dashCaption`, `noDataHelp`) is removed only if a grep confirms
  no other callers.

## Design

`quotaColumn` branches become:

1. OpenCode with `tokens5h` → tokens view (unchanged).
2. Percent present → percent view with bar (unchanged).
3. Antigravity with known `modelName` → caption-only text
   (model name, caption2/secondary, single line truncation like
   other captions), no value line, no bar, no help.
4. Otherwise → `EmptyView` (column hidden).

## Verification

- `swift build` clean in touched file.
- Install; screenshots: antigravity event with expired token →
  model caption only, no dash; claude desktop probe event → no quota
  column at all; claude percent sample → % + bar unchanged; opencode
  event → tokens unchanged.
