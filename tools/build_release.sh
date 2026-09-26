#!/usr/bin/env bash
# Build Linux x86_64 and a signed Android APK from a clean checkout of HEAD, so agents editing the
# working tree cannot leak half-done files into a build. Ignored binaries (assets, addon bins,
# generated data) are symlinked from the live checkout. Usage: tools/build_release.sh [linux|android|all]
set -euo pipefail
what="${1:-all}"
SRC="$(cd "$(dirname "$0")/.." && pwd)"
WT="${SRS_BUILD_DIR:-$SRC/../srs-build}"
KS="${SRS_KEYSTORE_PROPS:-$HOME/projects/trail-counter/app-native/keystore.properties}"
export XDG_DATA_HOME="$(mktemp -d /tmp/srs-data.XXXXXX)"
mkdir -p "$XDG_DATA_HOME/godot" && ln -s "$HOME/.local/share/godot/export_templates" "$XDG_DATA_HOME/godot/export_templates"  # templates live in the real data home

if [ ! -d "$WT/.git" ] && [ ! -f "$WT/.git" ]; then git -C "$SRC" worktree add --detach "$WT" HEAD; fi
git -C "$WT" clean -fdq -e .godot -e build          # untracked files (old symlinks, .uid) must go before checkout
find "$WT/game" -xtype l -delete 2>/dev/null || true   # dangling symlinks
git -C "$WT" checkout --detach -q -f "$(git -C "$SRC" rev-parse HEAD)"

link() { # link ignored files/dirs from SRC into WT when WT lacks them
  local rel="$1"; [ -e "$SRC/$rel" ] || return 0
  if [ -d "$SRC/$rel" ] && [ ! -L "$WT/$rel" ]; then
    # dir: link every entry the worktree does not track
    mkdir -p "$WT/$rel"
    for f in "$SRC/$rel"/*; do local b; b="$(basename "$f")"; [ -e "$WT/$rel/$b" ] || ln -s "$f" "$WT/$rel/$b"; done
  elif [ ! -e "$WT/$rel" ]; then ln -s "$SRC/$rel" "$WT/$rel"; fi
}
for d in game/assets/v2/audio game/assets/v2/audio/music game/assets/v2/buildings game/assets/v2/foliage game/assets/v2/landmarks game/assets/v2/npc game/assets/v2/pipeline game/assets/v2/props game/assets/v2/rider game/assets/v2/roads game/assets/v2/sky game/assets/v2/vehicles game/assets/v2/vista game/assets/v2/wildlife game/assets/models/landmarks game/assets/models game/addons/terrain_3d/bin game/data; do link "$d"; done
ln -sfn "$SRC/data" "$WT/data" 2>/dev/null || true

cd "$WT/game"
echo "== import ($(date +%H:%M))"; godot --headless --import --path . >/tmp/srs-build-import.log 2>&1 || true
grep -c "ERROR" /tmp/srs-build-import.log || true
echo "== script errors: $(godot --headless --path . --quit 2>&1 | grep -c 'SCRIPT ERROR')"
mkdir -p ../build/linux ../build/android
if [ "$what" = all ] || [ "$what" = linux ]; then
  echo "== linux ($(date +%H:%M))"; godot --headless --path . --export-release Linux ../build/linux/swamp_rabbit_surfers.x86_64 >/tmp/srs-build-linux.log 2>&1 || echo "linux FAILED (see /tmp/srs-build-linux.log)"; echo "linux done"
fi
if [ "$what" = all ] || [ "$what" = android ]; then
  # shellcheck disable=SC1090
  . <(sed 's/^/KS_/' "$KS")
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(dirname "$KS")/$(basename "$KS_STORE_FILE")" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KS_KEY_ALIAS" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KS_KEY_PASSWORD"
  echo "== android ($(date +%H:%M))"; godot --headless --path . --export-release Android ../build/android/swamp_rabbit_surfers_release.apk >/tmp/srs-build-android.log 2>&1 || echo "android FAILED (see /tmp/srs-build-android.log)"; echo "android done"
fi
echo "== done ($(date +%H:%M)) commit $(git -C "$WT" rev-parse --short HEAD)"; ls -la ../build/linux ../build/android 2>/dev/null | grep -vE '^total|^d'
