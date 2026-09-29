#!/usr/bin/env bash
# Run one Mac Godot profile with an empty user:// directory and restore the
# player's existing saves/settings afterwards. Hold /tmp/srs-mac.lock outside
# this script and invoke from a quiet machine.
set -euo pipefail

if [[ $(uname -s) != Darwin || $# -eq 0 ]]; then
  echo 'usage (macOS): tools/mac_isolated_run.sh GODOT_COMMAND [ARGS...]' >&2
  exit 64
fi

max_load=${SRS_MAX_LOAD:-1.0}
min_idle=${SRS_MIN_IDLE:-0}
load1=$(sysctl -n vm.loadavg | awk '{print $2}')
idle=$(top -l 1 -n 0 | awk -F', ' '/CPU usage:/{gsub(/% idle/, "", $3); print $3+0}')
active=$(pgrep -x Godot | tr '\n' ',' || true)
echo "MAC_PROFILE_PREFLIGHT load1=$load1 idle_pct=$idle active_godot=$active max_load=$max_load min_idle=$min_idle"
if [[ -n $active ]] || ! awk "BEGIN{exit !($load1 <= $max_load && $idle >= $min_idle)}"; then
  exit 77
fi

userdata_root="$HOME/Library/Application Support/Godot/app_userdata"
userdata="$userdata_root/Swamp Rabbit Surfers"
backup_root=$(mktemp -d "$userdata_root/.srs-profile-XXXXXXXX")
had_original=0
if [[ -d $userdata ]]; then
  had_original=1
  echo "MAC_PROFILE_PRECACHE build_files=$(find "$userdata/cache/build" -type f 2>/dev/null | wc -l | tr -d ' ') tile_files=$(find "$userdata/cache/tiles" -type f 2>/dev/null | wc -l | tr -d ' ')"
  mv "$userdata" "$backup_root/original"
else
  echo 'MAC_PROFILE_PRECACHE build_files=0 tile_files=0 original_user_dir_absent=1'
fi
echo "MAC_PROFILE_USERDIR_EMPTY path=$userdata backup=$backup_root"

restore() {
  local status=$?
  trap - EXIT INT TERM
  if [[ -d $userdata ]]; then
    mv "$userdata" "$backup_root/run_user_data"
  fi
  if [[ $had_original -eq 1 ]]; then
    mv "$backup_root/original" "$userdata"
  fi
  echo "MAC_PROFILE_RESTORED status=$status original=$had_original run_user_data=$backup_root/run_user_data"
  exit "$status"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

"$@"
