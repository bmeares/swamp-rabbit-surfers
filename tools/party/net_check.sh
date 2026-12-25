#!/bin/bash
# Party online: a relay on this computer, a host and a guest without pictures. About 40 s. Usage: net_check.sh [game id] [--from-title: the guest starts at "Join a friend"] ; GODOT=engine
R=$(cd "$(dirname "$0")/../.." && pwd); G=${GODOT:-$R/build/round-2026-12-24/engine/godot}; D=$(mktemp -d); port=$((20000 + RANDOM % 20000))
python3 "$R/server/relay/relay.py" --port $port >"$D/relay" 2>&1 & relay=$!; trap 'kill $relay 2>/dev/null; rm -rf "$D"' EXIT; sleep .7
for role in host guest; do env -u TMUX -u TMUX_PANE XDG_DATA_HOME="$D/$role" timeout 150 "$G" --headless --path "$R/game" -s "$R/tools/party/net_check.gd" -- --role=$role --dir="$D" --game="${1:-}" ${2:-} --no-opening --fakepads --relay=ws://127.0.0.1:$port/ >"$D/$role.log" 2>&1 & p="$p $!"; done
wait -n $p || kill $p 2>/dev/null; wait $p; grep -ahE "NETCHECK|SCRIPT ERROR|  at:" "$D"/{host,guest}.log | cut -c1-260 | head -${LINES_MAX:-80}
[ "$(grep -ahc DONE "$D/host.log")$(grep -ahc DONE "$D/guest.log")" = 11 ] && ! grep -aqE "NETCHECK.*FAIL|SCRIPT ERROR.*games" "$D"/*.log && echo "party online: PASS" || { echo "party online: FAIL"; exit 1; }
