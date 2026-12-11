# Happybar for Windows (in development)

Windows edition of Happybar for notebooks without a notch. The macOS app
(SwiftUI/AppKit) cannot run on Windows, so this is a separate native
WinUI 3 app reusing the same design and feature set.

## Chosen design — Concept 2 revised: peeking taskbar strip

- A small strip sits at the bottom-right of the taskbar, just left of the
  clock, flush with the taskbar height, with a ~12 DIP tab peeking above it.
- Its colour is auto-detected from the taskbar (position/height via
  `SHAppBarMessage(ABM_GETTASKBARPOS)`, light/dark + accent colour via
  `UISettings`) so it blends in and follows theme changes.
- Clicking/hovering the strip expands the panel upward, anchored flush
  above the taskbar — no overlap with Start/Search (centred icons) or clock.
- Mockups: `../docs/windows-design/concept-2.png` (source `concepts.html`).
- Interactive browser prototype: `prototype/index.html`
  (open it in any browser; click the peeking tab, switch tabs, use the
  fake media controls). Append `?open` to start expanded.

## Build (on Windows)

Requirements: Windows 11 (or Windows 10 build 19041+), Visual Studio 2022
with the **Universal Windows Platform development** and **Windows App SDK**
workloads, .NET 8 SDK.

```powershell
cd windows\Happybar.Windows
dotnet build -c Release
```

> First build on a real Windows machine will likely surface small fix-ups
> (this skeleton was authored on macOS, where WinUI cannot compile).
> Treat the first build as the compile pass.

## Layout

- `App.xaml(.cs)` — creates the strip + panel windows, wires the toggle.
- `StripWindow.xaml(.cs)` — borderless topmost strip window; positions and
  colours itself from `TaskbarDetector`; raises `Clicked`.
- `PanelWindow.xaml(.cs)` — expanded panel (tabs + media UI), positioned
  flush above the taskbar at bottom-right; `Toggle()` shows/hides it.
- `Services/TaskbarDetector.cs` — taskbar rect/edge + theme/accent detection.
- `Services/MediaService.cs` — Now Playing via SMTC (play/pause/next/prev).

## Feature mapping (macOS → Windows)

| macOS | Windows |
|---|---|
| MediaRemote (`NowPlayingController`) | SMTC `GlobalSystemMediaTransportControlsSessionManager` |
| YouTube Mini Player (WKWebView) | WebView2 + injected player CSS |
| Downloads watcher | `FileSystemWatcher` on `%USERPROFILE%\Downloads` |
| Screenshots/Recordings watcher | `FileSystemWatcher` on Pictures\Screenshots (or the configured capture folder) |
| Clipboard history | `Clipboard` change notifications (text-only, pause support) |
| Shelf | drag-and-drop + JSON store in `%LOCALAPPDATA%\Happybar` |
| Global hotkeys | `RegisterHotKey` (Alt+Space, Alt+1–5) |
| AirDrop | Nearby Sharing fallback (no public API) |
| Launch at login | Task Scheduler / StartupApproved registry entry |
| Auto-update | GitHub Releases, `Happybar-{version}.zip` asset (same scheme as macOS) |

## Milestones

1. Compile pass on Windows; strip + panel toggling works, colours auto-match.
2. Files tab (Downloads + Screenshots + Recordings watchers), Shelf.
3. Clipboard history + hotkeys + tray icon + Settings (Display Mode).
4. Mini Player (WebView2) and auto-update install.
