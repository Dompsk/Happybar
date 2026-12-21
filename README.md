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
- **Clipboard History**: Keeps up to 25 recent text and image entries for one-click re-copy, with pinned entries kept until removed.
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

> **Stable Accessibility trust:** Rebuilds reset Accessibility permission because the binary is ad-hoc signed with a new signature each time. For a stable signature across rebuilds, run `bash Scripts/sign-local.sh --install` (ad-hoc signed with a fixed identifier).

---

## AI activity in the notch

After installing Happybar, run `python3 Scripts/connect-ai.py` to connect Claude Code, Codex, Gemini CLI, Google Antigravity and OpenCode 2 on this Mac. Reopen the clients to load the integrations. In Codex, review the Happybar hooks in Settings → Hooks or `/hooks`. The installer merges the handlers into the existing configuration.

Happybar also detects Claude desktop app activity by watching its local app-storage directories for sustained file changes (metadata only, never file contents). This shows coarse start/done activity in the notch but no tool detail and no quota. Toggle it in **Settings → AI Activity → Claude desktop app activity**.

The collapsed notch shows the agent, current tool activity and turn completion. The percentage is quota **used** in a five-hour window. Codex reads a recent five-hour rate-limit record from the turn's local rollout. Claude Code supplies usage through its status line when available. The connector preserves custom status lines. A dash means no current five-hour measurement, including Gemini CLI, Antigravity and OpenCode events without quota data.

Hover the OpenCode quota value to see the tokens used in the last five hours per model: input, output, cache read, reasoning and step count, read from OpenCode's local database.

Gemini's mascot plays one of two animated pixel-star GIFs (`Resources/ai-activity/gemini-star-red.gif` / `gemini-star-small.gif`), picked at random on each phase change; Antigravity reuses the same star. With Reduce Motion or silhouette mode the star shows a static white first frame, and the GIFs fall back to the original gradient star if they are missing.

### OpenCode Go allowance (optional)

With a personal OpenCode Go API key, the OpenCode tooltip also shows your remaining Go allowance for the rolling five-hour, weekly and monthly windows, with reset times. Without a key, the tooltip shows only the local per-model detail.

1. Create a personal API key at [opencode.ai/console](https://opencode.ai/console).
2. Add it to `~/.config/opencode/opencode.json` (or `$XDG_CONFIG_HOME/opencode/opencode.json`):

   ```json
   {
     "provider": {
       "opencode-go": {
         "options": {
           "apiKey": "YOUR_KEY"
         }
       }
     }
   }
   ```

Happybar reads this key only from that file, sends it solely to `https://opencode.ai/inference/go/v1/usage`, and never stores or logs it. Usage is fetched at most once per 60 seconds and cached in `~/Library/Caches/com.dompsk.happybar/go-usage-cache.json`, which contains usage numbers and timestamps only. If the fetch fails, the last result is kept for up to 10 minutes, then the Go section is hidden.

## Usage & Keyboard Shortcuts

- **Hover** your cursor over the top notch (or click it) to expand.
- **Drag any file** to the collapsed notch to auto-open the **File Shelf** and drop it.
- Click the **Pin** button in the notch header to keep it open while working.
- Click the **Gear (`⚙`)** button or the **Menu Bar icon** to open **Settings**.

| Action | Shortcut |
| :--- | :--- |
| Toggle Notch Open / Close | `⌥ Space` |
| YouTube & Media | `⌥ 1` |
| Recent Downloads | `⌥ 2` |
| File Shelf | `⌥ 3` |
| Clipboard History | `⌥ 4` |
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
