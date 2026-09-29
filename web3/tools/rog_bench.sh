#!/bin/bash
# usage: rog_bench.sh <srcdir> <outdir> ; deploys build to rog, runs ?bench=1 capped + uncapped in Chromium 153 (GPU), copies json back
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SRC=${1:-$ROOT/build/b3-web-three}; OUT=${2:-$ROOT/build/web-compare}
rsync -a --delete "$SRC/" bmeares@rog:b3web/three/
scp -q "$ROOT/web3/tools/cdp_bench.mjs" bmeares@rog:b3web/cdp.mjs
ssh bmeares@rog "ss -ltn | grep -q ':8080 ' || (cd ~/b3web/three && setsid nohup python3 -m http.server 8080 </dev/null >/dev/null 2>&1 &)" </dev/null; sleep 1
cat > /tmp/rb_remote.sh <<'EOS'
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 1
cd ~/b3web; mkdir -p res3; rm -f res3/*
node cdp.mjs "http://localhost:8080/index.html?bench=1&secs=120" res3/three_capped bench 420 </dev/null > res3/capped.out 2>&1
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 2
UNCAP=1 node cdp.mjs "http://localhost:8080/index.html?bench=1&secs=120" res3/three_uncapped bench 420 </dev/null > res3/uncapped.out 2>&1
pkill -f "user-data-dir=/tmp/cd[p]"
echo done > res3/DONE
EOS
scp -q /tmp/rb_remote.sh bmeares@rog:b3web/rb_remote.sh
ssh bmeares@rog "bash ~/b3web/rb_remote.sh" </dev/null
scp -q "bmeares@rog:b3web/res3/*" "$OUT/"
ls $OUT | grep three_
