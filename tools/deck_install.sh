#!/usr/bin/env bash
# Install the current native Linux release on a Steam Deck, preserving saves and caches.
#   tools/deck_install.sh [--src <HTTPS URL | .tar.gz | release dir>] [--channel <file.json>]
#                         [--no-preseed] [--art <dir>] [--no-steam-restart]
#   tools/deck_install.sh --art-only [--art <dir>] [--no-steam-restart]
#   tools/deck_install.sh --info | --dry-run | --help
# DECK selects the SSH target. --test-root <absolute dir> isolates installation,
# userdata and staging there and skips every Steam action (including art-only).
# ABI/channel/update directory follow game/update/updater.gd. The pinned public
# key verifies channel signatures before their URLs are trusted; preseed requires
# matching ABI/engine, SHA256 AND byte length before active.json is replaced.
# The installed binary alone is stopped. Saves, settings and all caches stay in
# place; timestamped userdata/shortcut backups and previous installs are retained.
# Backups omit regenerable caches and large content packs, but keep update metadata.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
DECK=${DECK:-deck@192.168.0.77}
UPDATER="$REPO/game/update/updater.gd"
BASE=$(sed -n 's/^const BASE := "\(https:\/\/[^\"]*\/\)"$/\1/p' "$UPDATER")
ABI=$(sed -n 's/^const ABI := \([0-9][0-9]*\)$/\1/p' "$UPDATER")
[[ -n $BASE ]] || { echo "Cannot determine updater URL" >&2; exit 2; }
[[ $ABI =~ ^[0-9]+$ ]] || { echo "Cannot determine updater ABI" >&2; exit 2; }
CHANNEL="stable-abi$ABI.json"
[[ $ABI -gt 2 ]] || CHANNEL=stable.json
ENGINE=$(<"$REPO/.godot-version")
[[ $ENGINE == *-* ]] || ENGINE="$ENGINE-stable"
ENGINE="$ENGINE (official)"
TEST_ROOT=""; SRC=""; ART="$REPO/assets-src/steam/sunday"; PRESEED=1; RESTART=1; MODE=install
while [[ $# -gt 0 ]]; do
	case $1 in
		--src|--art|--channel|--test-root)
			[[ $# -ge 2 && -n $2 ]] || { echo "$1 needs a value" >&2; exit 2; }
			case $1 in --src) SRC=$2;; --art) ART=$2;; --channel) CHANNEL=$2;; --test-root) TEST_ROOT=$2;; esac
			shift ;;
		--no-preseed) PRESEED=0 ;;
		--no-steam-restart) RESTART=0 ;;
		--art-only) MODE=art ;;
		--info) MODE=info ;;
		--dry-run) MODE=dry ;;
		--help|-h) sed -n '2,15p' "$0"; exit 0 ;;
		*) echo "Unknown option: $1" >&2; exit 2 ;;
	esac
	shift
done
[[ $CHANNEL =~ ^[A-Za-z0-9._-]+\.json$ ]] || { echo "Channel must be a JSON filename" >&2; exit 2; }
STAMP=$(date -u +%Y%m%dT%H%M%SZ)-$$
LBAK=${SRS_DECK_BACKUP_DIR:-$REPO/build/deck-backups}
GAME=/home/deck/Games/SwampRabbitSurfers
UD="/home/deck/.local/share/godot/app_userdata/Swamp Rabbit Surfers"
RD=/home/deck/srs-install-$STAMP
if [[ -n $TEST_ROOT ]]; then
	[[ $TEST_ROOT == /* && $TEST_ROOT != / ]] || { echo "--test-root must be an absolute directory other than /" >&2; exit 2; }
	GAME=$TEST_ROOT/Games/SwampRabbitSurfers; UD="$TEST_ROOT/userdata/Swamp Rabbit Surfers"; RD=$TEST_ROOT/staging-$STAMP; RESTART=0
fi
say() { printf 'DECK_INSTALL %s\n' "$*"; }
# SSH runs a shell: quote each argument as shell code, including paths with spaces.
remote() {
	local command="" quoted arg
	for arg in "$@"; do printf -v quoted '%q' "$arg"; command+="${command:+ }$quoted"; done
	ssh "$DECK" "$command"
}
if [[ $MODE == dry ]]; then
	say "target=$DECK ABI=$ABI engine=$ENGINE channel=$BASE$CHANNEL"
	say "install=$GAME userdata=$UD updates=updates$ABI preseed=$PRESEED"
	say "source=${SRC:-signed channel installer}; caches/settings preserved; Steam restart=$RESTART"
	exit 0
fi
if [[ $MODE == info ]]; then
	remote python3 -I - "$GAME" "$UD" <<'PY'
import json,pathlib,sys
game,user=map(pathlib.Path,sys.argv[1:])
print('INSTALL',game)
if (game/'README.txt').exists(): print((game/'README.txt').read_text().splitlines()[0])
for folder in [user,*sorted(user.glob('updates*'))]:
    print('USERDATA',folder,'present' if folder.exists() else 'absent')
for active in sorted(user.glob('updates*/active.json')):
    try:
        payload=json.loads(json.loads(active.read_text())['payload'])
        print('ACTIVE',active,'version',payload['version'],'abi',payload['abi'])
    except (OSError,KeyError,ValueError,TypeError) as error: print('ACTIVE',active,'unreadable:',error)
PY
	if [[ -z $TEST_ROOT ]]; then
		remote mkdir -p "$RD"
		scp -q "$REPO/tools/deck_steam.py" "$DECK:$RD/deck_steam.py"
		remote python3 -I "$RD/deck_steam.py" info
	fi
	exit 0
fi
remote mkdir -p "$RD" "$UD" "$(dirname "$GAME")"
scp -q "$REPO/tools/deck_steam.py" "$DECK:$RD/deck_steam.py"

# Restore only a runtime mask this invocation created. Never stop gamescope or
# alter an existing user mask; its Upholds= would otherwise race the art writes.
STEAM_RECOVERY=0
WORK=""
restore_steam() {
 remote bash -s -- "$RD" <<'EOF'
set -euo pipefail
stage=$1
export DISPLAY=:0 XDG_RUNTIME_DIR="/run/user/$(id -u)"
if [[ -f $stage/steam-owned-mask ]]; then
 systemctl --user unmask --runtime steam-launcher.service
 systemctl --user start steam-launcher.service
 rm -f "$stage/steam-owned-mask"
elif [[ -f $stage/steam-desktop-stopped ]]; then
 systemd-run --user --collect --unit="srs-steam-$(date +%s)" steam -silent >/dev/null
 rm -f "$stage/steam-desktop-stopped"
fi
EOF
}
stop_steam() {
 [[ $RESTART == 1 ]] || return 0
 STEAM_RECOVERY=1
 say "stopping Steam"
 remote bash -s -- "$RD" <<'EOF'
set -euo pipefail
stage=$1
export DISPLAY=:0 XDG_RUNTIME_DIR="/run/user/$(id -u)"
owned_mask=0
failed_stop() {
 status=$?
 if [[ $status != 0 && $owned_mask == 1 ]]; then
  if systemctl --user unmask --runtime steam-launcher.service && systemctl --user start steam-launcher.service; then
   rm -f "$stage/steam-owned-mask"
  fi
 fi
}
trap failed_stop EXIT
if pgrep -x 'gamescope|gamescope-wl' >/dev/null || systemctl --user is-active --quiet gamescope-session.target; then
 echo gamescope > "$stage/steam-mode"
 state=$(systemctl --user is-enabled steam-launcher.service 2>/dev/null || true)
 [[ $state != masked* ]] || { echo "Steam launcher has an existing mask; leaving it unchanged" >&2; exit 1; }
 if ! systemctl --user is-active --quiet steam-launcher.service; then
  echo "Gaming Mode Steam launcher is not active; refusing to guess its lifecycle" >&2; exit 1
 fi
 systemctl --user mask --runtime steam-launcher.service
 owned_mask=1
 touch "$stage/steam-owned-mask"
 # Graceful shutdown first, with automatic Upholds restarts temporarily blocked.
 steam -shutdown >/dev/null 2>&1 &
 for i in $(seq 1 10); do pgrep -f '(ubuntu12_32|steamrt64)/steam( |$)' >/dev/null || break; sleep 1; done
 systemctl --user stop steam-launcher.service
else
 echo desktop > "$stage/steam-mode"
 if ! pgrep -f '(ubuntu12_32|steamrt64)/steam( |$)' >/dev/null; then echo "Steam was not running"; exit 0; fi
 touch "$stage/steam-desktop-stopped"
 steam -shutdown >/dev/null 2>&1 &
fi
quiet=0
for i in $(seq 1 60); do
 if pgrep -f '(ubuntu12_32|steamrt64)/steam( |$)' >/dev/null; then quiet=0; else quiet=$((quiet+1)); fi
 [[ $quiet -lt 3 ]] || { echo "Steam stopped; configuration writes are safe"; exit 0; }
 sleep 1
 done
echo "Steam still running or restarting after 60 s" >&2; exit 1
EOF
}
start_steam() {
 [[ $RESTART == 1 ]] || { say "Steam not restarted: the new art shows after Steam restarts or the Deck reboots"; return 0; }
 restore_steam
 remote bash -s -- "$RD" <<'EOF'
set -euo pipefail
stage=$1
mode=$(cat "$stage/steam-mode" 2>/dev/null || echo desktop)
# An initially idle desktop is left idle. In Gaming Mode, unmask/start above
# restores the actual launcher service; never start a second desktop client.
if [[ $mode == desktop ]] && ! pgrep -f '(ubuntu12_32|steamrt64)/steam( |$)' >/dev/null; then exit 0; fi
up=0
for i in $(seq 1 120); do
 if pgrep -f '(ubuntu12_32|steamrt64)/steam( |$)' >/dev/null; then up=$((up+1)); else up=0; fi
 [[ $up -lt 3 ]] || { echo "Steam is running again ($mode)"; exit 0; }
 sleep 1
done
echo "Steam launcher was restored but the client did not come back" >&2; exit 1
EOF
 STEAM_RECOVERY=0
}
cleanup_install() {
 status=$?
 if [[ $STEAM_RECOVERY == 1 ]]; then
  say "restoring Steam after the installer stopped"
  restore_steam || say "Steam could not be restored automatically; staging recovery markers remain at $RD"
 fi
 [[ -z $WORK ]] || rm -rf "$WORK"
 return "$status"
}
trap cleanup_install EXIT

install_art() {
	for name in portrait wide hero logo; do [[ -f $ART/$name.png ]] || { say "missing $ART/$name.png"; return 1; }; done
	remote mkdir -p "$RD/art"
	scp -q "$ART"/{portrait,wide,hero,logo}.png "$DECK:$RD/art/"
	for name in icon.png logo-position.json; do
		[[ ! -f $ART/$name ]] || scp -q "$ART/$name" "$DECK:$RD/art/"
	done
	if [[ -f $ART/icon.png ]]; then
		remote mkdir -p "$GAME"
		remote cp "$RD/art/icon.png" "$GAME/icon.png"
	fi
	if [[ -n $TEST_ROOT ]]; then
		remote mkdir -p "$GAME/Steam"
		remote cp -a "$RD/art/." "$GAME/Steam/"
		say "test root: art staged; Steam untouched"
	else
		remote python3 -I "$RD/deck_steam.py" art --src "$RD/art"
		remote python3 -I "$RD/deck_steam.py" info
	fi
}
if [[ $MODE == art ]]; then
	stop_steam
	install_art
	start_steam
	exit 0
fi

WORK=$(mktemp -d /tmp/srs-deck-installer.XXXXXX)
# This helper executes on the Deck with its stdlib and openssl, and is exercised
# unchanged by the offline transport fixture. It never reads a private key.
cat > "$WORK/verify_update.py" <<'PY'
import base64,hashlib,json,os,pathlib,re,shutil,subprocess,sys,tempfile
mode,envelope,key,abi,engine,base,*args=sys.argv[1:]
abi=int(abi)
def metadata(path):
    raw=pathlib.Path(path).read_bytes()
    if len(raw)>131072: raise ValueError('channel exceeds 128 KiB')
    outer=json.loads(raw)
    if not isinstance(outer.get('payload'),str): raise ValueError('missing signed payload')
    signature=base64.b64decode(outer['signature'],validate=True)
    with tempfile.NamedTemporaryFile() as temporary:
        temporary.write(signature);temporary.flush()
        subprocess.run(['openssl','dgst','-sha256','-verify',key,'-signature',temporary.name],input=outer['payload'].encode(),capture_output=True,check=True)
    payload=json.loads(outer['payload'])
    version=str(payload.get('version',''))
    if not re.fullmatch(r'\d{1,3}\.\d{1,3}\.\d{1,3}',version): raise ValueError('invalid release version')
    if payload.get('schema')!=1 or payload.get('abi')!=abi or payload.get('engine')!=engine:
        raise ValueError('channel schema, ABI or engine does not match this installer')
    item=payload['platforms']['linux']
    if not re.fullmatch('[0-9a-f]{64}',str(item.get('sha256',''))): raise ValueError('invalid content digest')
    if type(item.get('bytes')) is not int or not 0<item['bytes']<=2*1024**3: raise ValueError('invalid content byte length')
    for field,extension in [('url','.pck'),('installer','.tar.gz')]:
        url=item.get(field,'')
        prefixes=(base+'releases/',base+'installers/') if field=='installer' else (base+'releases/',)
        if not isinstance(url,str) or not url.startswith(prefixes) or not url.endswith(extension) or '..' in url or any(c in url for c in '\r\n\0'):
            raise ValueError('invalid signed '+field+' URL')
    return raw,payload,item
def matches(path,item):
    path=pathlib.Path(path)
    if not path.is_file() or path.stat().st_size!=item['bytes']: return False
    digest=hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda:source.read(1024*1024),b''): digest.update(block)
    return digest.hexdigest()==item['sha256']
def atomic(path,data):
    temporary=path.with_name(path.name+'.tmp')
    with temporary.open('wb') as target:
        target.write(data);target.flush();os.fsync(target.fileno())
    os.replace(temporary,path)
try:
    raw,payload,item=metadata(envelope)
    if mode=='inspect':
        pathlib.Path(args[0]).write_text(json.dumps(payload))
        print('DECK_INSTALL verified channel',payload['version'],'ABI',abi,'engine',engine)
    elif mode=='probe':
        sys.exit(0 if matches(args[0],item) else 1)
    elif mode=='check':
        if not matches(args[0],item): raise ValueError('content SHA256 or byte length mismatch')
    elif mode=='activate':
        folder=pathlib.Path(args[0]);source=pathlib.Path(args[1]);stamp=args[2]
        folder.mkdir(parents=True,exist_ok=True)
        pack=folder/(item['sha256']+'.pck')
        if not matches(source,item): raise ValueError('content SHA256 or byte length mismatch; selection unchanged')
        if source!=pack:
            temporary=folder/(pack.name+'.tmp')
            shutil.copyfile(source,temporary)
            if not matches(temporary,item):
                temporary.unlink();raise ValueError('staged content verification failed')
            os.replace(temporary,pack)
        active=folder/'active.json'
        if active.exists():
            shutil.copy2(active,folder/('active.json.bak-'+stamp))
            try:
                old,_,prior=metadata(active)
                if prior['sha256']!=item['sha256'] and matches(folder/(prior['sha256']+'.pck'),prior): atomic(folder/'previous.json',old)
            except (ValueError,KeyError,TypeError,subprocess.CalledProcessError): pass
        atomic(folder/'channel.json',raw)
        atomic(active,raw)
        for name in ['starting','failed.json']:
            (folder/name).unlink(missing_ok=True)
        print('DECK_INSTALL activated',payload['version'],item['bytes'],'verified bytes',item['sha256'])
    else: raise ValueError('unknown verification mode')
except (ValueError,KeyError,TypeError,OSError,subprocess.CalledProcessError) as error:
    print('DECK_INSTALL verification failed:',error,file=sys.stderr);sys.exit(1)
PY
scp -q "$WORK/verify_update.py" "$REPO/game/update/public.pem" "$DECK:$RD/"
verify() { remote python3 -I "$RD/verify_update.py" "$1" "$RD/channel.json" "$RD/public.pem" "$ABI" "$ENGINE" "$BASE" "${@:2}"; }
if [[ -z $SRC || $PRESEED == 1 ]]; then
	remote curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -H 'Cache-Control: no-cache' -o "$RD/channel.json" "$BASE$CHANNEL"
	verify inspect "$RD/resolved.json"
fi

# Resolve and verify the installer completely before stopping the game.
TGZ=""; URL=""
if [[ -z $SRC ]]; then
	URL=$(remote python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["platforms"]["linux"]["installer"])' "$RD/resolved.json")
elif [[ $SRC == https://* ]]; then URL=$SRC
elif [[ $SRC == *://* ]]; then say "installer URL must use HTTPS"; exit 2
elif [[ -d $SRC ]]; then
	shopt -s nullglob
	archives=("$SRC"/swamp_rabbit_surfers-*-linux.tar.gz)
	[[ ${#archives[@]} == 1 ]] || { say "release directory must contain exactly one Linux installer"; exit 2; }
	TGZ=${archives[0]}
else TGZ=$SRC
fi
say "installer ${URL:-$TGZ}"
if [[ -n $TGZ ]]; then
	[[ -f $TGZ ]] || { say "installer not found: $TGZ"; exit 2; }
	if [[ -f $(dirname "$TGZ")/SHA256SUMS ]]; then
		python3 -I - "$TGZ" "$(dirname "$TGZ")/SHA256SUMS" <<'PY'
import hashlib,pathlib,sys
path=pathlib.Path(sys.argv[1]);rows=[line.split(maxsplit=1) for line in pathlib.Path(sys.argv[2]).read_text().splitlines() if line.strip()]
expected={row[0] for row in rows if len(row)==2 and pathlib.PurePosixPath(row[1].lstrip('*')).name==path.name}
with path.open('rb') as source: digest=hashlib.file_digest(source,'sha256').hexdigest()
if expected!={digest}: raise SystemExit('installer SHA256SUMS mismatch or missing entry')
PY
	fi
	installer_sha=$(sha256sum "$TGZ"); installer_sha=${installer_sha%% *}
	scp -q "$TGZ" "$DECK:$RD/linux.tar.gz"
	remote python3 -I -c 'import hashlib,sys;stream=open(sys.argv[1],"rb");assert hashlib.file_digest(stream,"sha256").hexdigest()==sys.argv[2],"installer transfer checksum mismatch"' "$RD/linux.tar.gz" "$installer_sha"
else
	remote curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$RD/linux.tar.gz" "$URL"
	remote curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$RD/SHA256SUMS" "${URL%/*}/SHA256SUMS"
	remote python3 -I - "$RD/linux.tar.gz" "$RD/SHA256SUMS" "${URL##*/}" <<'PY'
import hashlib,pathlib,sys
rows=[line.split(maxsplit=1) for line in pathlib.Path(sys.argv[2]).read_text().splitlines() if line.strip()]
expected={r[0] for r in rows if len(r)==2 and pathlib.PurePosixPath(r[1].lstrip('*')).name==sys.argv[3]}
with pathlib.Path(sys.argv[1]).open('rb') as source: digest=hashlib.file_digest(source,'sha256').hexdigest()
if expected!={digest}: raise SystemExit('installer SHA256SUMS mismatch or missing entry')
PY
fi
remote python3 -I - "$RD" <<'PY'
import pathlib,tarfile,sys
stage=pathlib.Path(sys.argv[1]);destination=stage/'x';destination.mkdir()
with tarfile.open(stage/'linux.tar.gz') as archive:
    for member in archive.getmembers():
        parts=pathlib.PurePosixPath(member.name).parts
        if not parts or parts[0]!='SwampRabbitSurfers' or '..' in parts or member.name.startswith('/') or not (member.isfile() or member.isdir()):
            raise SystemExit('unsafe or unsupported installer archive member: '+member.name)
    archive.extractall(destination)
game=destination/'SwampRabbitSurfers'
for name in ['swamp_rabbit_surfers.x86_64','swamp_rabbit_surfers.pck','libterrain.linux.release.x86_64.so','launch.sh']:
    if not (game/name).is_file(): raise SystemExit('incomplete installer: '+name)
if not (game/'swamp_rabbit_surfers.x86_64').stat().st_mode&0o111: raise SystemExit('installer binary is not executable')
PY
PACK_SOURCE=""
if [[ $PRESEED == 1 ]]; then
	pack_sha=$(remote python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["platforms"]["linux"]["sha256"])' "$RD/resolved.json")
	PACK_SOURCE=$UD/updates$ABI/$pack_sha.pck
	if ! verify probe "$PACK_SOURCE"; then
		pack_url=$(remote python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["platforms"]["linux"]["url"])' "$RD/resolved.json")
		PACK_SOURCE=$RD/content.pck
		remote curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$PACK_SOURCE" "$pack_url"
		verify check "$PACK_SOURCE"
	fi
fi

# Only the running executable from this install may be stopped. No substring
# matching, shell processes, other installations or tmux sessions are touched.
remote python3 -I - "$GAME/swamp_rabbit_surfers.x86_64" <<'PY'
import os,pathlib,signal,sys,time
target=os.path.realpath(sys.argv[1]);pids=[]
for entry in pathlib.Path('/proc').iterdir():
    if not entry.name.isdigit(): continue
    try:
        if entry.stat().st_uid==os.getuid() and os.readlink(entry/'exe').removesuffix(' (deleted)')==target: pids.append(int(entry.name))
    except (FileNotFoundError,PermissionError,ProcessLookupError): pass
for pid in pids:
    try: os.kill(pid,signal.SIGTERM)
    except ProcessLookupError: pass
deadline=time.monotonic()+10
while pids and time.monotonic()<deadline:
    pids=[pid for pid in pids if pathlib.Path('/proc',str(pid),'exe').exists()]
    if pids: time.sleep(0.1)
if pids: raise SystemExit('The installed game is still running; close it before installing: '+str(pids))
print('DECK_INSTALL stopped installed game PIDs',pids if pids else 'none remain')
PY
if [[ -n $TEST_ROOT ]]; then BACKUP=$TEST_ROOT/backups; else BACKUP=/home/deck/srs-backup; fi
remote bash -s -- "$UD" "$BACKUP" "$STAMP" "$TEST_ROOT" <<'BASH'
set -euo pipefail
user=$1; backup=$2; stamp=$3; test_root=$4
mkdir -p "$backup"
tar czf "$backup/userdata-$stamp.tgz" -C "$(dirname "$user")" \
 --exclude='Swamp Rabbit Surfers/cache' --exclude='Swamp Rabbit Surfers/shader_cache' --exclude='Swamp Rabbit Surfers/vulkan' \
 --exclude='*/updates*/*.pck' --exclude='*/updates*/*.zip' "$(basename "$user")"
if [[ -z $test_root ]]; then
 for file in /home/deck/.local/share/Steam/userdata/*/config/shortcuts.vdf; do
  [[ -f $file ]] || continue
  uid=$(basename "$(dirname "$(dirname "$file")")")
  cp -a "$file" "$backup/shortcuts-$uid-$stamp.vdf"
 done
fi
BASH
mkdir -p "$LBAK"
scp -q "$DECK:$BACKUP/userdata-$STAMP.tgz" "$LBAK/userdata-$STAMP.tgz"
say "userdata backup $LBAK/userdata-$STAMP.tgz"
ICON=$REPO/game/icon.png
[[ ! -f $ART/icon.png ]] || ICON=$ART/icon.png
scp -q "$ICON" "$DECK:$RD/icon.png"
remote bash -s -- "$RD" "$GAME" "$STAMP" <<'BASH'
set -euo pipefail
stage=$1; game=$2; stamp=$3
[[ ! -e $game ]] || mv "$game" "$game.prev-$stamp"
if ! mv "$stage/x/SwampRabbitSurfers" "$game"; then
 [[ ! -e $game.prev-$stamp ]] || mv "$game.prev-$stamp" "$game"
 exit 1
fi
cp "$stage/icon.png" "$game/icon.png"
BASH
if [[ $PRESEED == 1 ]]; then verify activate "$UD/updates$ABI" "$PACK_SOURCE" "$STAMP"; fi
if [[ -n $TEST_ROOT ]]; then say "test root: Steam steps skipped"
else
	stop_steam
	remote python3 -I "$RD/deck_steam.py" ensure --exe "$GAME/launch.sh" --start-dir "$GAME/" --icon "$GAME/icon.png"
	install_art
	start_steam
fi
remote rm -rf -- "$RD"
say "done; prior install $GAME.prev-$STAMP; saves, settings and caches preserved"
