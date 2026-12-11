# Happybar for Windows — Design & Porting Plan

Happybar for macOS is built on SwiftUI/AppKit/MediaRemote, none of which
exist on Windows. A Windows edition is therefore a separate native app
that reuses the same features and visual language, not a recompile.

## Design concepts (Thu 2026-12-11 mockups in `docs/windows-design/`)

1. **Top Floating Pill** — closest to the notch experience: a floating pill
   at the top-centre of the screen (below the top edge), expanding downward
   like a curtain. Draggable; remembers its screen/position.
2. **Taskbar Island** — a small widget attached to the Windows taskbar that
   expands upward. Most Windows-native placement; competes for taskbar space.
3. **Corner Dashboard** — a floating card in the bottom-right above the
   taskbar. Never covers centre-screen work; familiar notification-area spot.
4. **Side Edge Island** — a slim vertical pill on the left/right screen edge
   expanding inward. Good for ultrawide/second monitors; zero top-space cost.
5. **Free Floating Window** — a regular movable mini-window (drag handle,
   pin, size presets, corner snap) hosting the Mini Player. Most flexible,
   least "magic".

Recommendation: ship **1 (top pill) as the default** to preserve the
Dynamic-Island feel, with mode switching to 2/5 in Settings — the macOS
`Auto/Notch/Pill` Display Mode already proves users like choosing.

## Implementation options

| Approach | Pros | Cons |
|---|---|---|
| **C# / WinUI 3 (native Windows)** | Best performance, SMTC media sessions, WebView2 for YouTube Mini Player, native tray/taskbar APIs | Windows-only codebase; macOS code cannot be reused |
| **Tauri (Rust + web UI)** | One UI codebase can also serve macOS; small binary | Rewrite macOS UI too (regression risk); media/clipboard APIs need custom Rust glue |
| **Electron** | Fastest to prototype | Heavy RAM/CPU for a background utility — wrong fit |

Recommended: **WinUI 3 native companion app**, sharing only design assets
and the `VERSION`-file/GitHub-Release update mechanism.

## Windows feature mapping

- Now Playing → Windows SMTC (System Media Transport Controls)
- YouTube Mini Player → WebView2 + injected player CSS (same trick as macOS)
- Clipboard history → `Clipboard` + change notifications (text-only, pause support)
- Recent Downloads / Screenshots → `FileSystemWatcher` on Downloads and the
  Pictures\Screenshots folder
- Shelf → drag-and-drop with a JSON + path store (no bookmarks on Windows)
- Global shortcuts → `RegisterHotKey` (Alt+Space, Alt+1..5)
- AirDrop → Windows Nearby Sharing has no public API; replace with a
  "Share via Nearby Sharing / copy link" fallback
- Calendar → Windows Calendar (COM) is limited; start with local `.ics` import
- Auto-update → GitHub Releases + zip asset (same `Happybar-{version}.zip`
  naming), silent install to `%LOCALAPPDATA%\Programs\Happybar`

## Phasing

1. **Prototype (concept 1)**: top pill, media controls, tabs shell.
2. **Files**: Downloads + Screenshots/Recordings watcher, Shelf.
3. **Clipboard + hotkeys + tray**, then Settings (Display Mode switcher).
4. **Mini Player** (WebView2) last — highest risk.
