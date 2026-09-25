#!/bin/sh
# Co-op: tools/check_multiplayer.sh (dedicated server + client) still passes, then a listen host and two
# headless clients (game/net/net_check.gd): join by code, time sync < 1 s, a client's bike ride visible on the
# host, a quick phrase reaches host + other client, the Fall for Greenville banner and the host's weather replicate. Restores user://.
# Run: tools/check_net.sh
cd "$(dirname "$0")/.." || exit 1
sh tools/check_multiplayer.sh | tail -2 | grep -q PASS || { echo "FAIL check_multiplayer.sh"; exit 1; }
echo "check_multiplayer: PASS"
U="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Swamp Rabbit Surfers"  # check_all.sh: one XDG_DATA_HOME per suite run
L=$(mktemp -d)
for f in save.json calendar.json events_shared.json; do [ -f "$U/$f" ] && cp "$U/$f" "$L/$f.bak"; done
rm -f "$U/save.json"
cd game || exit 1
for r in host c1 c2; do
	timeout 400 godot --headless --path . -s res://net/net_check.gd -- --role=$r --dir=$L > $L/$r.log 2>&1 &
done
wait
cd ..
for f in save.json calendar.json events_shared.json; do [ -f "$L/$f.bak" ] && cp "$L/$f.bak" "$U/$f"; done
grep -hE "^NET|SCRIPT ERROR" $L/host.log $L/c1.log $L/c2.log
n=$(grep -hc "^NET .* ok " $L/host.log $L/c1.log $L/c2.log | paste -sd+ | bc)
if grep -qE "^NET .* FAIL|SCRIPT ERROR" $L/*.log || [ "$n" -lt 20 ]; then echo "FAIL (ok lines: $n, logs in $L)"; exit 1; fi
echo "PASS (ok lines: $n)"
