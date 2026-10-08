#!/usr/bin/env bash
# b40 FINALE: sync the tree to the Mac, take the finale-opens-the-festival stills, copy them back.
# Run on the Linux box while holding /tmp/srs-mac.lock:  tools/mac_b40_finale.sh <local_out_dir>
set -euo pipefail
OUT=${1:?local out dir}
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-finale
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b40-events ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --import > /tmp/srs_finale_import.log 2>&1; tail -2 /tmp/srs_finale_import.log; sysctl vm.swapusage"
ssh mac "rm -rf /tmp/srs_finale_out; cd ~/$DST/game && SRS_MAX_LOAD=${SRS_MAX_LOAD:-4} ~/$DST/tools/mac_isolated_run.sh ~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal --resolution 1280x800 -s res://../tools/render_b40_finale.gd -- --out=/tmp/srs_finale_out > /tmp/srs_finale.log 2>&1; grep -E 'B40FS|SCRIPT ERROR|MAC_PROFILE' /tmp/srs_finale.log | head -40; sysctl vm.swapusage"
mkdir -p "$OUT"
rsync -a mac:/tmp/srs_finale_out/ "$OUT/"
