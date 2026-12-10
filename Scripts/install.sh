#!/bin/zsh
set -e
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Happybar"
BUNDLE_ID="com.dompsk.happybar"
VERSION="1.2.6"
BUILD_DIR="$PROJECT_DIR/.build/release"
APP_DIR="/Applications/$APP_NAME.app"

cd "$PROJECT_DIR"
swift build -c release

# Assemble bundle
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BUILD_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

# Bundle app icon
if [ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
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
