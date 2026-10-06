#!/bin/sh
# b36: dry-run a data generator on a scratch copy of its inputs and list what it WOULD change (docs/TESTING.md).
#
#   tools/dry_run_build.sh [--with=REPO/PATH ...] [--keep] tools/<generator>.py [ARGS...]
#
# Copies tools/, data/, game/data/ and the landmark layouts (plus each --with path) into a mktemp dir, runs the
# generator there with SRS_ALLOW_DATA_WRITE=1 (its ROOT is derived from its own path, so it writes into the copy),
# then compares every copied tree with the repo: "would change" / "would add" lines. The repo is never written.
# Exit 0 when the generator ran cleanly (differences are information: shipped data is the reference), 1 when it
# failed. --keep leaves the scratch dir for inspection.
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
EXTRA=""; KEEP=0
while [ $# -gt 0 ]; do
	case "$1" in
		--with=*) EXTRA="$EXTRA ${1#--with=}";;
		--keep) KEEP=1;;
		*) break;;
	esac
	shift
done
[ $# -gt 0 ] || { sed -n '2,11p' "$0"; exit 2; }
GEN=$1; shift
SB=$(mktemp -d "${TMPDIR:-/tmp}/srs-dry-run.XXXXXX")
[ $KEEP = 1 ] || trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/game/assets/v2/landmarks" "$SB/build"
cp -a tools "$SB/tools"
cp -a data "$SB/data"
cp -a game/data "$SB/game/data"
cp -a game/assets/v2/landmarks/*_layout.json "$SB/game/assets/v2/landmarks/" 2>/dev/null
for p in $EXTRA; do mkdir -p "$SB/$(dirname "$p")"; cp -a "$p" "$SB/$p"; done
echo "dry run: $GEN in $SB"
case "$GEN" in
	*.py) set -- python3 "$GEN" "$@";;
	*.sh) set -- sh "$GEN" "$@";;
	*) set -- "$GEN" "$@";;
esac
(cd "$SB" && SRS_ALLOW_DATA_WRITE=1 "$@") > "$SB/dry-run.log" 2>&1
rc=$?
tail -5 "$SB/dry-run.log"
if [ $rc -ne 0 ]; then echo "FAIL: $GEN exit $rc in the scratch copy (nothing in the repo was touched; log $SB/dry-run.log)"; exit 1; fi
n=0
for d in game/data data $EXTRA; do
	[ -d "$SB/$d" ] || { cmp -s "$SB/$d" "$ROOT/$d" || { echo "  would change $d"; n=$((n + 1)); }; continue; }
	for f in $(cd "$SB/$d" && find . -type f | sort); do
		case "$f" in *__pycache__*) continue;; esac
		if [ ! -f "$ROOT/$d/$f" ]; then echo "  would add    $d/${f#./}"; n=$((n + 1))
		elif ! cmp -s "$SB/$d/$f" "$ROOT/$d/$f"; then echo "  would change $d/${f#./}"; n=$((n + 1)); fi
	done
done
echo "dry run: $n file(s) differ from the repo (informational; the repo is unchanged)"
exit 0
