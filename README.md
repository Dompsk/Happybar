# Happybar

![Happybar Preview](Resources/preview.jpg)

A lightweight, native macOS notch utility inspired by **boringNotch**. Built with Swift & SwiftUI with zero external dependencies.

Happybar lives seamlessly at the top notch of your Mac screen, showing **Live Activity** for YouTube / Music when collapsed, and expanding smoothly on hover or shortcut to give you instant access to **Media Controls**, a **File Shelf**, **Clipboard History**, **Recent Downloads**, and **AirDrop**.

---

## Features

- **Smooth Notch UI & Animations**: Native SwiftUI spring animations with authentic concave notch ears, haptic feedback, and optional **Hide in Fullscreen**.
- **YouTube & Media Live Activity (While Not Hovering)**:
  - Displays mini album art on the left and a real-time animated **Audio Visualizer** on the right when media is playing.
  - **Sneak Peek Banner** pops down briefly whenever the track changes.
  - Full playback controls (Play/Pause, Next/Previous, live progress bar) for YouTube in browsers, Apple Music, Spotify, and system media.
  - Auto-reconnects after macOS Sleep/Wake.
- **File Shelf (Drag-to-Notch)**: Drag any file up to the notch to automatically open the Shelf and stash files temporarily, then drag them out into chats, browsers, or Finder anytime.
- **Clipboard History**: Automatically tracks your last 20 copied text snippets with 1-click re-copy.
- **Recent Downloads**: Watches `~/Downloads` in real time (zero-polling filesystem watcher) with fast downsampled image thumbnails (`ImageIO` + `NSCache`) and draggable file list.
- **AirDrop**: Drop files directly onto the notch to open macOS Share / AirDrop immediately.
- **Battery Indicator & Settings**: Native macOS Settings window (`⌘,`) with **Launch at Login**, hover/close timing, visualizer themes, and Menu Bar controls.

---

## Requirements

- **macOS 14.0 (Sonoma)** or later (Apple Silicon or Intel)
- **Xcode Command Line Tools** (`xcode-select --install`)

---

## Installation

Clone the repository and run the install script (builds an optimized Release binary and installs `/Applications/Happybar.app`):

```bash
git clone https://github.com/dompsk/Happybar.git
cd Happybar
bash Scripts/install.sh
open /Applications/Happybar.app
```

> **Tip:** To start Happybar automatically every time you log in, open **Settings (`⌘,`) → General → Launch at login**.

---

## Windows (in development)

Happybar for Windows is a separate native WinUI 3 app (the macOS build above cannot run on Windows). It is still in development: the interactive prototype works today, and the real app builds from source on a Windows machine.

### Try the prototype (any OS, incl. macOS)

No build needed — just open the prototype page in a browser:

```bash
git clone https://github.com/dompsk/Happybar.git
cd Happybar
# Option A: open the file directly
open windows/prototype/index.html        # macOS
# Option B: serve locally (enables clipboard copy in the prototype)
python3 -m http.server 8123 --directory windows/prototype
# then visit http://localhost:8123/
```

Click the small tab peeking out of the bottom-right of the taskbar to expand the panel; tabs (YouTube / Files / Shelf / Clipboard), media controls and `Esc` to close all work. Direct links: `?open`, `?open&pane=files`, `?open&pane=shelf`, `?open&pane=clipboard`. A recorded demo is at `windows/prototype/demo.mp4`.

### Build & run the real app (Windows machine required)

Prerequisites:

- Windows 10 build 19041+ or Windows 11
- Visual Studio 2022 with the **Universal Windows Platform development** and **Windows App SDK** workloads
- .NET 8 SDK

Then, in PowerShell:

```powershell
git clone https://github.com/dompsk/Happybar.git
cd Happybar\windows\Happybar.Windows
dotnet restore
dotnet build -c Release
```

Or open `Happybar.Windows.csproj` in Visual Studio and press **F5** to debug. The app shows a small strip at the bottom-right of the taskbar (left of the clock), coloured to blend with your taskbar theme; click it to expand the panel above the taskbar.

> **Note:** The Windows app has not had its first compile pass yet (it was scaffolded on macOS, where WinUI cannot build), so expect a few small fix-ups on the first build. See `windows/README.md` for the architecture, macOS→Windows API mapping and milestones.

---

## Usage & Keyboard Shortcuts

- **Hover** your cursor over the top notch (or click it) to expand.
- **Drag any file** to the collapsed notch to auto-open the **File Shelf** and drop it.
- Click the **Pin** button in the notch header to keep it open while working.
- Click the **Gear (`⚙`)** button or the **Menu Bar icon** to open **Settings**.

| Action | Shortcut |
| :--- | :--- |
| Toggle Notch Open / Close | `⌥ Space` |
| YouTube & Media | `⌥ 1` |
| File Shelf | `⌥ 2` |
| Clipboard History | `⌥ 3` |
| Recent Downloads | `⌥ 4` |
| AirDrop | `⌥ 5` |
| Open Settings | `⌘ ,` |
| Close Notch | `Esc` |

> **Note for Global Shortcuts:** If global shortcuts (`⌥Space`, `⌥1–5`) don't trigger from other apps, grant Happybar permission in **System Settings → Privacy & Security → Accessibility**.

---

## Uninstall

```bash
killall Happybar 2>/dev/null || true
rm -rf /Applications/Happybar.app
```
