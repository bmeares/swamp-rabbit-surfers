#!/bin/sh
# Starts a dedicated server and a headless client; passes if the client sees 2 peers + its own
# replicated player and both processes exit 0.
cd "$(dirname "$0")/../game" || exit 1
L=$(mktemp -d) || exit 1
GODOT=${GODOT:-godot}
limit=${MULTIPLAYER_CAP_S:-600}
unset SRS_ALLOW_DATA_WRITE
trap 'rm -rf "$L"' EXIT
XDG_DATA_HOME="$L/host" timeout "$limit" "$GODOT" --headless -- --server --check --safe-updates > "$L/server.log" 2>&1 & S=$!
trap 'kill "$S" 2>/dev/null; exit 1' INT TERM
while kill -0 "$S" 2>/dev/null && ! grep -q 'SERVER listening' "$L/server.log"; do sleep 0.2; done
C=1
if grep -q 'SERVER listening' "$L/server.log"; then
	XDG_DATA_HOME="$L/guest" timeout "$limit" "$GODOT" --headless -- --join 127.0.0.1 --check --safe-updates > "$L/client.log" 2>&1
	C=$?
	if [ "$C" -ne 0 ]; then kill "$S" 2>/dev/null; fi
fi
wait $S; SV=$?
grep -hE "SERVER|CLIENT|ERROR|SCRIPT" "$L"/*.log
echo "server_exit=$SV client_exit=$C"
[ "$SV" -eq 0 ] && [ "$C" -eq 0 ] && grep -q "CLIENT peers=2 own_player_spawned=true" "$L/client.log" &&
	! grep -q 'SCRIPT ERROR:' "$L"/*.log && echo PASS || { echo FAIL; exit 1; }
