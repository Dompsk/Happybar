#!/bin/zsh
set -e

if [ -z "$1" ]; then
  echo "Usage: $0 X.Y.Z"
  exit 1
fi

VERSION="$1"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

# Update install.sh version
sed -i '' "s/^VERSION=\".*\"/VERSION=\"$VERSION\"/" Scripts/install.sh
echo "$VERSION" > VERSION

# Commit, tag, push
git add Scripts/install.sh VERSION
git commit -m "chore: bump version to $VERSION"
git tag -a "v$VERSION" -m "Happybar $VERSION"
git push origin main
git push origin "v$VERSION" --no-verify

# Build and package app bundle
bash "$PROJECT_DIR/Scripts/install.sh" >/dev/null

# Verify the installed bundle actually carries this version.
# UpdateChecker builds its download URL as Happybar-{version}.zip (AppVersion.assetFileName),
# so the zip name below must match exactly or auto-update will 404.
INSTALLED_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" /Applications/Happybar.app/Contents/Info.plist)
if [ "$INSTALLED_VERSION" != "$VERSION" ]; then
  echo "Version mismatch: installed=$INSTALLED_VERSION expected=$VERSION"
  exit 1
fi
if [ -f /Applications/Happybar.app/Contents/Resources/VERSION ]; then
  BUNDLED_VERSION=$(tr -d ' \t\r\n' < /Applications/Happybar.app/Contents/Resources/VERSION)
  if [ "$BUNDLED_VERSION" != "$VERSION" ]; then
    echo "Bundled VERSION mismatch: bundled=$BUNDLED_VERSION expected=$VERSION"
    exit 1
  fi
fi
echo "Asset: Happybar-$VERSION.zip"

ZIP_PATH="/tmp/Happybar-$VERSION.zip"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent /Applications/Happybar.app "$ZIP_PATH"

# Create GitHub release with asset
if command -v gh >/dev/null 2>&1; then
  gh release create "v$VERSION" "$ZIP_PATH" --title "Happybar $VERSION" --notes "Release $VERSION. See CHANGELOG.md for details."
fi

echo "Released v$VERSION"