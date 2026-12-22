#!/usr/bin/env bash
# Publish a completed threaded Godot export to hsna /play/ (dry run unless --execute --notified-bennett NOTE).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${SRS_GODOT_BUILD:-$ROOT/build/current-web-godot}"
python3 - "$BUILD" <<'PYCHECK'
from pathlib import Path
import gzip, hashlib, sys
p = Path(sys.argv[1])
assert 'GODOT_THREADS_ENABLED = true' in (p / 'index.html').read_text(), 'expected threaded export'
for name in ['index.html', 'index.js', 'index.wasm', 'index.pck']:
    raw = (p / name).read_bytes()
    compressed = gzip.decompress((p / (name + '.gz')).read_bytes())
    assert hashlib.sha256(raw).digest() == hashlib.sha256(compressed).digest(), f'stale compressed {name}'
PYCHECK
exec python3 "$ROOT/tools/deploy_hsna.py" web --web-build "$BUILD" "$@"
