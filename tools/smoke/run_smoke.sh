#!/bin/bash
# The release gate (docs/TEST-SUITE.md, docs/TESTING.md): one headless boot of main.tscn running the smoke modules in
# tools/smoke/, plus ONE fresh process that reloads the saves the first one wrote. Target <= 5 min, hard cap 6 min.
#   tools/smoke/run_smoke.sh                 the gate
#   tools/smoke/run_smoke.sh --only=story,rhythm   a subset (boot is added when a module needs the world)
#   tools/smoke/run_smoke.sh --no-reload     skip the second process
#   SMOKE_BREAK=<what> tools/smoke/run_smoke.sh    fault injection for proving the gate fails (never edits files):
#       json (a truncated quests.json read), cast (a quest giver outside the eight), chart (a 4-note song),
#       dry (a tiered story place off the map), overlap (two HUD panels on one rect), script (a missing script),
#       geometry (an OSM box inside a City building on S Main)
#   SMOKE_GAME_DIR=/path/to/copy/game   run against a scratch copy of game/ (with tools/smoke/ beside it at ../tools/smoke)
# Exit 0 = every module PASS. Logs: build/smoke/<stamp>/{main,reload}.log, summary.txt.
# Read-only (docs/TESTING.md): godot writes only the temp XDG_DATA_HOME dirs; logs go to build/smoke/.
set -u
cd "$(dirname "$0")/../.." || exit 2
ROOT=$(pwd)
GODOT=${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}
CAP=${SMOKE_CAP_S:-360}          # whole-suite wall clock cap (seconds)
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/build/smoke/$STAMP"
mkdir -p "$OUT"
ARGS=()
RELOAD=1
for a in "$@"; do
	case "$a" in
		--no-reload) RELOAD=0 ;;
		--only=*) ARGS+=("$a"); case "$a" in *save_reload*|*save_write*) ;; *) RELOAD=0 ;; esac ;;
		*) ARGS+=("$a") ;;
	esac
done
[ -n "${SMOKE_BREAK:-}" ] && ARGS+=("--break=$SMOKE_BREAK")
unset SRS_ALLOW_DATA_WRITE
D1=$(mktemp -d /tmp/srs-data.XXXXXX) || exit 2
D2=$(mktemp -d /tmp/srs-data.XXXXXX) || { rmdir "$D1"; exit 2; }
U1="$D1/godot/app_userdata/Swamp Rabbit Surfers"
U2="$D2/godot/app_userdata/Swamp Rabbit Surfers"
P1=""; P2=""
cleanup() {
	[ -n "$P1" ] && kill "$P1" 2>/dev/null
	[ -n "$P2" ] && kill "$P2" 2>/dev/null
	wait 2>/dev/null
	rm -rf "$D1" "$D2"
}
trap 'cleanup; exit 130' INT TERM
T0=$(date +%s)
left() { echo $(( CAP - ($(date +%s) - T0) )); }
# US-English guard for player text: British spellings / metric display units (tools/check_us_locale.py, ~1 s).
LOCALE_OK=1
python3 tools/check_us_locale.py > "$OUT/us_locale.log" 2>&1 || LOCALE_OK=0

echo "smoke: main phase (log $OUT/main.log)"
GAME_DIR=${SMOKE_GAME_DIR:-$ROOT/game}
( cd "$GAME_DIR" && XDG_DATA_HOME="$D1" exec timeout -k 10 "$CAP" "$GODOT" --headless --path . -s res://../tools/smoke/smoke.gd -- --phase=main "${ARGS[@]}" ) > "$OUT/main.log" 2>&1 &
P1=$!
# The reload process starts as soon as the main phase has written the slot files (it builds its own world in parallel).
if [ $RELOAD = 1 ]; then
	while kill -0 "$P1" 2>/dev/null && [ ! -f "$U1/smoke_save_ready" ] && [ "$(left)" -gt 0 ]; do sleep 0.5; done
	if [ -f "$U1/smoke_save_ready" ]; then
		mkdir -p "$U2"
		cp "$U1"/slot_1.json "$U1"/slot_2.json "$U1"/smoke_save_expected.json "$U2"/ 2>/dev/null
		[ -f "$U1/settings.json" ] && cp "$U1/settings.json" "$U2/"
		echo "smoke: reload phase (log $OUT/reload.log)"
		( cd "$GAME_DIR" && XDG_DATA_HOME="$D2" exec timeout -k 10 "$(left)" "$GODOT" --headless --path . -s res://../tools/smoke/smoke.gd -- --phase=reload --no-opening "${ARGS[@]}" ) > "$OUT/reload.log" 2>&1 &
		P2=$!
	else
		echo "SMOKE FAIL save_reload      0.0 s  the main phase never wrote the save fixtures" > "$OUT/reload.log"
	fi
fi
wait "$P1"; RC1=$?; P1=""
RC2=0
if [ -n "$P2" ]; then wait "$P2"; RC2=$?; P2=""; fi
DT=$(( $(date +%s) - T0 ))

# One PASS / FAIL line per module, the failing checks, and a summary.
{
	grep -h -E "^SMOKE (PASS|FAIL) " "$OUT/main.log" "$OUT/reload.log" 2>/dev/null
	if [ $LOCALE_OK = 1 ]; then echo "SMOKE PASS us_locale"; else echo "SMOKE FAIL us_locale       tools/check_us_locale.py"; head -20 "$OUT/us_locale.log" | sed 's/^/    /' | cut -c1-300; fi
	grep -h -E "^SMOKE\.check FAIL" "$OUT/main.log" "$OUT/reload.log" 2>/dev/null | sed 's/^/    /' | cut -c1-400
	ERRS=$(cat "$OUT/main.log" "$OUT/reload.log" 2>/dev/null | grep -c "SCRIPT ERROR")
	[ "${ERRS:-0}" -gt 0 ] && { echo "    SCRIPT ERRORs in the logs: $ERRS (first:)"; grep -h -m3 "SCRIPT ERROR" "$OUT/main.log" "$OUT/reload.log" | sed 's/^/      /'; }
} > "$OUT/summary.txt"
cat "$OUT/summary.txt"
NFAIL=$(grep -c "^SMOKE FAIL" "$OUT/summary.txt")
NPASS=$(grep -c "^SMOKE PASS" "$OUT/summary.txt")
FAILED=0
[ "$NFAIL" -gt 0 ] && FAILED=1
grep -q "^SMOKE RESULT PASS" "$OUT/main.log" || FAILED=1
if [ $RELOAD = 1 ]; then grep -q "^SMOKE RESULT PASS" "$OUT/reload.log" 2>/dev/null || FAILED=1; fi
[ $RC1 -eq 124 ] || [ $RC2 -eq 124 ] && { echo "smoke: TIMEOUT (cap ${CAP} s)"; FAILED=1; }
[ "${ERRS:-0}" -gt 0 ] && FAILED=1
cleanup
if [ $FAILED = 0 ]; then
	echo "SMOKE SUITE PASS: $NPASS modules in ${DT} s (logs $OUT)" | tee -a "$OUT/summary.txt"
	exit 0
fi
echo "SMOKE SUITE FAIL: $NFAIL failed, $NPASS passed, ${DT} s, exit codes main=$RC1 reload=$RC2 (logs $OUT)" | tee -a "$OUT/summary.txt"
exit 1
