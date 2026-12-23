#!/usr/bin/env bash
# The Deck's half of try_update.sh (runs on the Deck, in ~/srs-try).
set -u
base=$HOME/srs-try; what=$1; prof=$base/$(basename "$2")
real="$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers"; app="$prof/data/godot/app_userdata/Swamp Rabbit Surfers"
exec 9>/tmp/srs-deck.lock
flock -w 1500 9 || { echo "another run holds the lock"; exit 8; }
if pgrep -f '^([^ ]*/)?swamp_rabbit_surfers.x86_64( |$)' >/dev/null; then echo "a game is running: leaving it alone"; exit 9; fi
if [ "$what" = prep ]; then
  mkdir -p "$prof/game" "$app"
  rsync -a --delete "$HOME/Games/SwampRabbitSurfers/" "$prof/game/"
  for d in "$real"/updates*/ "$real/shader_cache/" "$real/vulkan/"; do [ -d "$d" ] && rsync -a --delete "$d" "$app/$(basename "$d")/"; done
  find "$real" -maxdepth 1 -type f -exec cp -a {} "$app/" \;
  echo "copied: $(ls "$app" | tr '\n' ' ')"; exit 0
fi
secs=$3; steps=$HOME/$4; out=$prof/shots; mkdir -p "$out"; rm -f "$out"/*.png
export XDG_DATA_HOME=$prof/data XDG_CACHE_HOME=$prof/cache XDG_CONFIG_HOME=$prof/config XDG_STATE_HOME=$prof/state XDG_RUNTIME_DIR=/run/user/$(id -u)
mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"; unset TMUX TMUX_PANE
start=$(date +%s); log=$prof/start.log; id=2147483700
# As in Game Mode: Steam's "reaper" starts the game and stays until all of it is gone, so a game that restarts itself keeps
# its screen. With the game as gamescope's own child, the screen goes away with the first of the two.
SteamDeck=1 timeout -k 5 "$secs" gamescope --backend headless --steam -w 1280 -h 800 -W 1280 -H 800 -r 60 -- \
  "$HOME/.local/share/Steam/ubuntu12_32/reaper" SteamLaunch AppId=$id -- env SDL_AUDIODRIVER=dummy "$prof/game/launch.sh" >"$log" 2>&1 &
job=$!
way() { grep -aoE "gamescope-[0-9]+" "$log" | tail -1; }
screen() { grep -aoE "Xwayland on :[0-9]+" "$log" | tail -1 | grep -oE ":[0-9]+"; }
say() { echo "$(( $(date +%s) - start )) s  $*"; }
# Steam tells its screen which game to show. Without Steam that is up to us, or nothing is drawn, no picture can be taken and
# no key arrives.
focus() { DISPLAY=$(screen) xprop -root -f GAMESCOPECTRL_BASELAYER_APPID 32c -set GAMESCOPECTRL_BASELAYER_APPID $id 2>/dev/null; }
folder() { ls -d "$app"/updates*/ | tail -1; }
while read -r -u 7 step a rest; do
  kill -0 $job 2>/dev/null || { say "the game is closed"; break; }
  case $step in
    wait) sleep "$a";;
    shot) focus; sleep .4; GAMESCOPE_WAYLAND_DISPLAY=$(way) timeout 10 gamescopectl screenshot "$out/$a.png" >/dev/null 2>&1; sleep 2
      say "picture $a: $([ -s "$out/$a.png" ] && echo ok || echo MISSING)";;
    key) focus; sleep .4; for k in $a $rest; do DISPLAY=$(screen) xdotool key --clearmodifiers "$k"; sleep .35; done; say "keys $a $rest";;
    hold) focus; sleep .4; DISPLAY=$(screen) xdotool keydown "$a"; sleep "${rest:-2}"; DISPLAY=$(screen) xdotool keyup "$a"; say "held $a ${rest:-2} s";;
    until) got=NO; for ((i = 0; i < a; i++)); do kill -0 $job 2>/dev/null || break; compgen -G "$(folder)$rest" >/dev/null && { got=yes; break; }; sleep 1; done; say "$rest: $got";;
    note) say "$(ls -l "$(folder)" | awk 'NR>1{print $5, substr($9, length($9) - 11)}' | tr '\n' '|') $(cat "$app/draw_thread.json" 2>/dev/null)";;
  esac
done 7<"$steps"
kill -TERM $job 2>/dev/null; wait $job; echo "exit=$? after $(( $(date +%s) - start )) s"
for f in active previous; do echo "$f: $(grep -aoE '\\"version\\":\\"[0-9.]+' "$(folder)$f.json" 2>/dev/null | grep -oE '[0-9.]+$')"; done
grep -haE 'DECK_GRAPHICS|SCRIPT ERROR|Unhandled' "$app"/logs/*.log | cut -c1-240 | sort | uniq -c
