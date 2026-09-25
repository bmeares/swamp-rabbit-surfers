# MODE=forward_plus|mobile  LIMIT_MB (kill above; keeps the 8 GB Mac alive)  ONLY=--only=a,b
cd ~/projects/swamp-rabbit-surfers/game
MODE=${MODE:-forward_plus}
LIMIT_MB=${LIMIT_MB:-4500}
OUT=~/projects/swamp-rabbit-surfers/build/renders_$MODE
mkdir -p $OUT
EXTRA=()
[ "$MODE" = mobile ] && EXTRA=(--rendering-method mobile)
LOG=/tmp/srs_$MODE.log
MEM=/tmp/srs_${MODE}_mem.log
: > $MEM
START=$(date +%s)
/usr/bin/time -l ~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal $EXTRA --fullscreen -s ../tools/render_stills.gd -- --out=$OUT $ONLY > $LOG 2>&1 &
TPID=$!
sleep 2
GPID=$(pgrep -P $TPID | head -1)
PEAK=0
while kill -0 $TPID 2>/dev/null; do
  R=$(ps -o rss= -p $GPID 2>/dev/null | tr -d ' ')
  if [ -n "$R" ]; then
    MB=$((R / 1024)); [ $MB -gt $PEAK ] && PEAK=$MB
    FREE=$(memory_pressure -Q 2>/dev/null | awk -F': ' '/free percentage/{print $2+0}')
    echo "$(( $(date +%s) - START )) rss=$MB free%=$FREE" >> $MEM
    if [ -n "$FREE" ] && [ $FREE -lt ${MIN_FREE:-12} ]; then echo "WATCHDOG kill: system free ${FREE}% (rss ${MB} MB) after $(( $(date +%s) - START )) s" | tee -a $LOG; kill -9 $GPID; fi
    if [ $MB -gt $LIMIT_MB ]; then echo "WATCHDOG kill at ${MB} MB after $(( $(date +%s) - START )) s" | tee -a $LOG; kill -9 $GPID; fi
  fi
  sleep 1
done
wait $TPID
echo "exit $? peak_sampled_MB=$PEAK wall_s=$(( $(date +%s) - START ))"
grep -E "RENDER|WATCHDOG|maximum resident|peak memory" $LOG
