#!/bin/bash
# Build the shareable Godot web export: stage (web tier) -> import -> export -> precompress -> host files.
#   game/web/export_web.sh [--simplify] [--skip-stage]
# Needs: Godot 4.7.2 + web templates (web_dlink_release.zip: Terrain3D is a GDExtension), node + gltfpack (npx), python3 brotli.
# Godot runs go through the agents' wrapper when GD is set (GD=/path/to/gd), else plain `godot`.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GD="${GD:-godot}"
OUT="$ROOT/build/b3-web-godot"
STAGE="$OUT/_stage"
if [ "${1:-}" != "--skip-stage" ]; then
	python3 "$ROOT/game/web/build_stage.py" --keep-cache ${1:-}
	GD_EXCLUSIVE=1 $GD --headless --path "$STAGE" --import
fi
rm -f "$OUT"/index.* "$OUT"/*.wasm "$OUT"/*.pck "$OUT"/*.br "$OUT"/*.gz
GD_EXCLUSIVE=1 $GD --headless --path "$STAGE" --export-release Web "$OUT/index.html"
cp "$ROOT/game/web/serve.py" "$OUT/serve.py"
cp "$ROOT/game/web/_headers" "$OUT/_headers"
cp "$ROOT/game/web/README-web.txt" "$OUT/README.txt"
python3 "$ROOT/game/web/precompress.py" "$OUT"
ls -la "$OUT"
