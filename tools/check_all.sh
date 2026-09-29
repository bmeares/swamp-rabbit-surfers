#!/bin/sh
# Runs every headless check in order; stops with non-zero status at the first failure.
# economy/flyball run with --fixed-fps 60: game time (physics clock) runs uncapped, ~100x real time.
# Summary: one "== name: PASS/FAIL" line per check.
cd "$(dirname "$0")/.." || exit 1
# One user data dir per suite run (saves, co-op files): concurrent runs must not share user://. Every godot process
# the checks spawn (check_net's server / clients, first_five's co-op friend) inherits it.
export XDG_DATA_HOME="${SRS_DATA_HOME:-$(mktemp -d /tmp/srs-data.XXXXXX)}"
run() {
	name=$1; shift
	out=$("$@" 2>&1); rc=$?
	if [ $rc -ne 0 ] || echo "$out" | grep -qE "SCRIPT ERROR|^FAIL"; then
		echo "$out" | tail -20; echo "== $name: FAIL (exit $rc)"; exit 1
	fi
	echo "== $name: PASS"
}
g() { (cd game && timeout 300 godot --headless --path . "$@"); }
g6() { (cd game && timeout 3600 godot --headless --path . "$@"); }
run osm python3 tools/osm/osm_to_world.py
run focus python3 tools/check_focus.py
run focus_fixture python3 tools/build_focus_parity_fixture.py --out="$XDG_DATA_HOME/focus-parity.json"
run focus_cache g -s ../tools/check_focus_cache.gd -- --fixture="$XDG_DATA_HOME/focus-parity.json"
run content python3 tools/check_content.py
run quit g --quit
run presets g -s ../tools/check_presets.gd
run env g -s ../tools/check_env.gd
run terrain g -s ../tools/check_terrain.gd
run terrain_extent g -s ../tools/check_focus_terrain_extent.gd
run terrain_triangle g -s ../tools/check_focus_terrain_triangle.gd
run park42_ridge g -s ../tools/check_focus_park42_ridge.gd
run foundations g -s ../tools/check_foundations.gd
run foundation_patch g -s ../tools/check_foundation_patch.gd
run assets tools/check_assets.sh
run world g -s ../tools/check_world.gd
run world_mobile g -s ../tools/check_world.gd -- --mobile  # the mobile tier's memory budget (docs/CHECKPOINT-memory.md)
run player g -s ../tools/check_player.gd
run camera g --fixed-fps 60 -s ../tools/check_camera.gd -- --cam  # third-person rig + touch joystick (docs/CHECKPOINT-mobile.md)
run movement g --fixed-fps 60 -s ../tools/check_movement.gd
run rider g -s ../tools/check_rider.gd
run economy g --fixed-fps 60 -s ../tools/check_economy.gd
run flyball g --fixed-fps 60 -s ../tools/check_flyball.gd
run map g --fixed-fps 60 -s ../tools/check_map.gd
run activities g --fixed-fps 60 -s ../tools/check_activities.gd
run ui g --fixed-fps 60 -s ../tools/check_ui.gd
run wildlife g --fixed-fps 60 -s ../tools/check_wildlife.gd
run first_five g6 --fixed-fps 60 -s ../tools/check_first_five.gd  # + a co-op friend process (its own world build)
run audio g -s ../tools/check_audio.gd
run interact g -s ../tools/check_interact.gd
run events g -s ../tools/check_events.gd
run net tools/check_net.sh
run weather g -s ../tools/check_weather.gd
run crowd g --fixed-fps 60 -s ../tools/check_crowd.gd
run jank g6 -s ../tools/check_jank.gd
echo "ALL PASS"
