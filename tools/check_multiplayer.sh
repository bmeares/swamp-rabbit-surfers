#!/bin/sh
# Starts a dedicated server and a headless client; passes if the client sees 2 peers + its own
# replicated player and both processes exit 0.
cd "$(dirname "$0")/../game" || exit 1
L=$(mktemp -d)
timeout 150 godot --headless -- --server --check > $L/server.log 2>&1 & S=$!
sleep 2
timeout 150 godot --headless -- --join 127.0.0.1 --check > $L/client.log 2>&1; C=$?
wait $S; SV=$?
grep -hE "SERVER|CLIENT|ERROR|SCRIPT" $L/server.log $L/client.log
echo "server_exit=$SV client_exit=$C"
[ $SV -eq 0 ] && [ $C -eq 0 ] && grep -q "CLIENT peers=2" $L/client.log && echo PASS || { echo FAIL; exit 1; }
