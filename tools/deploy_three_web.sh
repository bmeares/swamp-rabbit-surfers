#!/usr/bin/env bash
# Atomic nginx publication of the completed Three.js release.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${SRS_THREE_BUILD:-$ROOT/build/b6-web-three}"
RELEASE="b6-$(date -u +%Y%m%dT%H%M%SZ)"
DEST="/var/www/greenville/three-releases/$RELEASE"
test -s "$BUILD/index.html"
test -s "$BUILD/data/meta.json"
test -s "$BUILD/models/lm_liberty_bridge.glb"
sudo -n mkdir -p "$DEST"
sudo -n cp -a "$BUILD/." "$DEST/"
sudo -n find "$DEST" -type d -exec chmod 755 {} +
sudo -n find "$DEST" -type f -exec chmod 644 {} +
sudo -n ln -s "three-releases/$RELEASE" /var/www/greenville/three.next
sudo -n mv -Tf /var/www/greenville/three.next /var/www/greenville/three
sudo -n nginx -t
sudo -n systemctl reload nginx
printf 'Published %s at https://bmeares.com/greenville/v2/\n' "$DEST"
