# Muted lineup renders on the Mac Mini (take /tmp/srs-mac.lock first). MODE=forward_plus|mobile
cd ~/projects/swamp-rabbit-surfers/game
MODE=${MODE:-forward_plus}
OUT=~/projects/swamp-rabbit-surfers/build/renders_lineups_$MODE
mkdir -p $OUT
EXTRA=()
[ "$MODE" = mobile ] && EXTRA=(--rendering-method mobile)
export XDG_DATA_HOME=$(mktemp -d /tmp/srs-lineup-data.XXXXXX)
~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --import > /tmp/srs_lineup_import.log 2>&1
~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . --rendering-driver metal $EXTRA --fullscreen -s ../tools/render_lineups.gd -- --out=$OUT $ONLY > /tmp/srs_lineup_$MODE.log 2>&1
echo "exit $?"
grep -E "RENDER|LINEUP|ERROR" /tmp/srs_lineup_$MODE.log | head -40
