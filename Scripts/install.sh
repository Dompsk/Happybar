#!/bin/zsh
set -e
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Happybar"
BUNDLE_ID="com.dompsk.happybar"
VERSION="1.5.19"
# Single source of truth: repo-root VERSION file overrides the fallback above.
# release.sh keeps both in sync; install.sh always prefers VERSION.
if [ -f "$PROJECT_DIR/VERSION" ]; then
    VERSION=$(tr -d ' \t\r\n' < "$PROJECT_DIR/VERSION")
fi
BUILD_DIR="$PROJECT_DIR/.build/release"
APP_DIR="/Applications/$APP_NAME.app"

cd "$PROJECT_DIR"
# Avoid SwiftPM's shared Library caches, which may be read-only in restricted setups.
swift build -c release --disable-dependency-cache --manifest-cache local

# Assemble bundle
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BUILD_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

cp "$BUILD_DIR/HappybarActivity" "$APP_DIR/Contents/MacOS/"
cp -R "$PROJECT_DIR/Resources/ai-activity" "$APP_DIR/Contents/Resources/"

# Bundle app icon
if [ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

# Bundle VERSION file so AppVersion.current can fall back to it if Info.plist is missing
if [ -f "$PROJECT_DIR/VERSION" ]; then
    cp "$PROJECT_DIR/VERSION" "$APP_DIR/Contents/Resources/VERSION"
fi

# Bundle MediaRemote adapter (for Now Playing / YouTube control, like boring.notch)
ADAPTER_SRC="$PROJECT_DIR/Resources/mediaremote-adapter"
if [ -d "$ADAPTER_SRC" ]; then
    mkdir -p "$APP_DIR/Contents/Resources" "$APP_DIR/Contents/Frameworks"
    cp "$ADAPTER_SRC/mediaremote-adapter.pl" "$APP_DIR/Contents/Resources/mediaremote-adapter.pl"
    chmod +x "$APP_DIR/Contents/Resources/mediaremote-adapter.pl"
    rm -rf "$APP_DIR/Contents/Frameworks/MediaRemoteAdapter.framework"
    cp -R "$ADAPTER_SRC/MediaRemoteAdapter.framework" "$APP_DIR/Contents/Frameworks/"
fi

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Happybar displays your upcoming calendar events in the notch widget.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Happybar displays your upcoming calendar events in the notch widget.</string>
</dict>
</plist>
PLIST

echo "Installed $APP_DIR"
