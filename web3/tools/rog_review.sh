#!/bin/bash
# usage: rog_review.sh <build dir> <spots.json> <out dir> [only]  -- rsync build to rog:b3web/review, serve :8085, run rog_review.mjs, copy shots back
ROOT=$(cd "$(dirname "$0")/../.." && pwd); B=$1; SP=$2; OUT=$3; ONLY=$4; mkdir -p "$OUT"
rsync -a --delete "$B/" bmeares@rog:b3web/review/ && scp -q "$ROOT/web3/tools/rog_review.mjs" "$SP" bmeares@rog:b3web/
ssh bmeares@rog "ss -ltn | grep -q ':8085 ' || (cd ~/b3web/review && setsid nohup python3 -m http.server 8085 </dev/null >/dev/null 2>&1 &)" </dev/null; sleep 1
ssh bmeares@rog "cd ~/b3web && rm -rf rev_out && WARM=\${WARM:-8000} timeout 900 node rog_review.mjs http://localhost:8085 rev_out $(basename $SP) '$ONLY'" </dev/null
scp -q "bmeares@rog:b3web/rev_out/*" "$OUT/"
