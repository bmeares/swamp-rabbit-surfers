#!/usr/bin/env bash
set -euo pipefail
DECK_GAME_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
for name in swamp_rabbit_surfers.x86_64 swamp_rabbit_surfers.pck libterrain.linux.release.x86_64.so; do
 if [[ ! -f "$DECK_GAME_DIR/$name" ]]; then
  printf 'Missing %s. Extract the complete archive into one folder.\n' "$name" >&2
  exit 2
 fi
done
DECK_LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/swamp-rabbit-surfers"
mkdir -p "$DECK_LOG_DIR"
DECK_LOG="$DECK_LOG_DIR/deck-$(date -u +%Y%m%dT%H%M%SZ)-$$.log"
exec > >(tee "$DECK_LOG") 2>&1
printf 'Swamp Rabbit Surfers; log: %s\n' "$DECK_LOG"
DECK_ENGINE_ARGS=(--resolution 1280x800 --fullscreen --max-fps 60)
DECK_GAME_ARGS=(--perf --steam-deck --deck-default-ultra)
DECK_USER_ARGS=()
DECK_PROFILE=""
if [[ "${1:-}" == --deck-safe || "${1:-}" == --deck-basic ]]; then
 DECK_PROFILE="${1#--deck-}"
 DECK_PROFILE="${DECK_PROFILE^}"
 if [[ "$DECK_PROFILE" == Safe ]]; then DECK_PROFILE=Low; fi
 shift
 DECK_GAME_ARGS=(--perf --steam-deck "--quality=$DECK_PROFILE")
 printf 'Diagnostic launch: Mobile renderer, %s detail. Saves are preserved.\n' "$DECK_PROFILE"
fi
DECK_QUALITY="$DECK_PROFILE"
if [[ -z "$DECK_QUALITY" ]]; then DECK_QUALITY=Ultra; fi
if command -v python3 >/dev/null; then
 DECK_SAVED_QUALITY="$(python3 - <<'PY'
import json,os,pathlib
p=pathlib.Path(os.environ.get('XDG_DATA_HOME',str(pathlib.Path.home()/'.local/share')))/'godot/app_userdata/Swamp Rabbit Surfers/settings.json'
try:
 s=json.loads(p.read_text()); q=s.get('quality','Ultra')
 print(q if q in ('Basic','Low','High','Ultra') else 'Ultra')
except (OSError,ValueError): print('Ultra')
PY
 )"
 if [[ -z "$DECK_PROFILE" ]]; then DECK_QUALITY="$DECK_SAVED_QUALITY"; fi
fi
if [[ "$DECK_QUALITY" == Ultra ]]; then
 DECK_ENGINE_ARGS+=(--rendering-method forward_plus)
else
 DECK_ENGINE_ARGS+=(--rendering-method mobile)
fi
if [[ "${1:-}" == -- ]]; then
 shift
 DECK_USER_ARGS=("$@")
fi
cd -- "$DECK_GAME_DIR"
exec ./swamp_rabbit_surfers.x86_64 "${DECK_ENGINE_ARGS[@]}" -- "${DECK_GAME_ARGS[@]}" "${DECK_USER_ARGS[@]}"
