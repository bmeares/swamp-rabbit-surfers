#!/usr/bin/env bash
# b40 DECK: reproducible headful bench on the Steam Deck (ssh deck@192.168.0.77), run from this box.
#
#   tools/deck_bench.sh seed                                  # (re)make the isolated bench user dir on the Deck
#   tools/deck_bench.sh run <label> <Ultra|Low|Basic> [--ffg] [bench user args...]
#   tools/deck_bench.sh suite <tag> [Ultra|Low ...]           # the standard set: city, falls_still, srt (north), city_ffg
#
# The game runs from the installed launcher (~/Games/SwampRabbitSurfers, the thin launcher + the active pack in its user
# dir) with XDG_DATA_HOME pointed at ~/srs-bench/xdg, so the playtester's slots / settings are never touched (the bench
# swaps in a throwaway in-memory save, and autosaves would land in the active slot file). The seed copies the playtester's
# warm caches (tiles, build cache, shader caches) and hard-links the downloaded packs, i.e. a warm "returning player".
# Engine args mirror launch.sh: --resolution 1280x800 --fullscreen --max-fps 60, Forward+ for Ultra, Mobile otherwise,
# user args --perf --steam-deck --quality=<q>. --ffg writes user://event_override.json = fall_for_greenville (free-play
# override; the bench save is free play) for that run only.
# Results: /mnt/data_pool/srs-scratch/b40/deck/bench/<label>/{bench_*.json,perf.log,stdout.log}.
# Works in Desktop Mode (KWin Xwayland :0) and Game Mode (gamescope Xwayland :0); in Game Mode a window started over ssh
# may not get focus, so prefer Desktop Mode for timing and note which one was used. Each run wakes the panel
# (kscreen-doctor --dpms on) and holds a kde-inhibit unit (srs-bench-inhibit, 90 min): a blanked panel gives ~1 fps.
set -euo pipefail
DECK=${DECK:-deck@192.168.0.77}
OUT=${DECK_BENCH_OUT:-/mnt/data_pool/srs-scratch/b40/deck/bench}
GAME_DIR=${DECK_GAME_DIR:-/home/deck/Games/SwampRabbitSurfers}
XD=/home/deck/srs-bench/xdg
U="$XD/godot/app_userdata/Swamp Rabbit Surfers"
REAL="/home/deck/.local/share/godot/app_userdata/Swamp Rabbit Surfers"

seed() {
	ssh "$DECK" bash -s <<EOF
set -e
rm -rf "$XD"; mkdir -p "$U/logs"
cd "$REAL"
for f in settings.json calendar.json first_steps.json; do [ -f "\$f" ] && cp -a "\$f" "$U/"; done
for d in cache shader_cache vulkan; do [ -d "\$d" ] && cp -a "\$d" "$U/"; done
for d in updates2 updates3; do
  [ -d "\$d" ] || continue
  mkdir -p "$U/\$d"
  for f in "\$d"/*; do case "\$f" in *.pck|*.zip) ln "\$f" "$U/\$f";; *) cp -a "\$f" "$U/\$f";; esac; done
done
rm -f "$U/updates3/failed.json" "$U/updates3/dismissed.json"
du -sh "$U"; ls "$U"
EOF
}

run() {
	local label=$1 q=$2; shift 2
	local ffg=0 args=()
	for a in "$@"; do if [[ $a == --ffg ]]; then ffg=1; else args+=("$a"); fi; done
	local rm=mobile; [[ $q == Ultra ]] && rm=forward_plus
	mkdir -p "$OUT/$label"
	echo "DECK_BENCH $label quality=$q renderer=$rm ffg=$ffg args=${args[*]}"
	ssh "$DECK" bash -s -- "$q" "$rm" "$ffg" "${args[@]}" > "$OUT/$label/stdout.log" 2>&1 <<EOF || true
set -u
q=\$1; rm=\$2; ffg=\$3; shift 3
pkill -f swamp_rabbit_surfers.x86_64 && sleep 3
export XDG_DATA_HOME="$XD" XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0
[ -S /run/user/1000/wayland-0 ] && export WAYLAND_DISPLAY=wayland-0
xa=\$(ls -t /run/user/1000/xauth_* 2>/dev/null | head -1); [ -n "\$xa" ] && export XAUTHORITY="\$xa"
rm -f "$U/event_override.json"
[ "\$ffg" = 1 ] && echo '{"id":"fall_for_greenville"}' > "$U/event_override.json"
ls "$U"/logs/bench_*.json 2>/dev/null > /tmp/srs_bench_before.txt || true
mode=desktop; pgrep -x gamescope >/dev/null && mode=gamescope
# A blanked panel (DPMS Off after idle) throttles presentation to ~1 fps: wake it and hold an inhibitor (desktop mode).
if [ "\$mode" = desktop ]; then
  grep -q On /sys/class/drm/card*-eDP-1/dpms || systemd-run --user --collect --wait -q kscreen-doctor --dpms on
  systemctl --user is-active -q srs-bench-inhibit || systemd-run --user --collect --unit=srs-bench-inhibit -q kde-inhibit --power --screenSaver sleep 5400
fi
echo "DPMS \$(cat /sys/class/drm/card*-eDP-1/dpms)"
echo "MODE \$mode PWR \$(cat /sys/class/power_supply/BAT1/status) \$(cat /sys/class/power_supply/BAT1/capacity)% LOAD \$(cut -d' ' -f1-3 /proc/loadavg)"
cd "$GAME_DIR"
echo "CMD XDG_DATA_HOME=$XD ./swamp_rabbit_surfers.x86_64 --resolution 1280x800 --fullscreen --max-fps 60 --rendering-method \$rm -- --perf --steam-deck --quality=\$q \$*"
setsid ./swamp_rabbit_surfers.x86_64 --resolution 1280x800 --fullscreen --max-fps 60 --rendering-method \$rm -- --perf --steam-deck --quality=\$q "\$@" > /tmp/srs_bench_run.log 2>&1 < /dev/null &
pid=\$!
t=0
while kill -0 \$pid 2>/dev/null && [ \$t -lt 900 ]; do sleep 5; t=\$((t+5)); done
kill -0 \$pid 2>/dev/null && { echo "TIMEOUT after \$t s"; kill \$pid; sleep 3; kill -9 \$pid 2>/dev/null; }
echo "WALL \$t s"
rm -f "$U/event_override.json"
grep -E "BENCH|SCRIPT ERROR|ERROR" /tmp/srs_bench_run.log | grep -v "^   at" | head -40
EOF
	cat "$OUT/$label/stdout.log"
	local new
	new=$(ssh "$DECK" "ls -t '$U'/logs/bench_*.json 2>/dev/null | head -1")
	if [[ -n $new ]] && ! ssh "$DECK" "grep -qx '$new' /tmp/srs_bench_before.txt"; then
		scp -q "$DECK:$new" "$OUT/$label/"
	else
		echo "DECK_BENCH $label: no new bench json"
	fi
	scp -q "$DECK:$U/logs/perf.log" "$OUT/$label/perf.log" || true
	scp -q "$DECK:/tmp/srs_bench_run.log" "$OUT/$label/godot_stdout.log" || true
}

case ${1:-} in
	seed) seed ;;
	run) shift; run "$@" ;;
	suite)
		tag=${2:?tag}; shift 2
		qs=("$@"); [[ ${#qs[@]} -eq 0 ]] && qs=(Ultra Low)
		for q in "${qs[@]}"; do
			run "${tag}_${q}_city" "$q" --bench=city
			run "${tag}_${q}_falls_still" "$q" --bench=city --bench-speed=0 --bench-secs=45
			run "${tag}_${q}_srt" "$q" --bench=north
			run "${tag}_${q}_city_ffg" "$q" --ffg --bench=city
		done ;;
	*) sed -n 2,20p "$0"; exit 2 ;;
esac
