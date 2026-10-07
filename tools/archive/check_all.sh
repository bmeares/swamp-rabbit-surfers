#!/bin/sh
# Runs every headless check in order. Summary: one "== name: PASS/FAIL/KNOWN" line per check.
# economy/flyball run with --fixed-fps 60: game time (physics clock) runs uncapped, ~100x real time.
#
# b36 safety (the b35 run clobbered shipped data; b36's check_focus.py rewrote focus.json): docs/TESTING.md.
#  - Every step runs under tools/with_data_guard.sh: bwrap mounts game/ (all but game/.godot), data/ and the real
#    user dir READ-ONLY, so a check that tries to write shipped data fails with "Read-only file system". The assets
#    step (godot --import) gets the looser "import" policy: game/data, data/, project.godot, export_presets.cfg and the
#    user dir stay read-only, .import files are hashed.
#  - tools/data_guard.py snapshots (hash + reflink copy) game/data, data, every .import, project.godot,
#    export_presets.cfg and the user-dir saves before the first step, and compares after the last (and on any early
#    exit): a change the suite made fails it ("== data_guard: FAIL") and names the files with the restore command
#    (SRS_CHECK_RESTORE=1 restores them; never another agent's live edits in the read-only areas). A reset import
#    cache (game/.godot/imported rewritten for unchanged sources) fails too.
#  - The osm step is opt-in (SRS_CHECK_OSM=1) and runs on a scratch copy (tools/check_osm_sandbox.sh).
#  - check_assets runs dedupe_textures.py / texture_imports.py in --check mode only.
#  - SRS_ALLOW_DATA_WRITE is unset here: gated generators refuse to write even if a caller exported it.
#  - One suite at a time: the script takes /tmp/srs-checkall.lock itself (SRS_CHECKALL_LOCKED=1 if you already hold it).
# Options (environment):
#   SRS_CHECK_CONTINUE=1   keep going past failures (exit 1 at the end if any step failed)
#   SRS_CHECK_ONLY="a b"   run only these step names
#   SRS_KNOWN_FAIL="jank"  steps whose failure is reported as KNOWN and does not fail the suite (default: jank;
#                          docs/HANDOFF.md keeps the jank sweep failing on purpose)
#   SRS_CHECK_RESTORE=1    restore the files the suite changed (from the pre-run snapshot) when the guard fails
cd "$(dirname "$0")/.." || exit 1
LOCK=/tmp/srs-checkall.lock
if [ "${SRS_CHECKALL_LOCKED:-0}" != 1 ]; then
	mkdir "$LOCK" 2>/dev/null || { echo "check_all: $LOCK is held by another run (set SRS_CHECKALL_LOCKED=1 if it is yours)"; exit 2; }
	echo "pid $$ $(date -u +%FT%TZ)" > "$LOCK/owner"
	OWN_LOCK=1
fi
# One user data dir per suite run (saves, co-op files): concurrent runs must not share user://. Every godot process
# the checks spawn (check_net's server / clients, first_five's co-op friend) inherits it.
export XDG_DATA_HOME="${SRS_DATA_HOME:-$(mktemp -d /tmp/srs-data.XXXXXX)}"
KNOWN=" ${SRS_KNOWN_FAIL-jank} "
unset SRS_ALLOW_DATA_WRITE
GUARD_DIR="$(pwd)/build/.data-guard/checkall-$(date +%Y%m%d-%H%M%S)-$$"
python3 tools/data_guard.py snapshot "$GUARD_DIR" || { echo "check_all: data guard snapshot failed"; [ -n "$OWN_LOCK" ] && rm -rf "$LOCK"; exit 2; }
POL=strict
FAILED=""
finish() {
	trap - INT TERM
	echo "== data_guard:"
	if python3 tools/data_guard.py compare "$GUARD_DIR" --ro=import; then
		echo "== data_guard: PASS"
		rm -rf "$GUARD_DIR"
	else
		echo "== data_guard: FAIL (snapshot kept in $GUARD_DIR)"
		FAILED="$FAILED data_guard"
		[ "${SRS_CHECK_RESTORE:-0}" = 1 ] && python3 tools/data_guard.py restore "$GUARD_DIR" --flagged
	fi
	[ -n "$OWN_LOCK" ] && rm -rf "$LOCK"
	if [ -n "$FAILED" ]; then echo "FAILED:$FAILED"; exit 1; fi
	echo "ALL PASS"; exit 0
}
trap 'FAILED="$FAILED interrupted"; finish' INT TERM
run() {
	name=$1; shift
	if [ -n "$SRS_CHECK_ONLY" ] && ! echo " $SRS_CHECK_ONLY " | grep -q " $name "; then return; fi
	case "$1" in
		g) shift; set -- sh -c 'cd game && exec timeout 300 godot --headless --path . "$@"' g "$@";;
		g6) shift; set -- sh -c 'cd game && exec timeout 3600 godot --headless --path . "$@"' g6 "$@";;
	esac
	out=$(tools/with_data_guard.sh --no-snapshot --policy=$POL -- "$@" 2>&1); rc=$?
	if [ $rc -ne 0 ] || echo "$out" | grep -qE "SCRIPT ERROR|^FAIL"; then
		echo "$out" | tail -20
		case "$KNOWN" in *" $name "*) echo "== $name: KNOWN FAIL (exit $rc)"; return;; esac
		echo "== $name: FAIL (exit $rc)"; FAILED="$FAILED $name"
		[ "${SRS_CHECK_CONTINUE:-0}" = 1 ] || finish
		return
	fi
	echo "== $name: PASS"
}
# "g" / "g6" in a step: headless godot in game/ with a 300 / 3600 s timeout (run() turns them into a command, since
# with_data_guard.sh execs the step inside bwrap and cannot call shell functions)
[ "${SRS_CHECK_OSM:-0}" = 1 ] && run osm sh tools/check_osm_sandbox.sh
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
POL=import; run assets tools/check_assets.sh; POL=strict  # godot --import may rewrite .import / .godot (hashed, not read-only)
run world g6 -s ../tools/check_world.gd  # b36: over 300 s on a busy box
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
run falls_benches g --fixed-fps 60 -s ../tools/check_falls_benches.gd
run jank g6 -s ../tools/check_jank.gd
finish
