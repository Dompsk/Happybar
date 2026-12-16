# Calendar Quick Event Creator (EventKit + macOS Calendar sync) — Design

Date: 2026-12-16
Status: Approved by user (Approach A: EventKit, syncs via macOS Calendar's Google integration)

## Intent

The calendar widget currently only displays events (read-only). The user
wants to click a date and create a reminder/event for that day via a
beautiful popup, with the event syncing to Google Calendar. Happybar
already uses EventKit (`CalendarManager`, `EKEventStore`) and macOS
Calendar.app syncs to Google Calendar when the user connects Google in
System Settings, so no separate Google OAuth is needed.

## Goals

- Clicking the selected date (or a "+" affordance) in the calendar
  widget opens a native-feeling popup (SwiftUI `.popover`) anchored to
  the date.
- Popup contains: title (required), date (read-only, the selected day),
  start time, end time, all-day toggle, optional location, optional
  notes, color/calendar picker (from available calendars), and Save /
  Cancel.
- Saving creates an `EKEvent` in the chosen calendar (or the default
  writable calendar); the event appears in the widget's event list
  immediately via the existing `.EKEventStoreChanged` observer.
- Because macOS Calendar syncs to Google Calendar, events created in a
  Google calendar sync automatically; if the user has no Google
  calendar connected, the event stays in the local/default calendar.
- Validation: title required, end ≥ start (auto-adjust end when start
  changes), all-day disables time pickers.
- Dismiss on Escape / Cancel button; Save disabled until title non-empty.

## Non-goals

- No Google OAuth in the app; sync is delegated to macOS Calendar.
- No recurring events / alerts / attendees / attachments in v1.
- No editing/deleting existing events (create-only; existing events
  remain read-only display).
- No notification banner integration in v1 (EventKit observer already
  refreshes the list; macOS Calendar handles Google sync).

## Constraints

- EventKit access already gated by `CalendarManager.isAuthorized`; the
  popup is only reachable when authorized. When not authorized, the
  existing "Connect Calendar / Allow" button remains.
- SwiftUI `.popover` anchored to the date button; container is the
  notch panel (maxWidth 380-ish), so the popup must fit comfortably
  (~300×360).
- Use `EKEventStore` directly (CalendarManager already owns one) or a
  shared store; avoid duplicate stores. Add a `createEvent(...)` method
  to `CalendarManager`.
- Date/time pickers use `.datePicker` with `.compact` style to fit.
- Colors: use the calendar's `cgColor` for the event color chip;
  default to the first writable calendar.

## Design

### CalendarManager additions

- `writableCalendars: [EKCalendar]` computed from `store.calendars(for:
  .event).filter { $0.allowsContentModifications }`, sorted by title.
- `defaultWritableCalendar: EKCalendar?` = `store.defaultCalendarForNewEvents`
  if writable else first writable.
- `createEvent(title, start, end, isAllDay, location, notes, calendar)`
  async → Bool: builds `EKEvent(eventStore:)`, sets properties, calls
  `try store.save(event, span: .thisEvent)`, then `loadEvents(for:
  selectedDate)`; returns success. On failure logs and returns false.
- `authorizationStatus` already tracked; expose `requestAccessIfNeeded()`
  (wraps requestFullAccessToEvents).

### UI

- `CalendarWidgetView`: add an "Add" button (plus.circle) in the
  header next to the "Today" button. Tapping sets `showCreator = true`.
  Also make the selected day's date label tappable → same popover.
- New file `CalendarEventCreatorView.swift`: a `View` with
  `@Binding var isPresented: Bool` and `@ObservedObject`/`@StateObject`
  CalendarManager. Form fields per Goals. Save calls
  `calManager.createEvent(...)` then dismisses; on failure shows a
  small inline error text. Cancel dismisses.
- Popover styling: rounded rect, `.ultraThinMaterial`/solid dark
  background consistent with notch, padding 12, max width 290.

### Verification

- `swift build` clean in touched files.
- Install; click Add on a selected date, fill title, Save → event
  appears in the list immediately; macOS Calendar.app shows the same
  event in the chosen calendar (and syncs to Google if that calendar
  is a Google one).
- All-day toggle, time validation (end auto-bump), Cancel, Escape all
  work.
- No quota/notifications changes; no new settings keys.
