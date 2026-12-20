#!/usr/bin/env bash
# Ad-hoc sign Happybar with a stable identifier so macOS Accessibility trust
# survives rebuilds/updates (unsigned binaries get a new signature each build).
# Usage:
#   Scripts/sign-local.sh [--install]
# Without --install, signs the built app in place (default .build release or
# /Applications/Happybar.app if present). With --install, builds, installs to
# /Applications and signs there.

set -euo pipefail

IDENTIFIER="com.dompsk.happybar"
APP_NAME="Happybar.app"

INSTALL=false
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=true ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

if $INSTALL; then
    bash "$(dirname "$0")/install.sh"
fi

# Resolve target app path
if [[ -d "/Applications/$APP_NAME" ]]; then
    APP_PATH="/Applications/$APP_NAME"
elif [[ -d ".build/release/$APP_NAME" ]]; then
    APP_PATH=".build/release/$APP_NAME"
elif [[ -d ".build/debug/$APP_NAME" ]]; then
    APP_PATH=".build/debug/$APP_NAME"
else
    echo "Could not find $APP_NAME to sign." >&2
    exit 1
fi

echo "Signing $APP_PATH with identifier $IDENTIFIER ..."
codesign --force --deep --sign - --identifier "$IDENTIFIER" "$APP_PATH"

echo "Verifying signature ..."
codesign --verify --deep --strict "$APP_PATH" && echo "OK: stable ad-hoc signature applied."
echo "Note: Accessibility trust must be granted once in System Settings; it will persist across future signed rebuilds."