#!/bin/bash
# usage: rog_bench_traffic.sh <build dir> <out dir>
# rog GTX 970M bench of the vehicles: ?bench=1 capped + uncapped with traffic on, and uncapped with ?nocars=1 (buses / cabs / parked cars / signals but no ambient cars).
# Uses its own directory + port on rog (~/b3web/traffic, 8181). YOU MUST HOLD THE LOCK:  until ssh rog mkdir /tmp/srs-rog.lock 2>/dev/null; do sleep 20; done  ...  ssh rog rmdir /tmp/srs-rog.lock
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SRC=${1:?build dir}; OUT=${2:?out dir}; mkdir -p "$OUT"
ssh bmeares@rog "mkdir -p ~/b3web/traffic ~/b3web/res_tr" </dev/null
rsync -a --delete "$SRC/" bmeares@rog:b3web/traffic/site/
scp -q "$ROOT/web3/tools/cdp_bench.mjs" bmeares@rog:b3web/traffic/cdp.mjs
ssh bmeares@rog "ss -ltn | grep -q ':8181'" </dev/null || ssh -n -f bmeares@rog "cd ~/b3web/traffic/site && setsid nohup python3 -m http.server 8181 >/dev/null 2>&1 </dev/null &"   # -n -f: do not wait for the server (a plain backgrounded ssh hangs)
sleep 2
cat > /tmp/rbt_remote.sh <<'EOS'
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 1
cd ~/b3web/traffic; rm -rf res; mkdir -p res
node cdp.mjs "http://localhost:8181/index.html?bench=1&secs=120" res/traffic_capped bench 420 </dev/null > res/capped.out 2>&1
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 2
UNCAP=1 node cdp.mjs "http://localhost:8181/index.html?bench=1&secs=120" res/traffic_uncapped bench 420 </dev/null > res/uncapped.out 2>&1
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 2
UNCAP=1 node cdp.mjs "http://localhost:8181/index.html?bench=1&secs=120&nocars=1" res/nocars_uncapped bench 420 </dev/null > res/nocars.out 2>&1
pkill -f "user-data-dir=/tmp/cd[p]"
echo done > res/DONE
EOS
scp -q /tmp/rbt_remote.sh bmeares@rog:b3web/traffic/rb_remote.sh
ssh bmeares@rog "bash ~/b3web/traffic/rb_remote.sh" </dev/null
scp -q "bmeares@rog:b3web/traffic/res/*" "$OUT/"
ls "$OUT"
