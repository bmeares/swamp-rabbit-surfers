#!/usr/bin/env bash
# b40 MOVE: sync the tree to the Mac and take the MOVE stills (skate stance / sprint stride from the follow camera,
# ear-hop icons mid-air, skate-on-feet close-ups, store padlocks) at 1280x800. Run on the Linux box while holding
# /tmp/srs-mac.lock:   tools/mac_b40_move.sh <local_out_dir>
set -euo pipefail
OUT=${1:?local out dir}
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-move
G='~/godot/Godot.app/Contents/MacOS/Godot'
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b40-feel ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && $G --headless --path . --import > /tmp/srs_move_import.log 2>&1; tail -1 /tmp/srs_move_import.log; sysctl vm.swapusage"
ssh mac "rm -rf /tmp/srs_move; mkdir -p /tmp/srs_move; cd ~/$DST && SRS_MAX_LOAD=99 tools/mac_isolated_run.sh $G --audio-driver Dummy --path game --rendering-driver metal --resolution 1280x800 -s res://player/tests/render_b40_move.gd -- --render --out=/tmp/srs_move ${ONLY:+--only=$ONLY} > /tmp/srs_move/render.log 2>&1; grep -E 'B40MV (store|DONE)|SCRIPT ERROR' /tmp/srs_move/render.log | cut -c1-200 | tail -12; ls /tmp/srs_move/*.png | wc -l"
mkdir -p "$OUT"
rsync -a mac:/tmp/srs_move/ "$OUT/"
