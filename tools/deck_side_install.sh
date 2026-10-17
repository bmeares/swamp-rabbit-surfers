#!/usr/bin/env bash
# b48 DECKTEST: build a frozen snapshot and install it on the Steam Deck as a SEPARATE test copy, next to (never over)
# the real ABI-3 thin install (~/Games/SwampRabbitSurfers + its updates3/active.json, which this never touches).
#
#   tools/deck_side_install.sh build <ref> [--label b48] [--version 2.99.48] [--no-bake]
#       Clean worktree at <ref> (/mnt/data_pool/srs-scratch/deck-side/wt), ignored assets symlinked from this checkout
#       (as tools/build_release.sh does), application/config/version patched in the WORKTREE only, launch cache rebaked
#       for that version (skip with --no-bake: first load is then a cold world build), full (non-thin) Linux export to
#       /mnt/data_pool/srs-scratch/deck-side/<label>/linux/ plus a VERSION file. Headless boot check at the end.
#   tools/deck_side_install.sh install <release-linux-dir> [--label b48] [--deck deck@192.168.0.77] [--steam-shortcut]
#                                      [--ok-while-running]
#       Copies the export to ~/Games/SRS-<label>-test/ with launch.sh / launch-safe.sh wrappers that set
#       XDG_DATA_HOME=~/srs-<label>-test/xdg and XDG_STATE_HOME=~/srs-<label>-test/state, seeds that user dir from the real
#       one (slots, settings, postcards, caches: plain copies, no hard links, so the test can never write the real files;
#       updates2/updates3/logs are excluded), writes ~/Desktop/SRS-<label>-test.desktop (Desktop Mode, no Steam restart)
#       and ~/srs-<label>-test/add_shortcut.sh (non-Steam shortcut "Swamp Rabbit Surfers (<label> test)"; refuses while
#       Steam runs). --steam-shortcut runs add_shortcut.sh at the end. Refuses while the game runs unless --ok-while-running.
#
# Self-update guard: the updater (game/update/updater.gd) only offers/mounts a pack newer than the bundled version, so the
# test build carries a version far above any published one (default 2.99.48). Online co-op compares version strings
# exactly, so two players need the same test build. The wrappers also clear updates3/active.json in the TEST user dir.
# The shortcut helper is a copy of tools/deck_steam.py whose find() matches the exact name only (the original also matches
# any exe containing "SwampRabbitSurfers", which would rewrite the real shortcut).
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROOT=${SRS_SIDE_ROOT:-/mnt/data_pool/srs-scratch/deck-side}
DECK=deck@192.168.0.77
LABEL=b48
VERSION=2.99.48
BAKE=1
SHORTCUT=0
OK_RUNNING=0
cmd=${1:-}; shift || true
arg=${1:-}; shift || true
while [ $# -gt 0 ]; do
	case $1 in
	--label) LABEL=$2; shift;;
	--version) VERSION=$2; shift;;
	--deck) DECK=$2; shift;;
	--no-bake) BAKE=0;;
	--steam-shortcut) SHORTCUT=1;;
	--ok-while-running) OK_RUNNING=1;;
	*) echo "unknown option $1" >&2; exit 2;;
	esac; shift
done

build() {
	local ref=$1 WT="$ROOT/wt" OUT="$ROOT/$LABEL"
	local sha; sha=$(git -C "$REPO" rev-parse "$ref^{commit}")
	[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must be N.N.N (updater.version_number)"; exit 2; }
	mkdir -p "$ROOT"
	if [ ! -e "$WT/.git" ]; then git -C "$REPO" worktree add --detach "$WT" "$sha"; fi
	git -C "$WT" checkout -q -f --detach "$sha"
	git -C "$WT" clean -fdq -e .godot
	find "$WT/game" -xtype l -delete 2>/dev/null || true
	link() { # same rule as tools/build_release.sh: link ignored files/dirs the worktree lacks
		local rel=$1; [ -e "$REPO/$rel" ] || return 0
		if [ -d "$REPO/$rel" ] && [ ! -L "$WT/$rel" ]; then
			mkdir -p "$WT/$rel"
			for f in "$REPO/$rel"/*; do local b; b=$(basename "$f"); [ -e "$WT/$rel/$b" ] || ln -s "$f" "$WT/$rel/$b"; done
		elif [ ! -e "$WT/$rel" ]; then ln -s "$REPO/$rel" "$WT/$rel"; fi
	}
	for d in $(cd "$REPO" && find game/assets -type d | sort) game/addons/terrain_3d/bin game/data; do link "$d"; done
	ln -sfn "$REPO/data" "$WT/data"
	# warm import cache: copy (read only) the live checkout's .godot once, so the first import is incremental
	[ -d "$WT/game/.godot/imported" ] || { echo "== seeding .godot"; cp -a "$REPO/game/.godot" "$WT/game/"; }
	sed -i "s/^config\/version=\".*\"/config\/version=\"$VERSION\"/" "$WT/game/project.godot"
	grep -q "^config/version=\"$VERSION\"" "$WT/game/project.godot"
	export XDG_DATA_HOME; XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)
	mkdir -p "$XDG_DATA_HOME/godot"; ln -s "$HOME/.local/share/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"
	echo "== import ($(date +%H:%M))"; (cd "$WT/game" && godot --headless --import --path . >"$ROOT/import.log" 2>&1 || true)
	if [ "$BAKE" = 1 ]; then
		echo "== bake launch cache for $VERSION ($(date +%H:%M))"
		local bb; bb=$(mktemp -d /tmp/srs-side-bake.XXXXXX)
		sed -i "s#Path('/tmp/srs-b5-bootstrap')#Path('$bb')#; s#Path(f'/tmp/srs-b5-bootstrap-{quality}.log')#Path(f'$bb-{quality}.log')#" "$WT/tools/bake_launch_cache.py"
		grep -q "$bb" "$WT/tools/bake_launch_cache.py"
		(cd "$WT" && python3 tools/bake_launch_cache.py --write) >"$ROOT/bake.log" 2>&1 || { echo "bake FAILED (see $ROOT/bake.log)"; exit 1; }
		rm -rf "$bb" "$bb"-*.log
	fi
	rm -rf "$OUT"; mkdir -p "$OUT"
	# build_release.sh exits 1 on a linux-only run (its last test is the missing APK), so judge by the export itself
	SRS_BUILD_TREE=1 SRS_BUILD_OUT="$OUT" "$WT/tools/build_release.sh" linux || true
	[ -s "$OUT/linux/swamp_rabbit_surfers.pck" ] && [ -x "$OUT/linux/swamp_rabbit_surfers.x86_64" ] || { echo "export FAILED"; exit 1; }
	rm -rf "$OUT/android" "$OUT/macos"
	python3 - "$OUT/linux/swamp_rabbit_surfers.pck" <<'PY' || { echo "pack is missing the mission music"; exit 1; }
import sys; d=open(sys.argv[1],'rb').read()
for n in [b'assets/v3/audio/missions/gymnopedie.ogg']:
    assert n in d, n
print('pack has gymnopedie.ogg (+ .import remap)')
PY
	echo "$VERSION" > "$OUT/linux/VERSION"; echo "$sha" > "$OUT/linux/COMMIT"
	cp "$WT/tools/steamdeck/launch.sh" "$WT/tools/steamdeck/launch-safe.sh" "$OUT/linux/"
	[ -f "$WT/game/icon.png" ] && cp "$WT/game/icon.png" "$OUT/linux/icon.png" || true
	echo "== boot check (headless, exported binary)"
	local xd; xd=$(mktemp -d /tmp/srs-data.XXXXXX)
	(cd "$OUT/linux" && XDG_DATA_HOME="$xd" timeout 90 ./swamp_rabbit_surfers.x86_64 --headless --quit-after 1500 >"$ROOT/boot.log" 2>&1 || true)
	echo "script errors: $(grep -c 'SCRIPT ERROR' "$ROOT/boot.log" || true)  errors: $(grep -c 'ERROR' "$ROOT/boot.log" || true)  (log $ROOT/boot.log)"
	rm -rf "$xd"
	echo "BUILT $OUT/linux version=$VERSION commit=$sha"; ls -la "$OUT/linux"
}

install() {
	local SRC=$1
	for f in swamp_rabbit_surfers.x86_64 swamp_rabbit_surfers.pck libterrain.linux.release.x86_64.so launch.sh VERSION; do
		[ -f "$SRC/$f" ] || { echo "missing $SRC/$f (run build first)"; exit 2; }
	done
	local ver; ver=$(cat "$SRC/VERSION")
	local G="/home/deck/Games/SRS-$LABEL-test" H="/home/deck/srs-$LABEL-test"
	local NAME="Swamp Rabbit Surfers ($LABEL test)"
	local need; need=$(du -sm "$SRC" | cut -f1)
	ssh "$DECK" bash -s -- "$need" "$OK_RUNNING" <<'EOF'
need=$1; ok=$2
free=$(df -m --output=avail "$HOME" | tail -1)
echo "deck free ${free} MB, need ~$((need * 2)) MB (game + seeded user dir)"
[ "$free" -gt $((need * 3)) ] || { echo "not enough space"; exit 1; }
if pgrep -f swamp_rabbit_surfers.x86_64 >/dev/null; then
	echo "the game is running on the Deck"; [ "$ok" = 1 ] || { echo "refusing (pass --ok-while-running)"; exit 1; }
fi
EOF
	ssh "$DECK" "mkdir -p '$G' '$H/xdg' '$H/state'"
	rsync -a --delete --exclude launch.sh --exclude launch-safe.sh "$SRC/" "$DECK:$G/"
	scp -q "$SRC/launch.sh" "$DECK:$G/launch-real.sh"
	# shortcut helper: exact-name match only, so the real shortcut is never selected
	local tmp; tmp=$(mktemp -d)
	sed "s/if s.get('appname') == name or 'SwampRabbitSurfers' in s.get('exe', ''):/if s.get('appname') == name:/" "$REPO/tools/deck_steam.py" > "$tmp/deck_steam_side.py"
	grep -q "if s.get('appname') == name:$" "$tmp/deck_steam_side.py" || { echo "deck_steam.py find() changed; refusing"; exit 1; }
	scp -q "$tmp/deck_steam_side.py" "$DECK:$H/deck_steam_side.py"; rm -rf "$tmp"
	ssh "$DECK" bash -s -- "$(printf "%q " "$G" "$H" "$NAME" "$ver" "$LABEL")" <<'EOF'
set -euo pipefail
G=$1 H=$2 NAME=$3 VER=$4 LABEL=$5
REAL="$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers"
U="$H/xdg/godot/app_userdata/Swamp Rabbit Surfers"
chmod +x "$G/launch-real.sh" "$G/swamp_rabbit_surfers.x86_64"
cat > "$G/launch.sh" <<SH
#!/usr/bin/env bash
# Side-by-side test copy ($VER). Own user dir: the real install and its saves/updates are never touched.
set -euo pipefail
export XDG_DATA_HOME="$H/xdg" XDG_STATE_HOME="$H/state"
U="\$XDG_DATA_HOME/godot/app_userdata/Swamp Rabbit Surfers"
rm -f "\$U/updates3/active.json" "\$U/updates3/starting"
exec "$G/launch-real.sh" "\$@"
SH
printf '#!/usr/bin/env bash\nexec "%s/launch.sh" --deck-safe "$@"\n' "$G" > "$G/launch-safe.sh"
chmod +x "$G/launch.sh" "$G/launch-safe.sh"
# seed (first install only: a re-install keeps the test saves)
if [ ! -d "$U" ]; then
	mkdir -p "$U"
	if [ -d "$REAL" ]; then
		(cd "$REAL" && for e in * .[!.]*; do
			[ -e "$e" ] || continue
			case "$e" in updates2|updates3|logs|event_override.json) continue;; esac
			cp -a "$e" "$U/"
		done)
	fi
	echo "seeded $U from the real user dir"
else
	echo "kept existing test user dir $U"
fi
rm -rf "$U/updates2" "$U/updates3"
du -sh "$U"; ls "$U"
mkdir -p "$HOME/Desktop"
cat > "$HOME/Desktop/SRS-$LABEL-test.desktop" <<D
[Desktop Entry]
Type=Application
Name=$NAME
Exec="$G/launch.sh"
Path=$G
Icon=$G/icon.png
Terminal=false
D
chmod +x "$HOME/Desktop/SRS-$LABEL-test.desktop"
cat > "$H/add_shortcut.sh" <<S
#!/usr/bin/env bash
# Adds the non-Steam shortcut "$NAME". Steam must be closed (it rewrites shortcuts.vdf on exit); a backup is kept.
set -euo pipefail
python3 -I "$H/deck_steam_side.py" ensure --name "$NAME" --exe "$G/launch.sh" --start-dir "$G/" --icon "$G/icon.png"
python3 -I "$H/deck_steam_side.py" info --name "$NAME"
S
chmod +x "$H/add_shortcut.sh"
echo "INSTALLED $G version=$VER; desktop: ~/Desktop/SRS-$LABEL-test.desktop; shortcut: $H/add_shortcut.sh"
EOF
	if [ "$SHORTCUT" = 1 ]; then ssh "$DECK" "$H/add_shortcut.sh"; fi
}

case $cmd in
build) [ -n "$arg" ] || { echo "usage: $0 build <ref>"; exit 2; }; build "$arg";;
install) [ -n "$arg" ] || { echo "usage: $0 install <release-linux-dir>"; exit 2; }; install "$(cd "$arg" && pwd)";;
*) sed -n '2,25p' "$0"; exit 2;;
esac
