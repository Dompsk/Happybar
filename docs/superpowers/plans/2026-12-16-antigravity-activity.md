# Antigravity Activity Support Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show Google Antigravity activity in the Happybar notch banner as a fifth provider, via Antigravity's own command hooks and the existing helper/banner pipeline, reusing the Gemini star mascot.

**Architecture:** Three small additions: (1) helper gains an `antigravity` source with Antigravity payload parsing, phase mapping, and contract-correct stdout responses; (2) app gains `AIProvider.antigravity` routed to the existing Gemini GIF/Canvas mascot plus Antigravity tool-name titles; (3) `connect-ai.py` merges a `happybar` hook set into `~/.gemini/config/hooks.json`. No mascot/animation, layout, quota, or other-provider changes.

**Tech Stack:** Swift 6 (Foundation helper + SwiftUI app), Python 3 installer script, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-antigravity-activity-design.md` (exact event mapping, payload fields, stdout contract, copy — implement from it verbatim)

## Global Constraints

- Antigravity hook stdout contract: `PreToolUse` → `{"decision":"allow"}`; every other Antigravity event → `{}`; always exit 0, exactly one JSON object on stdout, nothing else.
- Event mapping: `SessionStart`/`PreInvocation` → start; `PreToolUse` → tool (name from nested `toolCall.name`); `Stop` → done (interrupted when `terminationReason` contains error/abort/cancel); `PostInvocation`/`PostToolUse`/unknown → answered, no notification posted.
- Session id from `conversationId` (fallback `session_id`); all parsing nil-safe and silent on malformed input (no hang, no non-zero exit).
- Provider enum case `antigravity` (name "Antigravity") reuses the Gemini GIF branch (`variant % 2` pick) and `drawGemini` Canvas fallback; quota column shows `—` (no fields posted).
- `connect-ai.py` merge preserves existing `hooks.json` content, uses the existing atomic write, is idempotent, and writes only the top-level `"happybar"` named set (PreInvocation flat, PreToolUse grouped with matcher `*`, Stop flat; `timeout: 10`).
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Stdout contract:** any stray print (debug, statusLine text) on Antigravity events would corrupt hook responses; verify every Antigravity path prints exactly the required JSON and nothing else.
- **Payload robustness:** missing `conversationId`/`toolCall`, non-dict `toolCall`, and unknown events must still answer correctly and exit 0 without posting garbage notifications (empty-session events must not create banner activities).
- **Hook safety:** `{"decision":"allow"}` must not alter Antigravity permissions semantics beyond proceeding to its normal checks (per docs); helper must never deny/terminate.
- **Installer merge safety:** existing `hooks.json` content and Claude/Codex/Gemini/OpenCode installs untouched; re-running connect script adds no duplicates.
- **Mascot isolation:** Gemini branch changes must not alter Gemini/Codex/Claude/OpenCode routing, pick rule, or fallback.

---

## File Structure

- Modify: `Sources/HappybarActivity/main.swift` — `antigravity` source allow-list, payload mapping, stdout responses.
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift` — `AIProvider.antigravity` case + name; Antigravity tool names in `toolDescription`.
- Modify: `Sources/Happybar/Views/AIMascotView.swift` — route `.antigravity` to the Gemini GIF branch and `drawGemini` Canvas fallback.
- Modify: `Scripts/connect-ai.py` — Antigravity hooks.json merge.
- Modify: `README.md` — AI activity client list/quota note accuracy.

## Task 1: Antigravity provider end-to-end

**Files:**
- Modify: `Sources/HappybarActivity/main.swift`
- Modify: `Sources/Happybar/Views/AIActivityBanner.swift`
- Modify: `Sources/Happybar/Views/AIMascotView.swift`
- Modify: `Scripts/connect-ai.py`
- Modify: `README.md`

**Interfaces:**
- Consumes: Antigravity hook JSON on stdin (`hookEventName`, `conversationId`, `toolCall.name`, `terminationReason`); existing DistributedNotification `com.dompsk.happybar.ai-activity` with `provider`/`session`/`phase`/`tool` keys.
- Produces: provider raw value `"antigravity"` end-to-end; `connect-ai.py` writes the `happybar` hook set into `~/.gemini/config/hooks.json`. No other callers affected.

- [ ] **Step 1: Helper Antigravity source**

Per spec Design › Helper: allow-list, payload parsing, event mapping, stdout contract, silent failures.

- [ ] **Step 2: App provider + mascot routing + tool titles**

Per spec Design › App: enum case/name, GIF branch condition includes `.antigravity`, Canvas switch case → `drawGemini`, tool-name mapping additions.

- [ ] **Step 3: connect-ai.py Antigravity merge**

Per spec Design › Installer: merge `happybar` set into `~/.gemini/config/hooks.json` via existing atomic write; idempotent.

- [ ] **Step 4: README**

AI activity section: add Antigravity to the client list and keep the quota-dash sentence accurate.

- [ ] **Step 5: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(HappybarActivity|AIActivityBanner|AIMascotView)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 6: Commit (implementer)**

Stage exactly: `Sources/HappybarActivity/main.swift`, `Sources/Happybar/Views/AIActivityBanner.swift`, `Sources/Happybar/Views/AIMascotView.swift`, `Scripts/connect-ai.py`, `README.md`, `docs/superpowers/specs/2026-12-16-antigravity-activity-design.md`, `docs/superpowers/plans/2026-12-16-antigravity-activity.md`.
Message: `feat(ai-activity): show Antigravity activity in the notch`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 7: Controller verification — helper contract + live banner**

Install via `Scripts/install.sh`. Shell-drive helper with sample
Antigravity payloads (PreInvocation, PreToolUse with `toolCall.name`,
PostToolUse, Stop, malformed JSON): stdout/exit assertions per spec.
Run `connect-ai.py`: hooks.json merged + idempotent on re-run. Fire
simulated Antigravity events → banner shows "Antigravity" + animated
star + correct Thai tool title (`run_command` → กำลังรันคำสั่ง).

---
