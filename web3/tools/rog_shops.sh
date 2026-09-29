#!/bin/bash
# usage: rog_shops.sh <build dir> <outdir>   -- takes the rog lock (mkdir /tmp/srs-rog.lock; waits up to 40 min), serves the build from its own dir on :8091, runs tools/shops_rog.mjs
# with GPU Chromium (Cafe stand + card, BCycle station + rental, museum visit, food truck, storefront signs day / dusk), copies the pngs back, releases the lock.
ROOT=$(cd "$(dirname "$0")/../.." && pwd); SRC=${1:?build dir}; OUT=${2:?out dir}; mkdir -p "$OUT"
for i in $(seq 1 240); do ssh -o ConnectTimeout=10 bmeares@rog "mkdir /tmp/srs-rog.lock 2>/dev/null" </dev/null && break; [ $i = 240 ] && { echo "rog lock never freed"; exit 3; }; sleep 10; done
trap 'ssh bmeares@rog "rmdir /tmp/srs-rog.lock" </dev/null' EXIT
rsync -a --delete "$SRC/" bmeares@rog:b3web/shops_three/
scp -q "$ROOT/web3/tools/shops_rog.mjs" bmeares@rog:b3web/shops_rog.mjs
ssh bmeares@rog "ss -ltn | grep -q ':8093 ' || (cd ~/b3web/shops_three && setsid nohup python3 -m http.server 8093 </dev/null >/dev/null 2>&1 &)" </dev/null; sleep 1
ssh bmeares@rog "export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus; pkill -f 'user-data-dir=/tmp/cdp-shop[s]' ; rm -rf ~/b3web/shops_res; cd ~/b3web && timeout 900 node shops_rog.mjs 'http://localhost:8093/index.html?shot=1&notitle=1&at=126,-400,0&mode=walk&hour=11' shops_res" </dev/null
scp -q "bmeares@rog:b3web/shops_res/*" "$OUT/"; ls "$OUT"
