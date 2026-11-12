#!/bin/bash
# Run ONE optional deep check (docs/TEST-SUITE.md) the safe way: its own temp XDG_DATA_HOME, a hard timeout
# (default 180 s), a log under build/checks/. None of these is part of the release gate (tools/smoke/run_smoke.sh is).
#   tools/run_check.sh check_b39_cast                     tools/check_b39_cast.gd, headless Godot in game/
#   tools/run_check.sh --timeout=300 check_b35_story
#   tools/run_check.sh --fps check_b36_district_api       adds --fixed-fps 60 (economy, flyball, camera, map, district_api ...)
#   tools/run_check.sh --guard check_focus.py             runs under tools/with_data_guard.sh (bwrap read-only mounts)
#   tools/run_check.sh game/district/tests/check_b36_district.gd -- --until=clear   a path works too; args after --
#   SRS_DATA_HOME=$(mktemp -d) tools/run_check.sh check_b39_save -- --phase=write ...   multi-process checks share a dir
# .gd -> godot --headless --path game -s <script>; .py -> python3; .sh -> sh. Exit: the check's exit code, 124 = timeout;
# a 0 exit with "SCRIPT ERROR" in the log is reported as exit 3.
set -u
cd "$(dirname "$0")/.." || exit 2
ROOT=$(pwd)
GODOT=${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}
TO=180
FPS=()
GUARD=0
while [ $# -gt 0 ]; do
	case "$1" in
		--timeout=*) TO=${1#--timeout=} ;;
		--fps) FPS=(--fixed-fps 60) ;;
		--guard) GUARD=1 ;;
		-h|--help) sed -n '2,12p' "$0"; exit 0 ;;
		*) break ;;
	esac
	shift
done
[ $# -ge 1 ] || { sed -n '2,12p' "$0"; exit 2; }
NAME=$1; shift
# Checks that build the whole city headlessly need more than the default when the machine is busy (b93: 150 s idle, timed out under load).
case "$(basename "$NAME" .gd)" in
	check_downtown_geometry) [ "$TO" = 180 ] && TO=900 ;;
esac
[ "${1:-}" = "--" ] && shift
F=""
for c in "$NAME" "tools/$NAME" "tools/$NAME.gd" "tools/$NAME.py" "tools/$NAME.sh"; do
	[ -f "$c" ] && { F=$c; break; }
done
if [ -z "$F" ]; then
	[ -e "tools/archive/$NAME" ] || [ -e "tools/archive/$NAME.gd" ] || [ -e "tools/archive/$NAME.py" ] && { echo "run_check: $NAME is archived (tools/archive/, reason in docs/TEST-SUITE.md)"; exit 2; }
	echo "run_check: no check named $NAME"; exit 2
fi
mkdir -p build/checks
BASE=$(basename "$F"); BASE=${BASE%.*}
LOG="$ROOT/build/checks/$BASE-$(date +%Y%m%d-%H%M%S).log"
if [ -n "${SRS_DATA_HOME:-}" ]; then
	export XDG_DATA_HOME="$SRS_DATA_HOME"
else
	XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) || exit 2
	export XDG_DATA_HOME
fi  # Never fall back to real player data when temporary storage is exhausted.
unset SRS_ALLOW_DATA_WRITE
ABS=$(realpath "$F")
RES="res://$(realpath --relative-to="$ROOT/game" "$ABS")"  # tools/x.gd -> res://../tools/x.gd (as the checks' own headers)
case "$F" in
	*.gd) CMD=(sh -c 'cd "$1" && shift && exec "$@"' rc "$ROOT/game" timeout -k 10 "$TO" "$GODOT" --headless --path . "${FPS[@]}" -s "$RES" -- "$@") ;;
	*.py) CMD=(timeout -k 10 "$TO" python3 "$ABS" "$@") ;;
	*.sh) CMD=(timeout -k 10 "$TO" sh "$ABS" "$@") ;;
	*) echo "run_check: unknown kind $F"; exit 2 ;;
esac
[ $GUARD = 1 ] && CMD=(tools/with_data_guard.sh -- "${CMD[@]}")
echo "run_check: $F (timeout ${TO} s, XDG_DATA_HOME=$XDG_DATA_HOME, log $LOG)"
T0=$(date +%s)
"${CMD[@]}" > "$LOG" 2>&1
RC=$?
DT=$(( $(date +%s) - T0 ))
[ -z "${SRS_DATA_HOME:-}" ] && rm -rf "$XDG_DATA_HOME"
if [ $RC -eq 0 ] && grep -q "SCRIPT ERROR" "$LOG"; then RC=3; fi
grep -E "(^| )FAIL" "$LOG" | grep -v "^SMOKE.check PASS" | head -15
case $RC in
	0) echo "== $BASE: PASS (${DT} s)" ;;
	124) echo "== $BASE: TIMEOUT after ${TO} s (raise with --timeout=S only if the check is known to be slow)" ;;
	3) echo "== $BASE: FAIL (exit 0 but SCRIPT ERROR in the log; ${DT} s)" ;;
	*) echo "== $BASE: FAIL (exit $RC, ${DT} s)" ;;
esac
exit $RC
