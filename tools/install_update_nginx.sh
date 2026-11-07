#!/usr/bin/env bash
# Compatibility entry point: updates are hosted on hsna; see deploy/README.md.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
exec python3 "$ROOT/tools/deploy_hsna.py" "$@"
