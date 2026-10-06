#!/bin/zsh
# mac_load_loop.zsh TAG [user args...] (on the Mac, from a synced tree at ~/projects/srs-dl; hold /tmp/srs-mac.lock).
# Env: RM=mobile, LIMIT=s (hang timeout), GAME=dir, SEED=1 (seed shader cache), SRS_LOAD_CAP=n (load_gate cap),
# RUNS=n (same user dir: run 2+ is a warm tile cache), MARK=log line that means done, REL=release binary, EXTRA=engine args.
# Boots --bench-shots in an isolated user dir; stops at MARK; on a hang takes `sample` (hang<R>.sample.txt) then kills.
TAG=$1; shift
OUT=~/projects/srs-dl/runs/$TAG; rm -rf $OUT; mkdir -p $OUT
GAME=${GAME:-~/projects/srs-dl/game}
LIMIT=${LIMIT:-120}
cd $GAME
UD="$HOME/Library/Application Support/Godot/app_userdata/Swamp Rabbit Surfers"
if [ -n "$REL" ]; then CMD="\"$REL\" $EXTRA"; else CMD="$HOME/godot/Godot.app/Contents/MacOS/Godot --path ."; fi
cat > $OUT/inner.zsh <<IN
if [ -n "$SEED" ]; then mkdir -p "$UD" && cp -R ~/srs-b32/shader_cache_seed "$UD/shader_cache"; fi
for R in {1..${RUNS:-1}}; do
$CMD --audio-driver Dummy --rendering-driver metal ${RM:+--rendering-method $RM} --resolution 1280x720 -- --bench-shots --quality=High $* > $OUT/godot\$R.log 2>&1 &
GP=\$!
T0=\$(date +%s)
while kill -0 \$GP 2>/dev/null; do
  if grep -q '${MARK:-BENCH load_gate}' $OUT/godot\$R.log && sleep 1; then echo RESULT\$R=loaded; kill \$GP; break; fi
  if (( \$(date +%s) - T0 > $LIMIT )); then echo RESULT\$R=HANG; sample \$GP 5 -file $OUT/hang\$R.sample.txt >/dev/null 2>&1; kill -9 \$GP; break; fi
  sleep 1
done
wait \$GP 2>/dev/null
done
true
IN
SRS_MAX_LOAD=100 SRS_MIN_IDLE=0 ~/projects/srs-dl/tools/mac_isolated_run.sh zsh $OUT/inner.zsh > $OUT/wrap.log 2>&1
for f in $OUT/godot*.log; do echo "$TAG $(basename $f) $(grep -h 'BENCH loaded' $f) $(grep -h 'load_gate' $f | head -1 | cut -c1-140) shots_done=$(grep -c 'BENCH shots done' $f) stalls=$(grep -c 'LOADGATE' $f) errs=$(grep -c 'SCRIPT ERROR' $f)"; done; grep -h RESULT $OUT/wrap.log | tr '\n' ' '; echo
