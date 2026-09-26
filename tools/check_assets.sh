#!/bin/sh
# Verify asset hashes, import Codex's glb files headlessly (fail on any import warning/error), then assert bones/animations.
cd "$(dirname "$0")/.." || exit 1
# Asset lock: Codex's frozen v1 hashes; any drift or missing file fails the suite.
sha256sum -c blender/V1_SHA256SUMS --quiet || { echo "FAIL: assets differ from blender/V1_SHA256SUMS"; exit 1; }
echo "sha256: all $(wc -l < blender/V1_SHA256SUMS) files match blender/V1_SHA256SUMS"
python3 tools/dedupe_textures.py  # byte-identical kit textures ship once (glb uris -> one png, the copies skipped; CHECKPOINT-pack.md)
python3 tools/texture_imports.py  # 3D textures VRAM compressed + mipmapped (memory); new pngs get theirs after the first import
cd game || exit 1
LOG=$(mktemp)
godot --headless --import > "$LOG" 2>&1
python3 ../tools/texture_imports.py | grep -q "changed: 0" || godot --headless --import >> "$LOG" 2>&1
# ponytail: the Terrain3D editor plugin leaks a few objects when --import exits; those exit-time leak
# reports are not import problems, so they are filtered out.
if grep -iE "warning|error" "$LOG" | grep -vE "leaked|still in use at exit"; then echo "FAIL: import warnings/errors above"; exit 1; fi
echo "import: no warnings or errors"
godot --headless -s ../tools/check_assets.gd
