#!/usr/bin/env bash
# b40 EVENTS: sync the tree to the Mac, take the event + real-Main-St parade stills and timings, copy them back.
# Run on the Linux box while holding /tmp/srs-mac.lock:  tools/mac_b40_events.sh <local_out_dir> [--only=a,b] [--quality=High]
set -euo pipefail
OUT=${1:?local out dir}
shift || true
ARGS="$*"
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-events
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b40-hero ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --import > /tmp/srs_events_import.log 2>&1; tail -2 /tmp/srs_events_import.log; sysctl vm.swapusage"
ssh mac "rm -rf /tmp/srs_events_out; cd ~/$DST/game && SRS_MAX_LOAD=${SRS_MAX_LOAD:-4} ~/$DST/tools/mac_isolated_run.sh ~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal --resolution 1280x800 -s res://../tools/render_b40_events.gd -- --out=/tmp/srs_events_out $ARGS > /tmp/srs_events.log 2>&1; grep -E 'B40EV|SCRIPT ERROR|MAC_PROFILE' /tmp/srs_events.log | head -60; sysctl vm.swapusage"
mkdir -p "$OUT"
rsync -a mac:/tmp/srs_events_out/ "$OUT/"
