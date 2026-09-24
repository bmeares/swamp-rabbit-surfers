#!/bin/sh
# Runs every headless check in order; stops with non-zero status at the first failure.
# economy/flyball run with --fixed-fps 60: game time (physics clock) runs uncapped, ~100x real time.
# Summary: one "== name: PASS/FAIL" line per check.
cd "$(dirname "$0")/.." || exit 1
run() {
	name=$1; shift
	out=$("$@" 2>&1); rc=$?
	if [ $rc -ne 0 ] || echo "$out" | grep -qE "SCRIPT ERROR|^FAIL"; then
		echo "$out" | tail -20; echo "== $name: FAIL (exit $rc)"; exit 1
	fi
	echo "== $name: PASS"
}
g() { (cd game && timeout 300 godot --headless --path . "$@"); }
run osm python3 tools/osm/osm_to_world.py
run quit g --quit
run presets g -s ../tools/check_presets.gd
run assets tools/check_assets.sh
run world g -s ../tools/check_world.gd
run player g -s ../tools/check_player.gd
run economy g --fixed-fps 60 -s ../tools/check_economy.gd
run flyball g --fixed-fps 60 -s ../tools/check_flyball.gd
run multiplayer tools/check_multiplayer.sh
echo "ALL PASS"
