#!/usr/bin/env bash
set -euo pipefail
DECK_GAME_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$DECK_GAME_DIR/launch.sh" --deck-safe "$@"
