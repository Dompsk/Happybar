# Targeted Media Playback (No Apple Music Hijack) — Design

Date: 2026-12-16
Status: Approved by user (Approach A: send transport commands to the originating app)

## Intent

Pressing Play in the Happybar panel often launches/foregrounds Apple
Music instead of resuming the YouTube video paused in the browser.
Root cause (verified in code):

- `NowPlayingController.togglePlay()/play()` sends an untargeted
  MediaRemote command (perl adapter → `MRMediaRemoteSendCommand`).
  The system routes it to the currently registered now-playing app.
- When the browser's MediaSession registration has gone stale (tab
  paused for a while / suspended), that routing lands on Apple Music,
  which auto-launches and fronts itself.
- Happybar already tracks the originating app (`bundleIdentifier`
  published from the now-playing payload stream) but never uses it
  when sending commands.

## Goals

- Transport commands (play/pause/toggle/next/previous) go to the app
  that originated the displayed track, via the private
  `MRMediaRemoteSendCommandToApp(command, bundleId)` API loaded from
  the system MediaRemote framework.
- If that targeted call is unavailable (symbol missing / load fails)
  and the known bundle is not Apple Music, send nothing — never fall
  back to an untargeted command that could hijack to Music.
- Apple Music as the originating app keeps today's behaviour
  (untargeted adapter send, which targets Music in practice).
- Unknown bundle (empty) keeps today's untargeted behaviour.

## Non-goals

- No browser AppleScript/JS automation (fallback escalation only if
  the targeted private API proves unusable live).
- No change to now-playing info streaming, artwork, progress, or the
  optimistic UI updates in togglePlay/play/pause.
- No seek/shuffle/repeat changes (no UI calls them today except via
  adapter `seek` unused paths — transport only).

## Constraints

- Targeted send implemented in `NowPlayingController` via
  `dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/Versions/A/MediaRemote")`
  + `dlsym("MRMediaRemoteSendCommandToApp")`, called as
  `@convention(c) (UInt32, CFString) -> Void`; handle/symbol cached
  after first resolution. All failures are silent no-ops (existing
  fire-and-forget character preserved; commands run off the main
  actor as today).
- Bundle id guard: non-empty, no whitespace; taken from the current
  published `bundleIdentifier` at send time.
- `com.apple.Music` and empty bundle → existing adapter path
  unchanged (perl adapter process, same arguments).

## Design

`sendCommand(_:)` becomes:

1. `let bundle = bundleIdentifier`
2. If `!bundle.isEmpty && bundle != "com.apple.Music"`:
   targeted MediaRemote call via dlopen/dlsym; on any failure, return
   without sending (no untargeted fallback).
3. Else: existing perl adapter untargeted send, byte-identical.

Optimistic `isPlaying` toggles in callers stay as they are (a dead
tab targeted no-op self-corrects on the next info payload, as today).

## Verification

- `swift build` clean in touched file.
- Live test with YouTube paused in the browser: pause via panel,
  wait until the browser registration is stale-prone (≥10s), press
  Play in the panel → browser video resumes and Apple Music does NOT
  come forward (frontmost app stays the browser / panel). If the
  targeted private call is a no-op in practice (entitlement), the
  result must still be "Music does not front" and the follow-up is
  the browser-automation variant.
- Spotify/Music-origin tracks still control normally (untargeted
  path unchanged for com.apple.Music; Spotify bundle targeted or
  adapter path both reach Spotify only).
