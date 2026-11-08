#!/bin/bash
# Build the shareable Godot web export: stage (full content) -> import -> export -> precompress -> host files.
#   game/web/export_web.sh [--simplify] [--skip-stage]
# Needs: repository-pinned Godot + matching web templates (web_release.zip: HTTPS with COOP/COEP), node + gltfpack (npx), python3 brotli.
# Godot runs go through the agents' wrapper when GD is set (GD=/path/to/gd), else plain `godot`.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GD="${GD:-godot}"
OUT="${SRS_WEB_OUT:-$ROOT/build/current-web-godot}"
STAGE="$OUT/_stage"
if [ "${1:-}" != "--skip-stage" ]; then
	python3 "$ROOT/game/web/build_stage.py" --out "$STAGE" --keep-cache --full-content ${1:-}
fi
# Refresh export options even when reusing imported assets with --skip-stage.
python3 - "$ROOT/game/export_presets.cfg" "$STAGE/export_presets.cfg" <<'PYCFG'
import pathlib, re, sys
cfg = pathlib.Path(sys.argv[1]).read_text()
m = re.search(r'(\[preset\.(\d+)\]\n\nname="Web".*?)(?=\n\[preset\.\d+\]\n|\Z)', cfg, re.S)
if not m:
    raise SystemExit("no Web export preset")
blk = m.group(1).replace("[preset." + m.group(2), "[preset.0")
blk = re.sub(r'export_path=".*"', 'export_path="../index.html"', blk)
p = pathlib.Path(sys.argv[2])
if p.exists():
    p.unlink()  # staging may contain hard links; never overwrite one
p.write_text(blk + "\n")
PYCFG
# Keep Web's streamed physical ground outside the round scenery-clipping lease.
# Run before any Godot load, including when reusing a stage with --skip-stage.
python3 "$ROOT/tools/patch_web_race_terrain.py" --stage "$STAGE"
# Terrain3D is excluded from Web; its unused branch must still parse without
# native class type annotations. This replaces only the staged hard-linked file.
python3 "$ROOT/tools/patch_web_native_types.py" --stage "$STAGE"
if [ "${1:-}" != "--skip-stage" ]; then
	GD_EXCLUSIVE=1 $GD --headless --path "$STAGE" --import
fi
python3 - "$OUT" <<'PYCLEAN'
from pathlib import Path
import sys
for file in Path(sys.argv[1]).iterdir():
    if file.is_file() and (file.name.startswith("index.") or file.suffix in (".wasm", ".pck", ".br", ".gz")):
        file.unlink()
PYCLEAN
GD_EXCLUSIVE=1 $GD --headless --path "$STAGE" --export-release Web "$OUT/index.html"
cp "$ROOT/game/web/serve.py" "$OUT/serve.py"
cp "$ROOT/game/web/_headers" "$OUT/_headers"
cp "$ROOT/game/web/README-web.txt" "$OUT/README.txt"
python3 "$ROOT/game/web/precompress.py" "$OUT"
ls -la "$OUT"
