#!/bin/sh
# Verify asset hashes, import Codex's glb files headlessly (fail on any import warning/error), then assert bones/animations.
cd "$(dirname "$0")/.." || exit 1
# Asset lock: Codex's frozen v1 hashes; any drift or missing file fails the suite.
sha256sum -c blender/V1_SHA256SUMS --quiet || { echo "FAIL: assets differ from blender/V1_SHA256SUMS"; exit 1; }
echo "sha256: all $(wc -l < blender/V1_SHA256SUMS) files match blender/V1_SHA256SUMS"
# b36: --check only. These tools rewrite glb uris / .import settings; the suite must never change shipped imports (b35's
# run reset 258 size limits). When they report stale settings, run them by hand (without --check), then --import.
python3 tools/dedupe_textures.py --check || { echo "FAIL: dedupe_textures.py --check (run it without --check by hand)"; exit 1; }  # byte-identical kit textures ship once (glb uris -> one png, the copies skipped; CHECKPOINT-pack.md)
python3 tools/texture_imports.py --check || { echo "FAIL: texture_imports.py --check (run it without --check by hand)"; exit 1; }  # 3D textures VRAM compressed + mipmapped (memory); new pngs get theirs after the first import
cd game || exit 1
LOG=$(mktemp)
godot --headless --import > "$LOG" 2>&1
python3 ../tools/texture_imports.py --check > /dev/null || { echo "FAIL: new pngs need tools/texture_imports.py (by hand)"; exit 1; }
# ponytail: the Terrain3D editor plugin leaks a few objects when --import exits; those exit-time leak
# reports are not import problems, so they are filtered out.
if grep -iE "warning|error" "$LOG" | grep -vE "leaked|still in use at exit|another project.godot at res://web_demo"; then echo "FAIL: import warnings/errors above"; exit 1; fi
echo "import: no warnings or errors"
godot --headless -s ../tools/check_assets.gd
