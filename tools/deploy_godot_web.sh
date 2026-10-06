#!/usr/bin/env bash
# Publish a completed threaded web export through nginx's /greenville/ location.
# nginx must already include game/web/nginx-greenville.conf in its HTTPS server.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${SRS_GODOT_BUILD:-$ROOT/build/b9-web-godot}"
RELEASE="${SRS_RELEASE_LABEL:-b9}-$(date -u +%Y%m%dT%H%M%SZ)"
DEST="/var/www/greenville/releases/$RELEASE"
python3 - "$BUILD" <<'PY'
from pathlib import Path
import gzip, hashlib, sys
p = Path(sys.argv[1])
assert 'GODOT_THREADS_ENABLED = true' in (p / 'index.html').read_text(), 'expected threaded export'
for name in ['index.html', 'index.js', 'index.wasm', 'index.pck']:
    raw = (p / name).read_bytes()
    compressed = gzip.decompress((p / (name + '.gz')).read_bytes())
    assert hashlib.sha256(raw).digest() == hashlib.sha256(compressed).digest(), f'stale compressed {name}'
PY
sudo -n mkdir -p "$DEST"
for file in "$BUILD"/index.*; do
    sudo -n install -m 644 "$file" "$DEST/"
done
# Matching mtimes let nginx revalidate compressed and uncompressed copies consistently.
for file in "$BUILD"/index.*.gz; do
    name="$(basename "$file" .gz)"
    sudo -n touch -r "$DEST/$name" "$DEST/$name.gz"
done
sudo -n ln -s "releases/$RELEASE" /var/www/greenville/current.next
sudo -n mv -Tf /var/www/greenville/current.next /var/www/greenville/current
sudo -n nginx -t
sudo -n systemctl reload nginx
printf 'Published %s at https://bmeares.com/greenville/\n' "$DEST"
