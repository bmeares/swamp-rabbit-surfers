#!/usr/bin/env bash
# b40 DECK: install a Linux release (ABI-3 thin launcher) on the Steam Deck over ssh, keeping the player's saves.
# Run on this box. Re-runnable (art-only runs are safe at any time).
#
#   tools/deck_install.sh [--src <URL | .tar.gz | release dir>] [--no-preseed] [--art <dir>] [--no-steam-restart]
#   tools/deck_install.sh --art-only [--art <dir>] [--no-steam-restart]
#   tools/deck_install.sh --info
#
# Default --src: the linux installer named in the published channel (stable-abi3.json payload platforms.linux.installer).
# A release dir is e.g. build/b41-release (its swamp_rabbit_surfers-*-linux.tar.gz is used).
# Default --art: build/b40/art/steam/ingame (portrait.png, wide.png, hero.png, logo.png).
#
# What it does (on the Deck, user deck, no sudo):
#  1. Backup: the game's user dir minus packs and caches -> ~/srs-backup/userdata-<stamp>.tgz on the Deck AND
#     /mnt/data_pool/srs-scratch/b40/deck/backup/ here. Also the old install dir and shortcuts.vdf.
#  2. Stops the game. Moves ~/Games/SwampRabbitSurfers to ~/Games/SwampRabbitSurfers.prev-<stamp> (one kept, older
#     ones deleted) and extracts the tarball in its place (verifies SHA256SUMS when the release dir has one). Installs
#     the repo's game/icon.png as icon.png (the Steam shortcut icon; the tarball has none).
#  3. User data: keeps slots, settings, postcards, logs, shader caches; deletes cache/tiles and cache/build (they rebuild
#     on first launch). ABI-2 packs in updates2/ are left for the new launcher's clean_legacy() to delete (a test of it).
#  4. Pre-seed (default): fetches the signed channel envelope and the linux content pack on the Deck, checks the pack's
#     sha256 against the signed payload, and writes updates3/<sha256>.pck + updates3/active.json exactly like a finished
#     in-game download (the launcher still verifies the signature at boot). --no-preseed leaves the download to the
#     launcher screen (the real first-run player flow; needs a pad press on the Deck).
#  5. Steam: stops Steam (`steam -shutdown`), makes sure the "Swamp Rabbit Surfers" non-Steam shortcut points at
#     ~/Games/SwampRabbitSurfers/launch.sh (tools/deck_steam.py; the appid is read from shortcuts.vdf), copies the
#     library art into userdata/<id>/config/grid/<appid>{p,,_hero,_logo}.png, then starts Steam again:
#       Game Mode: gamescope-session restarts Steam by itself after the shutdown.
#       Desktop Mode: `steam -silent` is started again as a systemd --user unit (as SteamOS autostarts it).
#     Steam only picks up new grid art when it starts, so without the restart the art shows after the next reboot.
set -euo pipefail
DECK=${DECK:-deck@192.168.0.77}
REPO=$(cd "$(dirname "$0")/.." && pwd)
BASE=https://bmeares.com/greenville/update/
CHANNEL=stable-abi3.json
TEST_ROOT=""; SRC=""; ART="$REPO/build/b40/art/steam/ingame"; PRESEED=1; RESTART=1; MODE=install
while [[ $# -gt 0 ]]; do
	case $1 in
		--src) SRC=$2; shift ;;
		--art) ART=$2; shift ;;
		--channel) CHANNEL=$2; shift ;;
		--no-preseed) PRESEED=0 ;;
		--no-steam-restart) RESTART=0 ;;
		--art-only) MODE=art ;;
		--info) MODE=info ;;
		--test-root) TEST_ROOT=$2; shift ;;   # dry rehearsal: install under <dir>/Games, user dir <dir>/userdata, no Steam

		*) sed -n 2,36p "$0"; exit 2 ;;
	esac
	shift
done
STAMP=$(date +%Y%m%dT%H%M%S)
LBAK=/mnt/data_pool/srs-scratch/b40/deck/backup
RD=/home/deck/srs-install
GAME=/home/deck/Games/SwampRabbitSurfers
UD="/home/deck/.local/share/godot/app_userdata/Swamp Rabbit Surfers"
if [[ -n $TEST_ROOT ]]; then
	GAME=$TEST_ROOT/Games/SwampRabbitSurfers; UD="$TEST_ROOT/userdata/Swamp Rabbit Surfers"; RESTART=0
	ssh "$DECK" "mkdir -p '$UD' '$TEST_ROOT/Games'"
fi
say() { printf 'DECK_INSTALL %s\n' "$*"; }

ssh "$DECK" "mkdir -p $RD ~/srs-backup"
scp -q "$REPO/tools/deck_steam.py" "$DECK:$RD/deck_steam.py"

if [[ $MODE == info ]]; then
	ssh "$DECK" bash -s <<EOF
cat "$GAME/README.txt" 2>/dev/null | head -1
ls -la "$GAME"
python3 -I $RD/deck_steam.py info
ls -la "$UD" "$UD/updates2" "$UD/updates3" 2>/dev/null
for f in "$UD"/updates3/active.json "$UD"/updates2/active.json; do [ -f "\$f" ] && python3 -c 'import json,sys;p=json.loads(json.load(open(sys.argv[1]))["payload"]);print(sys.argv[1],p["version"],"abi",p["abi"])' "\$f"; done
pgrep -x gamescope >/dev/null && echo MODE game || echo MODE desktop
EOF
	exit 0
fi

stop_steam() {
	[[ $RESTART == 1 ]] || return 0
	say "stopping Steam"
	ssh "$DECK" bash -s <<'EOF'
export DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1000
if ! pgrep -f 'ubuntu12_32/steam( |$)' >/dev/null; then echo "steam not running"; exit 0; fi
pgrep -x gamescope >/dev/null && echo gamescope > /tmp/srs_steam_mode || echo desktop > /tmp/srs_steam_mode
steam -shutdown >/dev/null 2>&1 &
for i in $(seq 1 60); do pgrep -f 'ubuntu12_32/steam( |$)' >/dev/null || { echo "steam stopped after ${i}s"; exit 0; }; sleep 1; done
echo "steam still running after 60 s"; exit 1
EOF
}

start_steam() {
	[[ $RESTART == 1 ]] || { say "Steam not restarted: the new art shows after Steam restarts or the Deck reboots"; return 0; }
	ssh "$DECK" bash -s <<'EOF'
export DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1000
[ -S /run/user/1000/wayland-0 ] && export WAYLAND_DISPLAY=wayland-0
xa=$(ls -t /run/user/1000/xauth_* 2>/dev/null | head -1); [ -n "$xa" ] && export XAUTHORITY="$xa"
if pgrep -x gamescope >/dev/null; then  # Game Mode: the session restarts Steam by itself
  for i in $(seq 1 60); do pgrep -f 'ubuntu12_32/steam( |$)' >/dev/null && { echo "steam is up (restarted by gamescope-session)"; exit 0; }; sleep 1; done
fi
# Desktop Mode: start it as a user unit (the session's DISPLAY / DBUS / LANG; a child of this ssh shell dies with it)
if ! pgrep -x gamescope >/dev/null; then systemd-run --user --collect --unit=srs-steam-$(date +%s) steam -silent >/dev/null 2>&1; fi
up=0
for i in $(seq 1 120); do
  if pgrep -f 'ubuntu12_32/steam( |$)' >/dev/null; then up=$((up+1)); else up=0; fi
  [ $up -ge 20 ] && { echo "steam up and stable after ${i}s"; exit 0; }
  sleep 1
done
echo "steam did not come back; start it from the desktop (or reboot)"; exit 1
EOF
}

install_art() {
	[[ -d $ART ]] || { say "no art dir $ART"; return 1; }
	ssh "$DECK" "rm -rf $RD/art && mkdir -p $RD/art"
	scp -q "$ART"/{portrait,wide,hero,logo}.png "$DECK:$RD/art/"
	ssh "$DECK" "python3 -I $RD/deck_steam.py art --src $RD/art && python3 -I $RD/deck_steam.py info"
}

if [[ $MODE == art ]]; then
	stop_steam
	install_art
	start_steam
	exit 0
fi

# --- full install --------------------------------------------------------------------------------------------------
# 0. resolve the installer
TGZ=""; URL=""
if [[ -z $SRC ]]; then
	URL=$(curl -fsS "$BASE$CHANNEL" | python3 -c 'import json,sys;p=json.loads(json.load(sys.stdin)["payload"]);print(p["platforms"]["linux"]["installer"])')
elif [[ $SRC == http* ]]; then URL=$SRC
elif [[ -d $SRC ]]; then
	TGZ=$(ls "$SRC"/swamp_rabbit_surfers-*-linux.tar.gz | head -1)
	if [[ -f $SRC/SHA256SUMS ]]; then
		(cd "$SRC" && grep -- "-linux.tar.gz" SHA256SUMS | sed 's#  .*/#  #' | sha256sum -c -) || { say "SHA256SUMS mismatch"; exit 1; }
	fi
else TGZ=$SRC
fi
say "installer ${URL:-$TGZ}"
if [[ -n $TGZ ]]; then scp -q "$TGZ" "$DECK:$RD/linux.tar.gz"
else ssh "$DECK" "curl -fsSL --retry 3 -o $RD/linux.tar.gz '$URL'"
fi

# 1. backups
ssh "$DECK" bash -s <<EOF
set -e
cd "\$(dirname "$UD")"
tar czf ~/srs-backup/userdata-$STAMP.tgz --exclude="Swamp Rabbit Surfers/updates2" --exclude="Swamp Rabbit Surfers/updates3" \
  --exclude="Swamp Rabbit Surfers/cache" --exclude="Swamp Rabbit Surfers/shader_cache" --exclude="Swamp Rabbit Surfers/vulkan" "Swamp Rabbit Surfers"
cp -a ~/.local/share/Steam/userdata/*/config/shortcuts.vdf ~/srs-backup/shortcuts-$STAMP.vdf
ls -la ~/srs-backup/userdata-$STAMP.tgz
EOF
scp -q "$DECK:srs-backup/userdata-$STAMP.tgz" "$LBAK/userdata-$STAMP.tgz"
say "backup $LBAK/userdata-$STAMP.tgz"

# 2. stop the game, swap the install dir
scp -q "$REPO/game/icon.png" "$DECK:$RD/icon.png"
ssh "$DECK" bash -s <<EOF
set -e
[ -z "$TEST_ROOT" ] && pkill -f swamp_rabbit_surfers.x86_64 && sleep 3 || true
rm -rf "$RD/x" && mkdir -p "$RD/x" && tar xzf "$RD/linux.tar.gz" -C "$RD/x"
test -x "$RD/x/SwampRabbitSurfers/swamp_rabbit_surfers.x86_64" && test -f "$RD/x/SwampRabbitSurfers/launch.sh"
for d in "$GAME".prev-*; do [ -d "\$d" ] && rm -rf "\$d"; done
[ -d "$GAME" ] && mv "$GAME" "$GAME.prev-$STAMP"
mv "$RD/x/SwampRabbitSurfers" "$GAME"
cp "$RD/icon.png" "$GAME/icon.png"
head -1 "$GAME/README.txt"; ls -la "$GAME"
EOF

# 3. caches
ssh "$DECK" "rm -rf '$UD/cache/tiles' '$UD/cache/build'; ls '$UD'"

# 4. pre-seed the content pack
if [[ $PRESEED == 1 ]]; then
	ssh "$DECK" bash -s <<EOF
set -e
mkdir -p "$UD/updates3"; cd "$UD/updates3"
curl -fsS -H "Cache-Control: no-cache" -o active.json.seed "$BASE$CHANNEL"
read -r sha url bytes ver abi < <(python3 -I -c 'import json,sys;p=json.loads(json.load(open("active.json.seed"))["payload"]);l=p["platforms"]["linux"];print(l["sha256"],l["url"],l["bytes"],p["version"],p["abi"])')
echo "channel $CHANNEL: \$ver abi \$abi pack \$sha (\$bytes bytes)"
if [ ! -f "\$sha.pck" ] || [ "\$(sha256sum "\$sha.pck" | cut -d' ' -f1)" != "\$sha" ]; then
  curl -fsSL --retry 3 -o download.part "\$url"
  [ "\$(sha256sum download.part | cut -d' ' -f1)" = "\$sha" ] || { echo "pack sha256 mismatch"; rm -f download.part; exit 1; }
  mv download.part "\$sha.pck"
fi
[ -f active.json ] && cp active.json previous.json
mv active.json.seed active.json
rm -f starting failed.json
ls -la
EOF
fi

# 5. Steam shortcut + art
if [[ -n $TEST_ROOT ]]; then say "test root: Steam steps skipped"; ssh "$DECK" "rm -rf $RD/x $RD/linux.tar.gz"; exit 0; fi
stop_steam
ssh "$DECK" "python3 -I $RD/deck_steam.py ensure --exe $GAME/launch.sh --start-dir $GAME/ --icon $GAME/icon.png"
install_art
start_steam
ssh "$DECK" "rm -rf $RD/x $RD/linux.tar.gz"
say "done; the previous install is $GAME.prev-$STAMP (backup ~/srs-backup/userdata-$STAMP.tgz)"
