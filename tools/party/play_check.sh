#!/bin/bash
# Plays every party game with 2, 8 and 12 guests, without pictures, several at once. About 3 min. Usage: play_check.sh [game ids …] ; GODOT=engine JOBS=9
R=$(cd "$(dirname "$0")/../.." && pwd); export R G=${GODOT:-$R/build/round-2026-12-24/engine/godot}; D=$(mktemp -d); export D; trap 'rm -rf "$D"' EXIT
one() { n=$1-$2; env -u TMUX -u TMUX_PANE XDG_DATA_HOME="$D/$n" timeout 240 "$G" --headless --path "$R/game" -s "$R/tools/party/play_check.gd" -- --game=$1 --guests=$2 --fakepads >"$D/$n.log" 2>&1; rc=$?
  grep -aE "^PLAY|SCRIPT ERROR|^ +at: .*gd:" "$D/$n.log" | cut -c1-300 | head -8; [ $rc = 0 ] && ! grep -aq "SCRIPT ERROR" "$D/$n.log" || { echo "PARTY FAIL $1/$2 exit $rc"; touch "$D/bad"; }; }
export -f one
for g in ${*:-soccer market lily fort dark ducks cup_trail cup_main cup_falls}; do for n in 12 8 2; do echo $g $n; done; done | xargs -P ${JOBS:-9} -L1 bash -c 'one $0 $1'
[ -e "$D/bad" ] && { echo "party games: FAIL"; exit 1; }; echo "party games: PASS"
