# Calendar Quick Event Creator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a beautiful popup to create calendar events for the selected day, saved via EventKit and synced to Google Calendar through macOS Calendar.

**Architecture:** EventKit-backed creation in `CalendarManager` (createEvent + writable calendar list) plus a new `CalendarEventCreatorView` popover anchored to the calendar widget header. EventKit's `.EKEventStoreChanged` observer already refreshes the list.

**Tech Stack:** Swift 6, SwiftUI, EventKit, macOS 14+.

**Spec:** `docs/superpowers/specs/2026-12-16-calendar-event-creator-design.md` (exact fields, validation, styling — implement from it verbatim)

## Global Constraints

- EventKit access already gated (`CalendarManager.isAuthorized`); creator only reachable when authorized. When not authorized the existing "Connect Calendar / Allow" button stays.
- New `CalendarEventCreatorView.swift` in `Sources/Happybar/Views/`; no new settings keys; no quota/notification changes.
- `createEvent` returns Bool and refreshes `events` for the selected date on success; logs on failure.
- SwiftUI `.popover` anchored to the Add button; container (notch panel) is narrow, so popup max width 290.
- Subagent model note: use one of the four free ∞ models (user direction).
- `swift build` clean in touched files (`swift test` unavailable on this CLT-only machine, pre-existing).

## Review Focus

- **Validation correctness:** title required, end ≥ start with auto-bump on start change, all-day disables time pickers.
- **Writable-calendar selection:** default calendar chosen when writable, else first writable; if none, Save disabled with explanation.
- **Save lifecycle:** `EKEventStore.save(event, span: .thisEvent)` then `loadEvents(for: selectedDate)`; event list reflects new event immediately (observer + explicit reload); no duplicate stores.
- **Popover anchoring/sizing:** fits 380-ish notch panel width, dismisses on Cancel/Escape, Save disabled until title non-empty.
- **EventKit access edge:** creator unreachable without authorization (button hidden when not authorized).

---

## File Structure

- Create: `Sources/Happybar/Views/CalendarEventCreatorView.swift` — popup form.
- Modify: `Sources/Happybar/Services/CalendarManager.swift` — writableCalendars / defaultWritableCalendar / createEvent.
- Modify: `Sources/Happybar/Views/CalendarWidgetView.swift` — Add button + popover anchor + isPresented state.

## Task 1: Calendar quick event creator

**Files:**
- Create: `Sources/Happybar/Views/CalendarEventCreatorView.swift`
- Modify: `Sources/Happybar/Services/CalendarManager.swift`
- Modify: `Sources/Happybar/Views/CalendarWidgetView.swift`

**Interfaces:**
- Consumes: `CalendarManager.shared` (existing ObservableObject), EKEventStore already owned; `CalendarEventItem` for display.
- Produces: `CalendarManager.createEvent(title:start:end:isAllDay:location:notes:calendar:) async -> Bool`; `writableCalendars`/`defaultWritableCalendar` computed. No other callers affected.

- [ ] **Step 1: CalendarManager additions**

Per spec Design › CalendarManager: writableCalendars (sorted by title), defaultWritableCalendar, createEvent (build EKEvent, save, reload, return Bool). Async on MainActor.

- [ ] **Step 2: CalendarEventCreatorView**

Per spec Design › UI: popover form with title/date/start/end/all-day/location/notes/calendar picker + Save/Cancel, validation, error inline, consistent notch styling.

- [ ] **Step 3: CalendarWidgetView wiring**

Add Add button (+) in header, `.popover(isPresented:)` anchored to it, state `showCreator`.

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | grep -E "error:|warning:.*(CalendarManager|CalendarWidgetView|CalendarEventCreatorView)|Build complete"`
Expected: `Build complete!`, no new warnings in touched files.

- [ ] **Step 5: Commit (implementer)**

Stage exactly: `Sources/Happybar/Services/CalendarManager.swift`, `Sources/Happybar/Views/CalendarWidgetView.swift`, `Sources/Happybar/Views/CalendarEventCreatorView.swift`, `docs/superpowers/specs/2026-12-16-calendar-event-creator-design.md`, `docs/superpowers/plans/2026-12-16-calendar-event-creator.md`.
Message: `feat(calendar): quick-create events with macOS Calendar sync`. Do not push (hook requires VERSION bump; push is the user's call).

- [ ] **Step 6: Controller verification — create + sync**

Install via `Scripts/install.sh`. Click Add on a selected date,
fill title, Save → event appears in the list immediately; macOS
Calendar.app shows the same event in the chosen calendar (and syncs
to Google if that calendar is a Google one). All-day toggle, time
validation (end auto-bump), Cancel, Escape all work.

---
