# Antigravity Activity Support — Design

Date: 2026-12-16
Status: Approved by user (Approach A: fifth provider, reuse Gemini star mascot; mascot/animation unchanged)

## Intent

When the user works in Google Antigravity (IDE/App/CLI, all installed on
this machine and actively used), the Happybar notch banner never shows
Antigravity activity. Root cause (verified):

- Happybar integrates only Claude Code, Codex, Gemini CLI, and OpenCode.
- Antigravity hooks live in `~/.gemini/config/hooks.json` (all three
  surfaces share it), which does not exist yet and is never written by
  `Scripts/connect-ai.py`.
- The `settings.json` hooks already installed are Gemini-CLI-only
  (`BeforeAgent`/`BeforeTool`/`AfterAgent`); Antigravity does not read them.
- The helper has no `antigravity` provider case and Antigravity's hook
  payload schema differs (`conversationId`, nested `toolCall.name`,
  event names `SessionStart`/`PreInvocation`/`PreToolUse`/`Stop`).

Antigravity does support command hooks with JSON stdin/stdout, so the
same helper-driven pattern as the other providers works.

## Goals

- Antigravity activity appears in the banner as provider "Antigravity",
  reusing the Gemini animated star GIFs (random pick per phase).
- `Scripts/connect-ai.py` installs global Antigravity hooks into
  `~/.gemini/config/hooks.json` (merged, preserving existing entries):
  `PreInvocation` → start, `PreToolUse` (matcher `*`) → tool,
  `Stop` → done/interrupted. `SessionStart` also maps to start;
  `PostInvocation`/`PostToolUse` are answered but not posted.
- Helper answers every Antigravity hook correctly on stdout so it can
  never block or alter Antigravity behaviour: `PreToolUse` →
  `{"decision":"allow"}`; all other events → `{}`.
- Tool names from Antigravity (`run_command`, `view_file`,
  `write_to_file`, `grep_search`, …) map to the existing Thai activity
  titles.
- Settings "Agents" list gains Antigravity automatically (toggle +
  Preview), quota column shows `—` (no quota source, like Gemini).

## Non-goals

- No new mascot artwork and no animation changes (user confirmed the
  current animation is fine).
- No Antigravity quota (none is available locally).
- No workspace-level `.agents/hooks.json` writing (global only, like the
  other providers' user-level installs).
- No changes to Claude/Codex/Gemini/OpenCode paths.

## Constraints

- Helper stdout for Antigravity events must be exactly one JSON object
  (hooks parse stdout; the Claude statusLine print behaviour must not
  leak into these events — print only the hook response).
- Hook command timeout 10s in hooks.json (helper is fast; local-only).
- Payload parsing must tolerate missing fields (nil-safe like existing
  providers) and never exit non-zero or hang on malformed input.
- `connect-ai.py` merge must preserve any existing hooks.json content
  and be idempotent (re-running does not duplicate the happybar entry).
- Provider identity is a new `AIProvider.antigravity` case
  (rawValue `"antigravity"`); monitor/session handling is generic over
  the enum, so no monitor changes beyond the tool-title mapping.

## Design

### Helper (`Sources/HappybarActivity/main.swift`)

- Accept `antigravity` in the source allow-list.
- Session id: `event["conversationId"]` (fallback `session_id`).
- Event mapping by `hookEventName`:
  - `SessionStart`, `PreInvocation` → phase `start`
  - `PreToolUse` → phase `tool`, tool name from
    `(event["toolCall"] as? Object)?["name"]`, sanitised with the
    existing tool-name filter
  - `Stop` → `done`, or `interrupted` when `terminationReason`
    (lowercased) contains `error`, `abort`, or `cancel`
  - `PostInvocation`, `PostToolUse`, anything else → no notification
- Stdout: `PreToolUse` → `{"decision":"allow"}`; every other
  Antigravity event (including ignored ones) → `{}`. Always exit 0.
- No quota/tokens fields for Antigravity events.

### App (`AIActivityBanner.swift` + `AIMascotView.swift`)

- `AIProvider.antigravity` with name "Antigravity".
- Mascot routing: Gemini GIF branch condition becomes
  `provider == .gemini || provider == .antigravity` (same random star
  pick, reduced/silhouette/interrupted semantics); Canvas switch gains
  `.antigravity` → `drawGemini` fallback.
- `AIActivity.toolDescription`: extend existing cases with Antigravity
  tool names — `run_command` → กำลังรันคำสั่ง; `view_file`, `list_dir`
  → กำลังอ่านไฟล์; `find_by_name`, `grep_search` → กำลังค้นหาในโปรเจกต์;
  `write_to_file`, `replace_file_content`, `multi_replace_file_content`
  → กำลังแก้ไขไฟล์; `search_web`, `read_url_content` →
  กำลังค้นข้อมูลออนไลน์. Unknown names keep the generic fallback.

### Installer (`Scripts/connect-ai.py`)

- Add Antigravity: read/merge `~/.gemini/config/hooks.json`, set
  top-level `"happybar"` named hook set:
  - `PreInvocation`: `[{"type":"command","command":"<helper> antigravity","timeout":10}]`
  - `PreToolUse`: `[{"matcher":"*","hooks":[{"type":"command","command":"<helper> antigravity","timeout":10}]}]`
  - `Stop`: `[{"type":"command","command":"<helper> antigravity","timeout":10}]`
- Preserve other top-level keys; atomic write via existing helper.
  (`SessionStart` intentionally not hooked — `PreInvocation` already
  covers turn starts and fires per invocation.)

### Docs

- README AI activity section: Antigravity listed among connectable
  clients; quota note extended ("—" for Gemini CLI, Antigravity, and
  OpenCode local events as applicable — keep wording accurate).

## Verification

- `swift build` clean in touched files.
- Helper shell tests with sample Antigravity payloads per event:
  stdout is exactly `{"decision":"allow"}` for PreToolUse and `{}`
  otherwise, exit 0, fast; Post* events post no notification.
- Run `connect-ai.py`; `~/.gemini/config/hooks.json` contains the
  happybar set, re-run is idempotent, pre-existing content preserved.
- Install; fire simulated Antigravity events → banner shows
  "Antigravity" with animated star, phase titles correct (incl.
  `run_command` → กำลังรันคำสั่ง); Settings Preview for Antigravity works.
