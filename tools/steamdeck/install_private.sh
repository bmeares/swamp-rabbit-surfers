#!/usr/bin/env bash
# install_private.sh NAME VERSION: takes the version tried in ~/srs-try/NAME (try_update.sh) into the real game on the Deck.
# Only with the household's word. Backs up saves first, touches no save, refuses while the game runs.
set -euo pipefail
DECK=${DECK:-deck@192.168.0.77}
ssh -o BatchMode=yes "$DECK" "bash -s -- $(basename "$1") $2" <<'R'
set -euo pipefail
exec 9>/tmp/srs-deck.lock; flock -w 20 9
if pgrep -f '^([^ ]*/)?swamp_rabbit_surfers.x86_64( |$)' >/dev/null; then echo "the game is running: nothing changed"; exit 9; fi
R="$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers"; T=$(ls -d "$HOME/srs-try/$1/data/godot/app_userdata/Swamp Rabbit Surfers"/updates*/ | tail -1); U="$R/$(basename "$T")"
grep -q "\\\\\"version\\\\\":\\\\\"$2\\\\\"" "$T/active.json" || { echo "the copy does not hold $2"; exit 1; }
SUM=$(grep -oE '[0-9a-f]{64}' "$T/active.json" | while read -r s; do [ -f "$T/$s.pck" ] && echo "$s" && break; done)
B="$HOME/srs-backup-before-$2"; mkdir "$B"; find "$R" -maxdepth 1 -type f -exec cp -a {} "$B/" \;; mkdir "$B/updates"; cp -a "$U"/*.json "$B/updates/"
sums() { (cd "$R" && sha256sum save.json slot_*.json slots.json settings.json | sha256sum); }
before=$(sums)
cp --reflink=auto "$T/$SUM.pck" "$U/$SUM.pck"; echo "$SUM  $U/$SUM.pck" | sha256sum -c - >/dev/null
cp -a "$U/active.json" "$U/previous.json"; cp "$T/active.json" "$U/active.json.new"; mv "$U/active.json.new" "$U/active.json"; sync
[ "$before" = "$(sums)" ] && echo "installed $2; saves and settings unchanged; backup in $B"
R
