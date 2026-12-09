# Development Plan: Happybar on Macs Without a Notch

Goal: Make Happybar work on older/non-notch Macs (e.g., MacBook Air/Pro pre-notch, external displays) with the same core features as notched Macs, while keeping a notch-native experience on supported models.

## 1. Detection & Mode Selection
- Detect notch availability per screen using `NSScreen.safeAreaInsets.top > 0`.
- Add a user-facing mode in Settings:
  - `Auto` (default): use notch mode on notched screens, pill mode otherwise.
  - `Notch`: force notch UI (for testing).
  - `Pill`: force compact top-bar UI.
- Store mode in `@AppStorage("notchUIMode")`.
- Re-evaluate on screen change / app launch.

## 2. UI Adaptation
- Create a `PillShape` (rounded rectangle) for non-notch screens instead of `NotchShape` concave ears.
- Adjust collapsed height:
  - Notched: `max(32, safeAreaInsets.top)`
  - Non-notched: fixed `28–32` with small top margin under menu bar.
- Adjust top padding/positioning to avoid menu bar overlap.
- Keep expanded dimensions and tabs unchanged.
- Make the floating panel movable/draggable in pill mode (optional) to let users position it.

## 3. Window & Multi-Display Behavior
- Prefer the screen containing the notch if available; otherwise primary screen.
- In pill mode, center horizontally and place just below the menu bar.
- Re-position on `didChangeScreenParametersNotification`.
- Ensure `hideInFullscreen` behavior works for both modes.

## 4. Feature Parity
- All tabs (YouTube/Media, Shelf, Clipboard, Downloads, AirDrop) remain available.
- Live Activity collapsed view should still show album art + visualizer or download count.
- Global shortcuts and menu bar controls remain identical.
- Settings and onboarding (accessibility permission) remain identical.

## 5. Implementation Steps
1. Add `hasNotch` helper and `notchUIMode` setting.
2. Refactor `ContentView` to choose shape (NotchShape vs PillShape) based on mode.
3. Adjust height/padding/positioning logic for non-notch.
4. Add optional drag-to-move in pill mode.
5. Update `AppDelegate.positionPanel` for mode-specific placement.
6. Add Settings UI for mode selection.
7. Add screenshots/docs for both modes.

## 6. Testing
- Test on non-notch Mac or external display.
- Verify no overlap with menu bar.
- Verify collapsed/expanded animations.
- Verify drag-out from Shelf and downloads still works.
- Verify global shortcuts and accessibility permission flow.

## 7. Risks
- Menu bar height varies by display/scale; use `NSScreen.visibleFrame` rather than hardcoded offsets.
- Some older Macs may have different safe area behavior; fallback to pill mode.
- Avoid breaking existing notched UI; gate changes behind mode detection.