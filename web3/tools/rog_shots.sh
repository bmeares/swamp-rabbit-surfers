#!/bin/bash
# usage: rog_shots.sh <outdir> [only-substring]   -- rsync build to rog, serve on 8080, shoot the spot list with GPU Chromium, copy back
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$1; ONLY=$2; mkdir -p "$OUT"
rsync -a --delete "${SRC:-$ROOT/build/b3-web-three}/" bmeares@rog:b3web/three/
scp -q "$ROOT/web3/tools/cdp_bench.mjs" bmeares@rog:b3web/cdp.mjs
ssh bmeares@rog "ss -ltn | grep -q ':8080 ' || (cd ~/b3web/three && setsid nohup python3 -m http.server 8080 </dev/null >/dev/null 2>&1 &)" </dev/null; sleep 1
SPOTS="01_start_liberty:hour=12
02_falls_pool:at=6,109,-11.7&hour=12
03_falls_upper:at=0,80,0&hour=12
04_main_st_a:at=140,-495,180&hour=12
05_main_st_b:at=111,-360,180&hour=12
06_riverplace:at=-125,-124,90&hour=12
07_s_main_underpass:at=-38,-27,0&hour=12
08_auro_bridge:at=-1034,-645,90&hour=12
09_resid_a:at=900,900,135&hour=12
10_resid_b:at=1000,1000,135&hour=12
11_intersection:at=-40,-560,180&hour=12
12_park_cleveland:at=-40,-1150,0&hour=12
13_srt:at=-300,-337,250&hour=12"
SPOTS="${SPOTS_OVERRIDE:-$SPOTS}"; echo "$SPOTS" > /tmp/spots.txt; scp -q /tmp/spots.txt "$ROOT/web3/tools/rog_remote.sh" bmeares@rog:b3web/
ssh bmeares@rog "bash ~/b3web/rog_remote.sh '$ONLY'" </dev/null
scp -q "bmeares@rog:b3web/res2/*" "$OUT/"
