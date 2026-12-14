# Pure Black Panel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Flatten every decorative surface fill on the Happybar notch panel to transparent so the whole panel interior is uniform `Color.black` (R0 G0 B0), blending into a fully black screen.

**Architecture:** The panel main fill is already `Color.black` in `ContentView`. The gray appearance comes from `Color.white.opacity(0.03...0.16)` fills layered in individual views plus a white stroke around the panel shape. This plan removes those fills/stroke file by file, keeping only semantic highlights (selected states, drop-zone borders, progress track, feedback icons).

**Tech Stack:** Swift 6, SwiftUI (macOS 14+), SPM (`swift build`), `Scripts/install.sh` for manual .app assembly.

**Spec:** `docs/superpowers/specs/2026-12-15-pure-black-panel-design.md`

## Global Constraints

- Panel fill remains `Color.black` in `ContentView.swift` — do not change it.
- Keep semantic highlights: selected filter chip (blue 0.35), selected calendar day (blue), progress-bar track, copied checkmark (green), recording play badge, drop-zone dashed borders, search-field hairline border.
- Settings window and Mini Player are out of scope and unchanged.
- No new settings/toggles, no new dependencies.
- Build must stay green: `swift build` and `bash Scripts/install.sh` both succeed.

## Review Focus

- Bright wallpaper behind the panel: with no stroke, the panel edge is defined only by its shadow and content — expect it to look like a floating black cut-out, which is the intent.
- Selected tab must remain obvious without its capsule fill (white semibold text vs gray others).
- Shelf/AirDrop drop zones must still read as drop targets without fill (dashed border + targeted state coloring carry this).
- Clipboard "copied" feedback must remain visible without the row fill (green checkmark icon).
- Header icon buttons must remain readable without circle fills (icon brightness encodes hover/active).

---

### Task 1: Flatten decorative fills on the notch panel

**Files:**
- Modify: `Sources/Happybar/Views/ContentView.swift`
- Modify: `Sources/Happybar/Views/TabSelectionView.swift`
- Modify: `Sources/Happybar/Views/DownloadsView.swift`
- Modify: `Sources/Happybar/Views/FileListView.swift`
- Modify: `Sources/Happybar/Views/FileThumbnail.swift`
- Modify: `Sources/Happybar/Views/ShelfView.swift`
- Modify: `Sources/Happybar/Views/ClipboardView.swift`
- Modify: `Sources/Happybar/Views/AirDropView.swift`
- Modify: `Sources/Happybar/Views/YouTubeView.swift`
- Modify: `Sources/Happybar/Views/CalendarWidgetView.swift`

**Interfaces:**
- Consumes: nothing.
- Produces: an all-`#000` panel interior; Task 2 verifies pixel values and installs.

- [ ] **Step 1: ContentView** — remove the panel-shape stroke overlay entirely; battery pill background → `Color.clear`; `HeaderIconButton` circle fill → `Color.clear` in all states (active distinguished by blue icon, hover by white 0.95).
- [ ] **Step 2: TabSelectionView** — remove container capsule background and selected-tab capsule fill (drop the `matchedGeometryEffect` background); selected tab text weight → `.semibold`, unselected stays gray `.medium`.
- [ ] **Step 3: DownloadsView** — search field background → `Color.clear` plus hairline `stroke(Color.white.opacity(0.08), lineWidth: 0.8)` on its rounded rect; unselected filter chip fill → `Color.clear` (selected blue kept); recording row background → `Color.clear` (play badge kept).
- [ ] **Step 4: FileListView / FileThumbnail** — file row background → `Color.clear`; thumbnail placeholder background → `Color.clear`.
- [ ] **Step 5: ShelfView** — Clear button capsule → `Color.clear`; both drop-zone fills → `Color.clear` (dashed strokes kept); item card background → `Color.clear`; remove-button circle background → `Color.clear`.
- [ ] **Step 6: ClipboardView** — Pause/Resume and Clear capsules → `Color.clear`; entry row fill → `Color.clear` in both normal and copied states (green checkmark kept).
- [ ] **Step 7: AirDropView / YouTubeView / CalendarWidgetView** — AirDrop drop-zone fill → `Color.clear` (dashed stroke kept); artwork placeholder → `Color.clear` (progress track kept); calendar today-cell fill → `Color.clear` (selected-day blue kept), connect-card and event-row backgrounds → `Color.clear`.
- [ ] **Step 8: Grep audit**

Run: `grep -rn "white.opacity" Sources/Happybar/Views`
Expected: remaining hits only in the kept exceptions — dividers, progress track, drop-zone/search hairline strokes, shelf remove icon tint, and SettingsView (out of scope).

- [ ] **Step 9: Build**

Run: `swift build`
Expected: Build complete, no errors.

### Task 2: Install and verify true-black pixels

**Files:**
- Test: live app screenshot (no code changes expected)

**Interfaces:**
- Consumes: Task 1 result.
- Produces: pixel-verified pure-black panel on the user's screen.

- [ ] **Step 1: Install and relaunch**

Run: `bash Scripts/install.sh && killall Happybar; open /Applications/Happybar.app`
Expected: `Installed /Applications/Happybar.app`, new process running.

- [ ] **Step 2: Screenshot + pixel sample**

Expand the panel (hover top-center notch), run `screencapture -x screen.png`, sample logical points: panel background gap, a file-row area in Files tab, a calendar event row in YouTube tab, tab-bar area.
Expected: every sampled interior point measures R0 G0 B0 except kept semantic highlights.

- [ ] **Step 3: Visual check with user**

User confirms the panel blends into black wallpaper like the desktop widgets, selected tab/chips/drop zones still read clearly, over both black and bright wallpapers.
Expected: user confirms; any readability miss loops back to Task 1 for that one element only.

- [ ] **Step 4: Commit**

```bash
git add Sources/Happybar/Views docs/superpowers/specs/2026-12-15-pure-black-panel-design.md docs/superpowers/plans/2026-12-15-pure-black-panel.md
git commit -m "feat(ui): flat pure-black notch panel"
```
