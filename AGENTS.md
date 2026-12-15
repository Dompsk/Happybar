# Happybar

Happybar is a native macOS utility that expands the notch area into a panel for media playback, file transfers, clipboard history, and recent downloads.

## macOS development

- The Swift package targets macOS 14 or later and uses Swift tools 6.0. Run `swift build` and `swift test` from the repository root.
- Start with `Sources/Happybar/AppDelegate.swift` for app lifecycle and panel behavior. SwiftUI screens live in `Sources/Happybar/Views`, system integrations in `Sources/Happybar/Services`, and trackpad features in `Sources/Happybar/MacbookHub`.
- File filtering, shelf storage, and clipboard history logic live in `Sources/HappybarCore`. Their tests live in `Tests/HappybarCoreTests`.
- Use [the smoke test](docs/SMOKE_TEST.md) for interactive checks. For a packaged build, `bash Scripts/install.sh` builds and installs the app in `/Applications`.
