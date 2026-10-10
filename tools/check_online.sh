#!/bin/sh
# b48 online co-op (docs/CHECKPOINT-b48-online.md): the relay's protocol test, then a host + 2 clients joining by
# room code through the relay (game/net/net_check.gd --relay=...) plus an "old build" turned away with "Update to
# play together". Starts its own relay on a free local port unless a URL is given; the public path is
#   tools/check_online.sh wss://bmeares.com/greenville/relay/
# --lan instead runs the LAN (ENet) path with the old-build role, which tests the version auth handshake.
cd "$(dirname "$0")/.." || exit 1
L=$(mktemp -d /tmp/srs-online.XXXXXX)
URL="$1"; R=""
if [ "$URL" = "--lan" ]; then
	URL=""; LAN=1
elif [ -z "$URL" ]; then
	PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
	python3 server/relay/relay.py --port "$PORT" > $L/relay.log 2>&1 & R=$!
	sleep 1
	URL="ws://127.0.0.1:$PORT/"
fi
if [ -z "$LAN" ]; then
	timeout 60 python3 server/relay/test_relay.py "$URL" > $L/proto.log 2>&1 && echo "relay protocol: PASS" || { echo "FAIL relay protocol"; cat $L/proto.log; [ -n "$R" ] && kill $R; exit 1; }
	ARG="--relay=$URL"
else
	ARG=""
fi
cd game || exit 1
P=""
for r in host c1 c2 old; do
	XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) timeout 500 godot --headless --path . -s res://net/net_check.gd -- --role=$r --dir=$L $ARG > $L/$r.log 2>&1 &
	P="$P $!"
done
for p in $P; do wait $p; done
cd ..
[ -n "$R" ] && kill $R
grep -hE "^NET|SCRIPT ERROR" $L/host.log $L/c1.log $L/c2.log $L/old.log
n=$(grep -hc "^NET .* ok " $L/host.log $L/c1.log $L/c2.log $L/old.log | paste -sd+ | bc)
if grep -qE "^NET .* FAIL|SCRIPT ERROR" $L/*.log || [ "$n" -lt 22 ]; then echo "FAIL (ok lines: $n, logs in $L)"; exit 1; fi
echo "PASS (ok lines: $n, logs in $L)"
