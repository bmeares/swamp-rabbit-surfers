#!/bin/bash
# Full-content Godot browser export. Needs the matching web_release.zip (installed or
# SRS_WEB_TEMPLATE=/path/to/web_release.zip), Python Pillow and brotli.
#   game/web/export_web.sh [--simplify | --skip-stage]
# --simplify also needs node and gltfpack. --skip-stage reuses imported game assets.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GD="${GD:-${GODOT:-godot}}"
OUT="${SRS_WEB_OUT:-$ROOT/build/current-web-godot}"
# Godot resolves a relative export path against --path, unlike the staging tools.
[[ "$OUT" == /* ]] || OUT="$PWD/$OUT"
STAGE="$OUT/_stage"
if (( $# > 1 )) || [[ ${1:-} != "" && $1 != --simplify && $1 != --skip-stage ]]; then
	echo "usage: $0 [--simplify | --skip-stage]" >&2
	exit 2
fi
python3 "$ROOT/game/web/build_stage.py" --out "$STAGE" --keep-cache --full-content "$@"
# Even unused Terrain3D branches must parse before the first Godot load.
python3 "$ROOT/tools/patch_web_native_types.py" --stage "$STAGE"

run_godot() {
	# Godot can return success despite a script parse error in an autoload.
	GD_EXCLUSIVE=1 "$GD" --headless --path "$STAGE" "$@" 2>&1 |
		awk '{ print } /SCRIPT ERROR:|ERROR: Failed to load script/ { failed = 1 }
			END { if (failed) { print "Web export stopped due to script errors" > "/dev/stderr"; exit 1 } }'
}
if [[ ${1:-} != --skip-stage ]]; then
	run_godot --import
fi
python3 - "$OUT" <<'PYCLEAN'
from pathlib import Path
import sys
for file in Path(sys.argv[1]).iterdir():
    if (file.is_file() or file.is_symlink()) and (file.name.startswith("index.") or file.name in ("serve.py", "_headers", "README.txt")):
        file.unlink()
PYCLEAN
run_godot --export-release Web "$OUT/index.html"
cp "$ROOT/game/web/serve.py" "$OUT/serve.py"
cp "$ROOT/game/web/_headers" "$OUT/_headers"
cp "$ROOT/game/web/README-web.txt" "$OUT/README.txt"
python3 "$ROOT/game/web/precompress.py" "$OUT"
ls -la "$OUT"
