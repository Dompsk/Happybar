#!/bin/zsh
set -e

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

CURRENT=$(grep '^VERSION=' Scripts/install.sh | head -1 | sed -E 's/^VERSION="([^"]+)"/\1/')
LAST_TAG=$(git describe --tags --abbrev=0 2>/dev/null || echo "0.0.0")
LAST=${LAST_TAG#v}

python3 - "$CURRENT" "$LAST" <<'PY'
import sys
def parse(v):
    return tuple(int(x) for x in v.split('.') if x.isdigit())
cur, last = sys.argv[1], sys.argv[2]
if parse(cur) <= parse(last):
    print(f"Version not bumped: current={cur}, last={last}")
    sys.exit(1)
print(f"Version OK: {cur} > {last}")
PY