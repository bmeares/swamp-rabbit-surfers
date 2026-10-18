#!/usr/bin/env bash
# Run the native fixture over SSH without touching the player's user data.
# Stage build_perf_pack.py's release artifacts in ~/srs-perf-20261017/packs/.
# Usage: tools/pop_bench.sh LABEL QUALITY [fixture args...]
set -euo pipefail
label=${1:?label}; quality=${2:?quality}; shift 2
[[ $label =~ ^[a-zA-Z0-9_-]+$ ]] || exit 2
remote=${SRS_PERF_HOST:-bmeares@pop-os}
pack=${SRS_PERF_PACK:-baseline}
[[ $pack =~ ^[a-zA-Z0-9_-]+$ ]] || exit 2
render_thread=${SRS_PERF_THREAD:-safe}
[[ $render_thread == safe || $render_thread == separate ]] || exit 2
out="build/b65-review/$label"
mkdir -p "$out"
ssh "$remote" bash -s -- "$label" "$quality" "$pack" "$render_thread" "$@" > "$out/stdout.log" 2>&1 <<'REMOTE'
set -euo pipefail
label=$1; quality=$2; pack=$3; render_thread=$4; shift 4
base=$HOME/srs-perf-20261017
mkdir /tmp/srs-pop-run.lock || { echo 'Another benchmark owns the GPU'; exit 1; }
trap 'rmdir /tmp/srs-pop-run.lock' EXIT
if pgrep -f '[G]odot|[s]wamp_rabbit_surfers|[/]srs-perf-20261017/(godot|packs/)' >/dev/null; then
    echo 'An active game or editor exists; leaving it alone'; exit 1
fi
export DISPLAY=:1 XDG_RUNTIME_DIR=/run/user/1000
export XDG_DATA_HOME="$base/runs/$label/xdg" XDG_CACHE_HOME="$base/runs/$label/cache"
export SRS_PERF=1
mkdir -p "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
renderer=mobile
[[ $quality == Ultra ]] && renderer=forward_plus
echo "BENCH_HOST $(hostname) $(date --iso-8601=seconds)"
nvidia-smi --query-gpu=name,driver_version,utilization.gpu,temperature.gpu,power.draw --format=csv,noheader
set +e
timeout --signal=TERM --kill-after=10 420 "$base/packs/$pack/profile" --display-driver x11 --rendering-method "$renderer" --render-thread "$render_thread" --audio-driver Dummy -- --gpu-profile --quality="$quality" --width=2560 --height=1080 --output="$base/runs/$label/report.json" "$@"
status=$?
set -e
if [[ $status == 137 ]]; then
    python3 -c 'import json,sys; assert json.load(open(sys.argv[1])).get("complete") is True' "$base/runs/$label/report.json"
    echo 'BENCH completed; immediate game Quit (SIGKILL)'
elif [[ $status != 0 ]]; then
    exit "$status"
fi
cp "$XDG_DATA_HOME/godot/app_userdata/Swamp Rabbit Surfers/logs/perf.log" "$base/runs/$label/perf.log"
REMOTE
scp -q "$remote:srs-perf-20261017/runs/$label/report.json" "$out/"
scp -q "$remote:srs-perf-20261017/runs/$label/perf.log" "$out/"
scp -q "$remote:srs-perf-20261017/runs/$label/idle.png" "$out/" || true
scp -q "$remote:srs-perf-20261017/runs/$label/main_street.png" "$out/" || true
python3 - "$out/report.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
print(d['header'])
for name,v in d['phases'].items():
    print(name, {k:round(v[k],2) for k in ['fps','p50_ms','p95_ms','p99_ms','max_ms','over_33_ms','over_100_ms','process_mean_ms','physics_mean_ms','gpu_mean_ms','render_cpu_mean_ms']})
PY
