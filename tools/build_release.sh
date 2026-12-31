#!/usr/bin/env bash
# Build Linux x86_64 and a signed Android APK from a clean checkout, so agents editing the
# working tree cannot leak half-done files into a build. Ignored binaries (assets, addon bins,
# generated data) are symlinked from the live checkout. Usage: tools/build_release.sh [linux|android|all]
# SRS_BUILD_TREE=1: export the live working tree instead (uncommitted edits included) into ./build/, for measuring.
# SRS_BUILD_REF selects a frozen commit (default HEAD); SRS_BUILD_OUT selects the artifact directory.
# After an export it prints the pack by category (tools/pack_report.py).
set -euo pipefail
what="${1:-all}"
SRC="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$SRC/tools/check_engine.py"
WT="${SRS_BUILD_DIR:-$SRC/../srs-build}"
BUILD_REF="${SRS_BUILD_REF:-HEAD}"
KS="${SRS_KEYSTORE_PROPS:-$HOME/projects/trail-counter/app-native/keystore.properties}"
export XDG_DATA_HOME="$(mktemp -d /tmp/srs-data.XXXXXX)"
mkdir -p "$XDG_DATA_HOME/godot" && ln -s "$HOME/.local/share/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"  # templates live in the real data home

if [ -n "${SRS_BUILD_TREE:-}" ]; then WT="$SRC"; else
if [ ! -d "$WT/.git" ] && [ ! -f "$WT/.git" ]; then git -C "$SRC" worktree add --detach "$WT" HEAD; fi
git -C "$WT" clean -fdq -e .godot -e build          # untracked files (old symlinks, .uid) must go before checkout
find "$WT/game" -xtype l -delete 2>/dev/null || true   # dangling symlinks
git -C "$WT" checkout --detach -q -f "$(git -C "$SRC" rev-parse "$BUILD_REF")"

link() { # link ignored files/dirs from SRC into WT when WT lacks them
  local rel="$1"; [ -e "$SRC/$rel" ] || return 0
  if [ -d "$SRC/$rel" ] && [ ! -L "$WT/$rel" ]; then
    # dir: link every entry the worktree does not track
    mkdir -p "$WT/$rel"
    for f in "$SRC/$rel"/*; do local b; b="$(basename "$f")"; [ -e "$WT/$rel/$b" ] || ln -s "$f" "$WT/$rel/$b"; done
  elif [ ! -e "$WT/$rel" ]; then ln -s "$SRC/$rel" "$WT/$rel"; fi
}
# every asset directory (a hard-coded list missed v2/downtown and v2/external/*: the 7b85ab4 build had no downtown)
for d in $(cd "$SRC" && find game/assets -type d | sort) game/addons/terrain_3d/bin game/data; do link "$d"; done
ln -sfn "$SRC/data" "$WT/data" 2>/dev/null || true
fi

BUILD_OUT="${SRS_BUILD_OUT:-$WT/build}"
cd "$WT/game"
echo "== import ($(date +%H:%M))"; godot --headless --import --path . >/tmp/srs-build-import.log 2>&1 || true
grep -c "ERROR" /tmp/srs-build-import.log || true
echo "== script errors: $(godot --headless --path . --quit 2>&1 | grep -c 'SCRIPT ERROR')"
mkdir -p "$BUILD_OUT/linux" "$BUILD_OUT/android" "$BUILD_OUT/macos"
if [ "$what" = all ] || [ "$what" = linux ]; then
  echo "== linux ($(date +%H:%M))"
  godot --headless --path . --export-release Linux "$BUILD_OUT/linux/swamp_rabbit_surfers.x86_64" >/tmp/srs-build-linux.log 2>&1 || { echo "linux FAILED (see /tmp/srs-build-linux.log)"; exit 1; }
  cp "$SRC/tools/steamdeck/launch.sh" "$SRC/tools/steamdeck/launch-safe.sh" "$BUILD_OUT/linux/"
  python3 "$SRC/tools/steam_assets.py" "$BUILD_OUT/linux"
  # Raw exports can target a different commit from the working tree.
  sed 's/ {version}//' "$SRC/tools/steamdeck/README.txt" > "$BUILD_OUT/linux/README.txt"
  echo "linux done"
fi
if [ "$what" = all ] || [ "$what" = macos ]; then
  echo "== macOS ($(date +%H:%M))"
  godot --headless --path . --export-release macOS "$BUILD_OUT/macos/swamp_rabbit_surfers.zip" >/tmp/srs-build-macos.log 2>&1 || { echo "macOS FAILED (see /tmp/srs-build-macos.log)"; exit 1; }
  python3 "$SRC/tools/steam_assets.py" --zip "$BUILD_OUT/macos/swamp_rabbit_surfers.zip"
fi
if [ "$what" = all ] || [ "$what" = android ]; then
  # shellcheck disable=SC1090
  . <(sed 's/^/KS_/' "$KS")
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(dirname "$KS")/$(basename "$KS_STORE_FILE")" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KS_KEY_ALIAS" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KS_KEY_PASSWORD"
  echo "== android ($(date +%H:%M))"
  godot --headless --path . --export-release Android "$BUILD_OUT/android/swamp_rabbit_surfers_release.apk" >/tmp/srs-build-android.log 2>&1 || { echo "android FAILED (see /tmp/srs-build-android.log)"; exit 1; }
  echo "android done"
fi
echo "== done ($(date +%H:%M)) commit $(git -C "$WT" rev-parse --short HEAD)${SRS_BUILD_TREE:+ + working tree}"; ls -la "$BUILD_OUT/linux" "$BUILD_OUT/android" 2>/dev/null | grep -vE '^total|^d'
for f in "$BUILD_OUT/linux/swamp_rabbit_surfers.pck" "$BUILD_OUT/android/swamp_rabbit_surfers_release.apk"; do
  if [ -f "$f" ]; then echo "== $f"; python3 "$SRC/tools/pack_report.py" "$f" "$WT/game" | head -24; python3 "$SRC/tools/check_pack_required.py" "$WT/game" "$f"; fi
done  # an if, not `[ -f ] && ...`: a linux-only run has no APK, and the false test was the script's exit status
