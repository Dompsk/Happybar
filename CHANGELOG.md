# Changelog

All notable changes to Happybar are documented here. Versions are grouped by release; unreleased work is listed at the top.

## Unreleased

### Fixed
- Reuse the Liquid Glass mask across layouts and skip redrawing it while its geometry stays the same.
- Poll Bluetooth battery levels only while the expanded header can show them.
- Stop clipboard polling while tracking is paused and skip content copied before tracking resumes.
- Stop the Settings Accessibility status poll when the Settings window closes.

## [1.5.0] — 2026-12-16

### Added
- AI Activity in the notch for Claude Code, Codex, Gemini CLI, OpenCode, Antigravity, and the Claude desktop app (file-watch):
  - Animated mascots per provider (Claude crab, Codex CRT, OpenCode pixel Happy, Gemini animated star GIFs randomly picked per phase)
  - Thai phase/tool status titles, Antigravity conversation title and model name in the banner
  - Five-hour quota remaining % with progress bar and reset countdown (Claude Code statusLine, Codex rollout, Antigravity API when a valid token is present)
  - OpenCode per-model token usage for the last 5 hours from the local database, plus OpenCode Go allowance meters in the tooltip when a Go API key is configured
  - Settings → AI Activity page (per-agent visibility, mascot animation, quota toggle, previews)
- MacBook Hub: trackpad edge gestures with StageView, keyboard backlight, corner actions, haptics

### Changed
- Notch panel is now flat pure black with a soft spreading shadow and no border stroke
- Option+1–5 shortcuts now follow the left-to-right tab order (YouTube, Files, Shelf, Clipboard, AirDrop)
- Undetectable quotas no longer show a `—` placeholder; the quota column is hidden (Antigravity keeps a model-name caption)

### Fixed
- Global shortcut reliability (Accessibility prompt/re-register, modifier matching), panel and scan race guards
- Gemini star GIF sizing to the 32×30 slot with both stars at matching heights

## [Unreleased] — 2026-12-09

### Added
- `HappybarCore` module with testable logic:
  - `DownloadItem`, `ShelfRecord`, `ShelfItem`, `ShelfStore`
  - `DownloadFilter` / `DownloadFiltering`
  - `ClipboardEntry`, `ClipboardHistory`
- Persistent File Shelf:
  - Stores ordered shelf records as JSON under `~/Library/Application Support/Happybar/Shelf/`
  - Uses standard bookmarks with last-known-path fallback
  - Shows unavailable items instead of silently discarding them
  - Deduplicates by standardized resolved URL (most-recently-added first)
  - Refreshes stale bookmarks
- Recent Downloads search and filters:
  - Compact search field by filename (case-insensitive)
  - Filter chips: All / Images / Files
  - Separate empty states for no downloads vs no matches
- Clipboard privacy controls:
  - Pause / Resume tracking
  - Persist tracking preference (`clipboardTrackingEnabled`, default enabled)
  - Stop polling timer while paused
  - Reset pasteboard change-count baseline on resume (does not capture existing value)
  - Clear action and paused empty state
- Display Mode for Macs without a notch:
  - `Auto` / `Notch` / `Pill` selector in Settings
  - Auto-detects notch via `NSScreen.safeAreaInsets.top`
  - Pill UI using rounded corners and menu-bar-safe positioning
- Permissions section in Settings:
  - Accessibility status
  - Button to open System Settings
- Recent Downloads split layout:
  - Left pane: recent downloads (search + All/Images/Files filters unchanged)
  - Right pane: latest 15 screenshots (⌘⇧3) from the macOS screenshot folder
    (honours the `com.apple.screencapture` location, e.g. `~/Capture`, falling
    back to Desktop; recognises English, Thai and other localised names)
  - Screenshots appear instantly via a folder watcher, support drag-out,
    open, Reveal in Finder and Copy Path, and follow the search/filter state
  - Every recent file, image and screenshot now shows its download
    date/time (system locale format) next to its size/name, with the
    full timestamp also available as a tooltip
  - Latest screen recordings (⌘⇧5, e.g. `การบันทึกหน้าจอ …mov`) shown
    in the Captures pane above Screenshots: latest 2, newest first,
    with a real first-frame thumbnail (QuickLook), play badge, size
    and date/time; tap to play, drag out, or Reveal/Copy Path.
    Recordings follow the Files side of the filter (All/Files)
- Device check in Settings → About → "This Mac":
  - Detects MacBook with notch vs MacBook without notch (incl. Intel-era
    models) vs desktop/external-display Macs from the main screen's
    safe-area inset and hardware model
  - Shows model identifier, chip (Intel/Apple Silicon), architecture,
    macOS version and display size; Re-check button and Copy Report
- Smoke test checklist (`docs/SMOKE_TEST.md`)
- Development plan for non-notch Macs (`docs/NOTCHLESS_MAC_PLAN.md`)
- Core logic tests (`Tests/HappybarCoreTests`)
- Update checker:
  - Checks GitHub latest release on launch (at most daily)
  - Shows alert when a newer version is available
  - Manual "Check for Updates" button in Settings → About

### Changed
- `ShelfManager` replaced by persistent `ShelfStore`
- `DownloadsView` now owns search/filter UI; `ContentView` files tab uses it
- `ClipboardManager` now uses `ClipboardHistory` and pause/resume semantics
- Mini Player open flow optimized:
  - Panel/loading shown immediately
  - Preferred browser script selected from bundle identifier
  - Playback time calculated from capture time
  - Browser paused only when matching Mini Player URL is ready
  - Detection polling reduced from 1s to 2s
- `NowPlayingController` coalesces pipe output with a short flush delay
- Calendar authorization uses `.fullAccess` instead of deprecated `.authorized`
- Logging uses `os.Logger` instead of `print`
- File icons in Shelf are cached
- Accessibility labels added to header and shelf items

### Fixed
- Downloads folder is no longer scanned at app launch (which triggered a macOS permission prompt on every update); scanning/watching now starts lazily when the Files tab is first opened, and the collapsed-notch badge reads the last known count from preferences
- YouTube/Now Playing robustness: the MediaRemote stream child is now terminated on app quit and on SIGTERM/SIGINT (previously every killed instance left an orphan `perl … stream` process behind)
- The adapter's stderr is drained and logged instead of filling an unread pipe, which could silently stall the stream forever
- Stream watchdog restarts a silent stream (2 min while a track is playing, 10 min when totally silent), and opening the panel refreshes a stale (>60s silent) stream immediately
- Shelf deduplication now also matches unavailable records by last-known path, so re-adding a missing file no longer piles up duplicate unavailable entries
- A not-yet-published update version is no longer kept in the update cache, so it cannot resurface as an available update on the next launch
- Uninstall now targets the actual bundle location (not hard-coded `/Applications`), unregisters Launch at Login, deletes preferences/saved-state/caches via `defaults delete`, and shows an alert instead of failing silently if removal is denied
- Update checker verifies the release zip exists (HEAD request) before offering an update, so a `VERSION` bump pushed before the release asset is uploaded shows “Update Coming Soon” instead of a broken download
- Auto-update install now swaps safely: it stages a copy beside the target, moves the old app to a backup, swaps in, and only then deletes the backup — a failed install restores the original app
- Screenshots pane no longer reports “No matches” when the Files filter hides it; it now says “Hidden by filter” with a hint to switch to All/Images
- Downloads empty message distinguishes “no items for this filter” from “search found nothing” (no more empty-quote message)
- Screenshots watcher now follows the screenshot folder if the user changes its location while Happybar is running (re-attaches on refresh, within 30s at worst)
- Downloads filter now correctly separates images and files by `isImage`
- Shelf persistence survives app relaunch
- Clipboard no longer captures while paused

## [1.0.0] — 2026-12-08

### Added
- Initial boringNotch-style Happybar app:
  - Smooth notch UI and animations
  - Live Activity for YouTube / Music when collapsed
  - Sneak Peek banner on track change
  - Media controls, progress bar, album art glow
  - File Shelf (drag-to-notch)
  - Clipboard History (last 20 text snippets)
  - Recent Downloads watcher with thumbnails
  - AirDrop drop target
  - Battery indicator
  - Settings window with Launch at Login, hover timing, visualizer themes, menu bar controls
- Global keyboard shortcuts (`⌥ Space`, `⌥1–5`, `⌘,`, `Esc`)
- Menu bar status item
- Auto-reconnect media streaming after sleep/wake

### Added (follow-up commits)
- boringNotch-style Calendar widget in YouTube tab
- Floating YouTube Mini Player (PiP) window:
  - Detects YouTube URL from Chrome / Safari / Arc / Brave
  - Opens matching video at current time
  - Pauses browser playback to avoid double audio
  - Native drag handle, corner snap, size presets S/M/L, always-on-top toggle
- Native YouTube watch-page loading with fullscreen player CSS to bypass embed errors 152/153
- Reordered tabs: YouTube, Files, Shelf, Clipboard, AirDrop
- Default Mini Player size S at top-left corner
- Auto-play Mini Player only once so user pause works reliably

### Fixed
- YouTube Error 153 in Mini Player by setting Referer/origin
- Mini Player auto-play no longer overrides user pause
- Global shortcut handling and hover open/close timing edge cases

## [Initial] — 2026-12-08
- Repository initialized.