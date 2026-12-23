#!/usr/bin/env bash
# Try a release on a Steam Deck the way a player meets it: the installed game with copies of its saves and settings.
# Everything happens in ~/srs-try on the Deck; the player's own folders are only read. Delete that folder afterwards.
#
#   try_update.sh prep NAME               copy the installed game, its packs, settings, saves and graphics caches
#   try_update.sh select NAME VERSION     put VERSION from the local archive in, the way the game leaves it after a download
#   try_update.sh start NAME SECS STEPS   start the copy, do what the file STEPS says, fetch the pictures to build/try-update/NAME
#
# Before publishing: prep, select, start. After publishing: prep, then start with steps that download the update, then
# start again. STEPS has one step per line (Enter, arrows and WASD work everywhere in the game):
#   wait N · shot NAME · key K [K ...] · hold K SECS · until N FILE_PATTERN (in the updates folder) · note
# Example, from the title of 2.66.1 to the download: key Down Down Return / wait 2 / key Right Down Down Down Down Return
set -euo pipefail
cd "$(dirname "$0")/../.."
DECK=${DECK:-deck@192.168.0.77}; ARCHIVE=${ARCHIVE:-/mnt/data_pool/greenville/update}
what=$1; name=$(basename "$2"); app="srs-try/$name/data/godot/app_userdata/Swamp Rabbit Surfers"
ssh -o BatchMode=yes "$DECK" 'mkdir -p ~/srs-try'
rsync -a tools/steamdeck/try_update_remote.sh "$DECK:srs-try/remote.sh"
case $what in
  prep) ssh -o BatchMode=yes "$DECK" "bash srs-try/remote.sh prep $name";;
  select)
    abi=$(sed -n 's/^const ABI := \([0-9]*\).*/\1/p' game/update/updater.gd)
    pack=$ARCHIVE/releases/$3/linux-content.pck; sum=$(sha256sum "$pack" | cut -d' ' -f1)
    rsync -a "$pack" "$DECK:$app/updates$abi/$sum.pck"
    ssh -o BatchMode=yes "$DECK" "cd '$app/updates$abi' && cp active.json previous.json"
    rsync -a "$ARCHIVE/stable-abi$abi.json" "$DECK:$app/updates$abi/active.json"
    echo "selected $3 ($sum)";;
  start)
    out=build/try-update/$name; mkdir -p "$out"
    rsync -a "$4" "$DECK:srs-try/$name.steps"
    ssh -o BatchMode=yes -o ServerAliveInterval=20 "$DECK" "bash srs-try/remote.sh start $name $3 srs-try/$name.steps"
    rsync -a --delete "$DECK:srs-try/$name/shots/" "$out/"; ls "$out";;
  *) sed -n 2,14p "$0"; exit 2;;
esac
