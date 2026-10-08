#!/usr/bin/env bash
# b40 HOME: sync the tree to the Mac and take the home stills (tools/render_b40_home.gd --render).
# Run on the Linux box while holding /tmp/srs-mac.lock:  tools/mac_b40_home.sh <local_out_dir>
set -euo pipefail
OUT=${1:?local out dir}
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-home
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b40-char ~/$DST 2>/dev/null || cp -cR ~/projects/srs-b39-cast ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --import > /tmp/srs_home_import.log 2>&1; tail -2 /tmp/srs_home_import.log; sysctl vm.swapusage"
ssh mac "rm -rf /tmp/srs_home_out; mkdir -p /tmp/srs_home_out; cd ~/$DST/game && SRS_MAX_LOAD=100 ~/$DST/tools/mac_isolated_run.sh ~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal --resolution 1600x900 -s res://../tools/render_b40_home.gd -- --render --out=/tmp/srs_home_out ${ONLY:+--only=$ONLY} > /tmp/srs_home.log 2>&1; grep -E 'B40H|SCRIPT ERROR' /tmp/srs_home.log | head -80"
mkdir -p "$OUT"
rsync -a mac:/tmp/srs_home_out/ "$OUT/"
