#!/usr/bin/env bash
# b40 UX: sync the tree to the Mac and take the UX stills (new-game Wardrobe at many sizes, plain and touch; New Game ->
# opening -> play frame sequence per difficulty). Run on the Linux box while holding /tmp/srs-mac.lock:
#   tools/mac_b40_ux.sh <local_out_dir> [levels, default 0,2]
set -euo pipefail
OUT=${1:?local out dir}
LEVELS=${2:-0,2}
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-ux
G='~/godot/Godot.app/Contents/MacOS/Godot'
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b39-ui ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && $G --headless --path . --import > /tmp/srs_ux_import.log 2>&1; tail -1 /tmp/srs_ux_import.log; sysctl vm.swapusage"
ssh mac "rm -rf /tmp/srs_ux; mkdir -p /tmp/srs_ux/wardrobe /tmp/srs_ux/newgame; cd ~/$DST && SRS_MAX_LOAD=99 tools/mac_isolated_run.sh $G --audio-driver Dummy --path game --rendering-driver metal -s res://../tools/probe_b40_wardrobe.gd -- --render=/tmp/srs_ux/wardrobe > /tmp/srs_ux/wardrobe.log 2>&1; grep -E 'WARDROBE|SCRIPT ERROR' /tmp/srs_ux/wardrobe.log | cut -c1-120 | tail -14"
ssh mac "cd ~/$DST && SRS_MAX_LOAD=99 tools/mac_isolated_run.sh $G --audio-driver Dummy --path game --rendering-driver metal -s res://../tools/probe_b40_wardrobe.gd -- --touch --render=/tmp/srs_ux/wardrobe > /tmp/srs_ux/wardrobe_touch.log 2>&1; grep -E 'WARDROBE DONE|SCRIPT ERROR' /tmp/srs_ux/wardrobe_touch.log | tail -3"
ssh mac "cd ~/$DST && SRS_MAX_LOAD=99 tools/mac_isolated_run.sh $G --audio-driver Dummy --path game --rendering-driver metal -s res://../tools/render_b40_ux.gd -- /tmp/srs_ux/newgame --levels=$LEVELS > /tmp/srs_ux/newgame.log 2>&1; grep -E 'UX_SPAWN|RENDER_B40_UX DONE|SCRIPT ERROR' /tmp/srs_ux/newgame.log | tail -30"
mkdir -p "$OUT"
rsync -a mac:/tmp/srs_ux/ "$OUT/"
