#!/usr/bin/env bash
# b40 CHAR: sync the tree to the Mac and take the character stills (new kit + the b39 bodies for before/after).
# Run on the Linux box while holding /tmp/srs-mac.lock:  tools/mac_b40_char.sh <local_out_dir>
set -euo pipefail
OUT=${1:?local out dir}
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b40-char
ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b39-cast ~/$DST"
rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
ssh mac "cd ~/$DST/game && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --import > /tmp/srs_char_import.log 2>&1; tail -2 /tmp/srs_char_import.log; sysctl vm.swapusage"
for mode in ${MODES:-kit old}; do
  flag=""; [ $mode = old ] && flag="--old"
  ssh mac "rm -rf /tmp/srs_char_$mode; cd ~/$DST/game && ~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal -s res://../tools/render_b40_char.gd -- /tmp/srs_char_$mode $flag > /tmp/srs_char_$mode.log 2>&1; grep -E 'RENDER_B40|CROWD_PERF|SCRIPT ERROR' /tmp/srs_char_$mode.log | head -5"
  mkdir -p "$OUT/$mode"
  rsync -a mac:/tmp/srs_char_$mode/ "$OUT/$mode/"
done
