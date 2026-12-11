# Happybar for Windows (in development)

Windows edition of Happybar for notebooks without a notch. The macOS app
(SwiftUI/AppKit) cannot run on Windows, so this is a separate native
WinUI 3 app reusing the same design and feature set.

See [Windows status and verification](STATUS.md) for the current implementation,
resolved issues, and remaining test coverage.

## Edge Rail

The rail sits flush with the upper-right edge of the primary display. Hover over
YouTube, Files, Shelf, or Clipboard to slide its drawer to the left without
taking focus from the current app. Move the pointer off the rail and drawer to
collapse it. The drawer follows the Windows animation setting.

The [browser prototype](prototype/index.html) shows the earlier taskbar design.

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

Click a rail icon or press `Alt+Space` to open and pin the drawer. Click **Pin panel**
to keep a hover preview open. Use `Esc` while the panel has keyboard focus or click
**×** to close it. Right-click the rail to quit Happybar.

| Shortcut | Tab | Available actions |
|---|---|---|
| `Alt+1` | YouTube | Open YouTube in your browser. View the current Windows media session and control playback. Timeline, seeking, and track controls depend on the source app. |
| `Alt+2` | Files | Search recent downloads, screenshots, and recordings. Filter by type, open files, drag them into another app, or save them to Shelf. |
| `Alt+3` | Shelf | Drop files onto Shelf or the edge rail, or use **Add files**. Open, remove, or drag saved files out. The list remembers file paths across sessions. |
| `Alt+4` | Clipboard | Copy again, remove individual entries, pause capture, or clear up to 20 recent text entries. History stays in memory for the current session. |

## Layout

- `App.xaml(.cs)` connects the rail to the drawer.
- `StripWindow.xaml(.cs)` handles hover, selection, and file drops on the rail.
- `PanelWindow.xaml(.cs)` hosts the four tabs and handles sliding, pinning, and shortcuts.
- `EdgeWindowing.cs` anchors both windows to the right edge and keeps the drawer on the primary display.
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
- `Services/UpdateService.cs` — GitHub `VERSION` check (same source as macOS).

## Feature mapping (macOS → Windows)

| macOS | Windows |
|---|---|
| MediaRemote (`NowPlayingController`) | SMTC `GlobalSystemMediaTransportControlsSessionManager` |
| YouTube Mini Player (WKWebView) | Open YouTube in the default browser and control it via Windows media controls |
| Downloads watcher | `FileSystemWatcher` on the Windows Downloads known folder |
| Screenshots/Recordings watcher | `FileSystemWatcher` on Pictures\Screenshots (or the configured capture folder) |
| Clipboard history | `Clipboard` change notifications (text-only, pause support) |
| Shelf | drag-and-drop + JSON store in `%LOCALAPPDATA%\Happybar` |
| Global hotkeys | `RegisterHotKey` (Alt+Space, Alt+1–4) |
| AirDrop | Pending |
| Launch at login | Pending |
| Auto-update | GitHub version check only |
