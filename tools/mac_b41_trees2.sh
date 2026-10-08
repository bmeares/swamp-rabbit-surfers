#!/usr/bin/env bash
# b41 TREES2 (copy of mac_b40_polish2.sh): sync the tree to the Mac and run one render job there behind a remote time guard.
# Run on the Linux box while holding /tmp/srs-mac.lock:
#   tools/mac_b41_trees2.sh sync
#   tools/mac_b41_trees2.sh hair <local_out>                       (tools/render_b40_hair.gd)
#   tools/mac_b41_trees2.sh char <local_out>                       (tools/render_b40_char.gd, the kit stills)
#   tools/mac_b41_trees2.sh shots <local_out> <godot user args...> (tools/render_b41_trees2.gd, world stills)
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
DST=projects/srs-b41-trees2
GODOT='~/godot/Godot.app/Contents/MacOS/Godot'
GUARD=${GUARD:-600}
mode=${1:?mode}
shift
if [ "$mode" = sync ]; then
  ssh mac "test -d ~/$DST || cp -cR ~/projects/srs-b40-polish2 ~/$DST"
  rsync -a --delete --exclude .godot --exclude '*.pck' "$REPO/game" "$REPO/tools" mac:$DST/
  ssh mac "cd ~/$DST/game && perl -e 'alarm shift; exec @ARGV' 600 $GODOT --headless --path . --import > /tmp/srs_t2_import.log 2>&1; tail -1 /tmp/srs_t2_import.log; sysctl vm.swapusage; uptime"
  exit 0
fi
OUT=${1:?local out}
shift
R=/tmp/srs_t2_$mode
case $mode in
  hair) cmd="$GODOT --audio-driver Dummy --path . --rendering-driver metal -s res://../tools/render_b40_hair.gd -- $R" ;;
  char) cmd="$GODOT --audio-driver Dummy --path . --rendering-driver metal -s res://../tools/render_b40_char.gd -- $R" ;;
  shots) cmd="SRS_LIMBED=${SRS_LIMBED:-1} SRS_MAX_LOAD=100 ~/$DST/tools/mac_isolated_run.sh $GODOT --audio-driver Dummy --path . --rendering-driver metal -s res://../tools/render_b41_trees2.gd -- --out=$R $*" ;;
  *) echo "unknown mode $mode" >&2; exit 2 ;;
esac
ssh mac "rm -rf $R; mkdir -p $R; cd ~/$DST/game && perl -e 'alarm shift; exec @ARGV' $GUARD /bin/zsh -c \"$cmd\" > $R.log 2>&1; grep -E 'T2S |HAIR_|RENDER_B40|SCRIPT ERROR|MAC_PROFILE' $R.log | head -60; sysctl vm.swapusage"
mkdir -p "$OUT"
rsync -a mac:$R/ "$OUT/"
