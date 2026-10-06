#!/usr/bin/env bash
# b36: run a check (or any command) so it CANNOT change shipped data, and prove it did not (docs/TESTING.md).
#
#   tools/with_data_guard.sh [--policy=strict|import] [--write] [--restore] [--no-snapshot] [--] CMD [ARGS...]
#
# 1. Snapshot (tools/data_guard.py): hashes + reflink copies of game/data, data, every .import, project.godot,
#    export_presets.cfg and the real user-dir saves; a stat list of game/.godot/imported.
# 2. Runs CMD inside bwrap with read-only mounts (Linux; skipped with a warning where bwrap is missing, e.g. the Mac):
#      strict (default): all of game/ (game/.godot stays writable), data/, and ~/.local/share/.../Swamp Rabbit Surfers
#      import:           game/data, data/, game/project.godot, game/export_presets.cfg and the user dir; the rest of
#                        game/ stays writable so `godot --import` can (re)import edited sources (check_assets)
#    A check that tries to write there fails with "Read-only file system" instead of clobbering anything.
#    XDG_DATA_HOME is set to a fresh /tmp/srs-data.* dir when unset (user:// never reaches the player's saves).
# 3. Compares: lists every guarded file that changed. Without --write any change the run made fails (exit 1) and
#    prints the restore command; --restore runs it (only files the run could have written, never another agent's
#    live edit in a read-only area). A reset import cache (game/.godot/imported rewritten for unchanged sources)
#    fails too.
# --write (or SRS_ALLOW_DATA_WRITE=1): a REAL data build. No read-only mounts, SRS_ALLOW_DATA_WRITE=1 is exported
#    (the gated generators in tools/ refuse to write without it), and the files it changed are listed.
# --no-snapshot: mounts only (check_all.sh snapshots once for the whole suite).
# Exit: CMD's exit status, or 1 when the guard fails while CMD passed.
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
POLICY=strict; WRITE=0; RESTORE=0; SNAP=1
[ "${SRS_ALLOW_DATA_WRITE:-0}" = 1 ] && WRITE=1
while [ $# -gt 0 ]; do
	case "$1" in
		--policy=*) POLICY=${1#--policy=};;
		--write) WRITE=1;;
		--restore) RESTORE=1;;
		--no-snapshot) SNAP=0;;
		--) shift; break;;
		*) break;;
	esac
	shift
done
[ $# -gt 0 ] || { sed -n '2,24p' "$0"; exit 2; }
case "$POLICY" in strict|import) ;; *) echo "with_data_guard: unknown --policy=$POLICY"; exit 2;; esac
export XDG_DATA_HOME="${XDG_DATA_HOME:-$(mktemp -d /tmp/srs-data.XXXXXX)}"
USERDIR="$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers"

if [ $SNAP = 1 ]; then
	D="$ROOT/build/.data-guard/$(date +%Y%m%d-%H%M%S)-$$"
	python3 tools/data_guard.py snapshot "$D" || { echo "with_data_guard: snapshot failed"; exit 2; }
fi

RO=none
if [ $WRITE = 1 ]; then
	export SRS_ALLOW_DATA_WRITE=1
	echo "with_data_guard: --write: a real data build (no read-only mounts); changes are listed afterwards"
	"$@"; rc=$?
elif [ -n "$SRS_DATA_GUARD_INNER" ]; then
	"$@"; rc=$?  # already inside a guard's mounts (nesting bwrap is not needed)
elif [ "${SRS_GUARD_NO_BWRAP:-0}" != 1 ] && command -v bwrap >/dev/null 2>&1 && bwrap --dev-bind / / true 2>/dev/null; then
	B=(--dev-bind / /)  # bwrap applies mounts in order: the whole fs, then read-only views on top
	if [ "$POLICY" = strict ]; then
		B+=(--ro-bind "$ROOT/game" "$ROOT/game" --bind "$ROOT/game/.godot" "$ROOT/game/.godot")
	else
		for p in game/data game/project.godot game/export_presets.cfg; do B+=(--ro-bind "$ROOT/$p" "$ROOT/$p"); done
	fi
	B+=(--ro-bind "$ROOT/data" "$ROOT/data")
	[ -d "$USERDIR" ] && B+=(--ro-bind "$USERDIR" "$USERDIR")
	RO=$POLICY
	SRS_DATA_GUARD_INNER=1 bwrap "${B[@]}" -- "$@"; rc=$?
else
	echo "with_data_guard: WARNING: bwrap unavailable: no read-only mounts, the compare below is the only guard"
	"$@"; rc=$?
fi

g=0
if [ $SNAP = 1 ]; then
	if [ $WRITE = 1 ]; then python3 tools/data_guard.py compare "$D" --write --ro=none; g=$?
	else python3 tools/data_guard.py compare "$D" --ro=$RO; g=$?; fi
	if [ $g -ne 0 ] && [ $RESTORE = 1 ]; then
		if [ $RO = none ]; then
			echo "with_data_guard: --restore refused: without read-only mounts another agent's live edits look the same;"
			echo "  pick the files from the list above: python3 tools/data_guard.py restore $D PATH..."
		else
			python3 tools/data_guard.py restore "$D" --flagged
		fi
	fi
	[ $g -eq 0 ] && rm -rf "$D"
fi
[ $rc -ne 0 ] && exit $rc
exit $g
