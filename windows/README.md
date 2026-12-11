# Happybar for Windows (in development)

Windows edition of Happybar for notebooks without a notch. The macOS app
(SwiftUI/AppKit) cannot run on Windows, so this is a separate native
WinUI 3 app reusing the same design and feature set.

See [Windows status and verification](STATUS.md) for the current implementation,
resolved issues, and remaining test coverage. The detailed future
development plan (compile pass, compatibility hardening, distribution,
feature completion, quality) is in [ROADMAP.md](ROADMAP.md).

## Sparkle Toolbar (current design)

A small black-and-white sparkle handle (a long hairline running into a
four-point star, a small star below-right, and a short dash beyond it —
matching the supplied reference artwork) rests **entirely above the
taskbar** at its bottom-right corner, flush with the taskbar's top edge,
so it never enters or covers the taskbar itself (icons, tray, clock and
battery all stay untouched). Hovering the sparkle spins it 45° and pops a
**horizontal toolbar row** up above it (Now Playing · Files · Shelf ·
Clipboard · Updates); clicking an item rises that section above the
toolbar, clicking it again collapses back to the toolbar, and `Esc`
closes everything. Moving the pointer away collapses an unpinned
preview, following the Windows animation setting.

Earlier explorations (taskbar strip, pixel star, edge rail) live in
`prototype/` (`index.html`, `pixel-star.html`, `edge-rail.html`,
`sparkle.html`, `sparkle-toolbar.html`). The Edge Rail iteration was
build-verified on Windows 11 x64 (see STATUS.md); this Sparkle Toolbar
redesign reuses its windowing/motion plumbing and needs its own compile
pass.

## Build and run

Use Windows 11 or Windows 10 build 19041+ and the .NET 8 SDK. The commands below target x64.

```powershell
cd windows\Happybar.Windows
dotnet build -c Release -p:Platform=x64
& ".\bin\x64\Release\net8.0-windows10.0.19041.0\Happybar.Windows.exe"
```

To publish a portable folder containing the .NET and Windows App SDK runtimes, run:

```powershell
dotnet publish -c Release -r win-x64 --self-contained true -p:Platform=x64
```

Open `Happybar.Windows.exe` in the resulting `publish` folder. Keep it with the other published files.

## Use the panel

Hover the sparkle to preview the toolbar, click a toolbar item (or press
`Alt+Space`) to pin its section open above the toolbar, and click the item
again to collapse back to the toolbar. The **Pin** button in the toolbar
pins/unpins the current section. Use `Esc` while the panel has keyboard
focus or click **×** to close it. Right-click the sparkle to quit Happybar.

| Shortcut | Tab | Available actions |
|---|---|---|
| `Alt+1` | YouTube | Open YouTube in your browser. View the current Windows media session and control playback. Timeline, seeking, and track controls depend on the source app. |
| `Alt+2` | Files | Search recent downloads, screenshots, and recordings. Filter by type, open files, drag them into another app, or save them to Shelf. |
| `Alt+3` | Shelf | Drop files onto Shelf or the sparkle handle, or use **Add files**. Open, remove, or drag saved files out. The list remembers file paths across sessions. |
| `Alt+4` | Clipboard | Copy again, remove individual entries, pause capture, or clear up to 20 recent text entries. History stays in memory for the current session. |

## Layout

- `App.xaml(.cs)` connects the sparkle handle to the panel.
- `SparkleHandleWindow.xaml(.cs)` — the black-and-white sparkle handle resting
  above the taskbar; handles hover preview, click-to-pin and file drops.
- `PanelWindow.xaml(.cs)` — section content on top, horizontal toolbar row at
  the bottom (above the handle); handles rising/sliding, pinning and shortcuts.
  Collapses to toolbar-only height when no section is pinned.
- `EdgeWindowing.cs` — borderless topmost presenter setup plus bottom-right
  bounds anchored to the work area (flush above the taskbar).
- `Services/MediaService.cs` — Now Playing via SMTC (play/pause/next/prev).
- `Services/KnownFolders.cs` — Downloads/Pictures/Videos/Desktop via
  `SHGetKnownFolderPath` (registry + `%USERPROFILE%` fallbacks).
- `Services/CaptureFolderLocator.cs` — auto-detects this machine's
  screenshot folders (`Pictures\Screenshots`, …) and recording folders
  (`Videos\Captures`, …); only existing folders are used.
- `Services/CaptureDetection.cs` — screenshot/recording filename rules
  (incl. Thai names), latest-15 screenshots / latest-2 recordings.
- `Services/CapturesMonitor.cs` / `DownloadsMonitor.cs` — `FileSystemWatcher`
  + debounce + 30s fallback rescan; folders re-resolved every cycle.
- `Services/ClipboardHistory.cs` / `ClipboardMonitor.cs` — text history
  (cap 20, pause/clear) fed by WinRT `Clipboard.ContentChanged`.
- `Services/ShelfService.cs` — JSON-persisted file shelf in `%LOCALAPPDATA%\Happybar`.
- `Services/HotkeyService.cs` — `RegisterHotKey` + window subclass (WM_HOTKEY).
- `Services/UpdateService.cs` — GitHub `VERSION` check + Windows zip download (same source as macOS).
- `Services/TaskbarDetector.cs` — taskbar rect/edge/auto-hide + theme/accent detection (sparkle colours follow it).
- `Services/TrayIconService.cs` — system-tray icon (`Shell_NotifyIcon`) with Toggle / Launch at login / Quit menu.
- `Services/StartupService.cs` — launch-at-login via the per-user Run registry key.
- `Services/ShareService.cs` — Windows share UI for files (Nearby Sharing shows up there when available).
- `MiniPlayerWindow.xaml(.cs)` — WebView2 floating YouTube player (theatre-mode injection, same trick as macOS).
- `publish-release.ps1` — portable publish + `Happybar-Windows-{version}.zip` asset for GitHub Releases.

## Feature mapping (macOS → Windows)

| macOS | Windows |
|---|---|
| MediaRemote (`NowPlayingController`) | SMTC `GlobalSystemMediaTransportControlsSessionManager` |
| YouTube Mini Player (WKWebView) | WebView2 floating Mini Player; playback also controllable via SMTC |
| Downloads watcher | `FileSystemWatcher` on the Windows Downloads known folder |
| Screenshots/Recordings watcher | `FileSystemWatcher` on Pictures\Screenshots (or the configured capture folder) |
| Clipboard history | `Clipboard` change notifications (text-only, pause support) |
| Shelf | drag-and-drop + JSON store in `%LOCALAPPDATA%\Happybar` |
| Global hotkeys | `RegisterHotKey` (Alt+Space, Alt+1–4) |
| AirDrop | Windows share UI incl. Nearby Sharing when available (`ShareService`) |
| Launch at login | Per-user Run registry key (`StartupService`; toggled from tray/handle menus) |
| Auto-update | Version check + HEAD-verified zip download to `%TEMP%` (silent self-install still pending) |

## Status

The Edge Rail iteration built and published on Windows 11 x64 (see
STATUS.md). Since then the Sparkle Toolbar redesign landed, followed by
tray icon, launch-at-login, theme-adaptive sparkle colours, WebView2
Mini Player, file sharing, update download and the publish script — all
implemented in code against the verified Edge Rail plumbing. Everything
still needs its first compile pass and on-device verification (hover
preview, pinning, toolbar/section transitions, tray menu, Mini Player
playback, multi-monitor/DPI, taskbar on other edges) the next time it is
built on Windows. The handle is anchored to the primary display's work
area bottom-right, so it stays usable with top/side taskbars and under
auto-hide, just not flush against those edges.
