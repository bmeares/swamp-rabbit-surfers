#!/bin/bash
# usage: rog_story_bench.sh <build dir> <outdir> [secs]  -- the cost of the story layer: ?bench=1 without and with `&story=1` (story.update on the bench route + its markers), display-capped, GPU Chromium on rog.
# Takes the rog lock (mkdir /tmp/srs-rog.lock; waits up to 40 min), own dir + port :8091 (does not touch ~/b3web/three), copies the json back, releases the lock.
ROOT=$(cd "$(dirname "$0")/../.." && pwd); SRC=${1:?build dir}; OUT=${2:?out dir}; SECS=${3:-90}; mkdir -p "$OUT"
for i in $(seq 1 240); do ssh -o ConnectTimeout=10 bmeares@rog "mkdir /tmp/srs-rog.lock 2>/dev/null" </dev/null && break; [ $i = 240 ] && { echo "rog lock never freed"; exit 3; }; sleep 10; done
trap 'ssh bmeares@rog "rmdir /tmp/srs-rog.lock" </dev/null' EXIT
rsync -a --delete "$SRC/" bmeares@rog:b3web/story_three/
scp -q "$ROOT/web3/tools/cdp_bench.mjs" bmeares@rog:b3web/cdp.mjs
ssh bmeares@rog "ss -ltn | grep -q ':8091 ' || (cd ~/b3web/story_three && setsid nohup python3 -m http.server 8091 </dev/null >/dev/null 2>&1 &)" </dev/null; sleep 1
ssh bmeares@rog "export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus; pkill -f 'user-data-dir=/tmp/cd[p]'; sleep 1; cd ~/b3web; rm -rf story_bench; mkdir story_bench
node cdp.mjs 'http://localhost:8091/index.html?bench=1&secs=$SECS' story_bench/off bench $((SECS + 90)) </dev/null > story_bench/off.out 2>&1; pkill -f 'user-data-dir=/tmp/cd[p]'; sleep 2
node cdp.mjs 'http://localhost:8091/index.html?bench=1&story=1&secs=$SECS' story_bench/on bench $((SECS + 90)) </dev/null > story_bench/on.out 2>&1; pkill -f 'user-data-dir=/tmp/cd[p]'" </dev/null
scp -q "bmeares@rog:b3web/story_bench/*" "$OUT/"; ls "$OUT"
