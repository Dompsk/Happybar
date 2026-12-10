#!/bin/zsh
set -e

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

# Single source of truth: repo-root VERSION file.
# Fall back to install.sh VERSION= for old branches that predate VERSION.
CURRENT=$(tr -d ' \t\r\n' < VERSION 2>/dev/null || true)
if [ -z "$CURRENT" ]; then
  CURRENT=$(grep '^VERSION=' Scripts/install.sh | head -1 | sed -E 's/^VERSION="([^"]+)"/\1/')
fi

LAST=$(git show origin/main:VERSION 2>/dev/null | tr -d ' \t\r\n' || true)
if [ -z "$LAST" ]; then
  LAST=$(git show origin/main:Scripts/install.sh 2>/dev/null | grep '^VERSION=' | head -1 | sed -E 's/^VERSION="([^"]+)"/\1/' || echo "0.0.0")
fi
if [ -z "$LAST" ]; then LAST="0.0.0"; fi

python3 - "$CURRENT" "$LAST" <<'PY'
import sys
def parse(v):
    return tuple(int(x) for x in v.split('.') if x.isdigit())
cur, last = sys.argv[1], sys.argv[2]
if parse(cur) <= parse(last):
    print(f"Version not bumped: current={cur}, last={last}")
    print("Fix: bump the repo-root VERSION file (or run Scripts/release.sh X.Y.Z) before pushing.")
    sys.exit(1)
print(f"Version OK: {cur} > {last}")
PY
