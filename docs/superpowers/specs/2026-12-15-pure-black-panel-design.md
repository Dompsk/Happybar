# Pure Black Panel — Design

Date: 2026-12-15 · Status: approved approach (user picked "flat pure black" option)

## Intent

Make the Happybar notch panel blend seamlessly into a fully black screen
(MiniLED zones off / OLED true black), like the desktop widgets, instead of
reading as a charcoal rectangle floating on black.

## Current state (measured)

- Panel main fill is already `Color.black` (`ContentView.swift`); a pixel
  sampled from the running app measured R0 G0 B0.
- The visible gray comes from layered surface fills on top of the black:
  `Color.white.opacity(0.03...0.16)` card/field/capsule backgrounds across
  Downloads, Shelf, Clipboard, AirDrop, YouTube, Calendar and header elements
  (measured ≈ RGB 13–41), plus a white stroke around the panel shape that
  outlines the rectangle against black wallpaper.

## Design (chosen approach: flat pure black)

- Panel fill stays `Color.black`. **All decorative surface fills ≥
  `white.opacity(..)` on the notch panel become transparent**, so every part
  of the panel interior shows the same #000 underneath:
  - ContentView: battery pill, header icon button circles; remove the
    panel outline stroke entirely.
  - TabSelectionView: container capsule and selected-tab capsule (selected
    tab distinguished by white semibold text vs gray).
  - DownloadsView: search field (keep a hairline stroke for affordance),
    unselected filter chips, recording rows.
  - FileListView rows, FileThumbnail placeholder, ShelfView cards and
    buttons, ClipboardView rows and buttons, AirDropView drop zone fill,
    YouTubeView artwork placeholder, CalendarWidgetView rows and connect card,
    today-cell fill.
- Drop zones keep their dashed borders (affordance is the border, not a fill).
  The search field keeps a faint hairline border.
- **Semantic highlights stay** (not background layering): selected filter chip
  (blue), selected calendar day (blue), progress-bar track, copy-feedback
  checkmark (green), play badge on recording thumbnails, hover/active icon
  color changes. Hover button circles lose their fill; icon brightness
  already encodes hover/active state.
- Panel shadow stays (black shadow defines the edge over bright wallpapers
  and is invisible over black).

## Non-goals

- Settings window styling unchanged (native window, not the notch panel).
- Mini Player unchanged (video surface already black).
- No setting/toggle: pure black becomes the single look. (A toggle option
  was considered and rejected as needless complexity.)
- Windows app untouched.

## Verification

- `swift build` + `bash Scripts/install.sh`, relaunch.
- Screenshot the expanded panel and sample pixels: main background, a file
  row, a calendar event row, tab bar area — all must measure R0 G0 B0
  (except intentional semantic highlights).
- User visual check on their MiniLED screen against black wallpaper.
