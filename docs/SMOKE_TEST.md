# Happybar Smoke Test Checklist

## Build
- `swift build` succeeds.
- `bash Scripts/install.sh` installs `/Applications/Happybar.app`.

## Core flows
- Launch app; notch appears; menu bar icon optional.
- Hover open/close; pin; Esc; ⌥Space; ⌥1–5; ⌘,.
- YouTube/Media tab: title/artist/artwork/progress/controls work; sneak peek on track change.
- Mini Player: opens near current time, pauses browser, no double audio; close returns control.
- File Shelf: drag files in/out; persist after relaunch; unavailable items shown; remove works.
- Clipboard: captures copies; pause/resume; clear; count cap 20.
- Downloads: search and All/Images/Files filters; empty states; drag/open/reveal/copy path.
- AirDrop: drop opens share sheet.
- Settings: toggles persist; launch at login; accessibility permission guidance.

## Regression checks
- YouTube, AirDrop, Mini Player still launch and respond after changes.
- No crash on missing downloads/calendar permission.