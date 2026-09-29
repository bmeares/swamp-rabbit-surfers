#!/bin/bash
# usage: rog_events.sh <build dir> <out dir> [shots|perf|bench|both|all]   (env SCENES=comma list for the shots)   -- rsync the build to rog (~/b3web/events, port 8282), run the events shots and / or perf on the real GPU, copy the results back.
# YOU MUST HOLD THE LOCK:  until ssh rog mkdir /tmp/srs-rog.lock 2>/dev/null; do sleep 20; done  ...  ssh rog rmdir /tmp/srs-rog.lock
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SRC=${1:?build dir}; OUT=${2:?out dir}; WHAT=${3:-both}; mkdir -p "$OUT"
ssh bmeares@rog "mkdir -p ~/b3web/events/tools ~/b3web/events/res" </dev/null
rsync -a --delete "$SRC/" bmeares@rog:b3web/events/site/
scp -q "$ROOT/web3/tools/cdp_bench.mjs" bmeares@rog:b3web/events/cdp.mjs
scp -q "$ROOT/web3/tools/cdp_gpu.mjs" "$ROOT/web3/tools/cdp_lib.mjs" "$ROOT/web3/tools/shots_events.mjs" "$ROOT/web3/tools/perf_events.mjs" bmeares@rog:b3web/events/tools/
ssh -n -f bmeares@rog "ss -ltn | grep -q ':8282 ' || (cd ~/b3web/events/site && setsid nohup python3 -m http.server 8282 >/dev/null 2>&1 </dev/null &)"; sleep 2
cat > /tmp/re_remote.sh <<'EOS'
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
pkill -f "user-data-dir=/tmp/cdp-e[v]"; sleep 1
cd ~/b3web/events; rm -rf res; mkdir -p res
if [ "$1" = shots ] || [ "$1" = both ] || [ "$1" = all ]; then timeout 900 node tools/shots_events.mjs http://localhost:8282/index.html res ${SCENES:-all} 1.5 gpu </dev/null > res/shots.log 2>&1; pkill -f "user-data-dir=/tmp/cdp-e[v]"; sleep 2; fi
if [ "$1" = perf ] || [ "$1" = both ] || [ "$1" = all ]; then timeout 900 node tools/perf_events.mjs http://localhost:8282/index.html res/perf.json 20 </dev/null > res/perf.log 2>&1; pkill -f "user-data-dir=/tmp/cdp-e[v]"; sleep 2
  timeout 900 node tools/perf_events.mjs http://localhost:8282/index.html res/perf_uncapped.json 20 uncap </dev/null > res/perf_uncapped.log 2>&1; pkill -f "user-data-dir=/tmp/cdp-e[v]"; fi
if [ "$1" = bench ] || [ "$1" = all ]; then
  node cdp.mjs "http://localhost:8282/index.html?bench=1&secs=120" res/bench_capped bench 420 </dev/null > res/bench_capped.out 2>&1; pkill -f "user-data-dir=/tmp/cd[p]"; sleep 2
  UNCAP=1 node cdp.mjs "http://localhost:8282/index.html?bench=1&secs=120" res/bench_uncapped bench 420 </dev/null > res/bench_uncapped.out 2>&1; pkill -f "user-data-dir=/tmp/cd[p]"; sleep 2
  UNCAP=1 node cdp.mjs "http://localhost:8282/index.html?bench=1&secs=120&noevents=1" res/bench_noevents_uncapped bench 420 </dev/null > res/bench_noevents.out 2>&1; pkill -f "user-data-dir=/tmp/cd[p]"
fi
echo done > res/DONE
EOS
scp -q /tmp/re_remote.sh bmeares@rog:b3web/events/re_remote.sh
ssh bmeares@rog "SCENES='$SCENES' bash ~/b3web/events/re_remote.sh $WHAT" </dev/null
scp -q "bmeares@rog:b3web/events/res/*" "$OUT/"
ls "$OUT"
