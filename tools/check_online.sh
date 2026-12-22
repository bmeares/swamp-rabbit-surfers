#!/bin/sh
# b48 online co-op (docs/CHECKPOINT-b48-online.md): the relay's protocol test, then a host + 2 clients joining by
# room code through the relay (game/net/net_check.gd --relay=...) plus an "old build" turned away with "Update to
# play together". Starts its own loopback relay unless a URL is given. To test the public relay:
#   tools/check_online.sh wss://swamprabbitsurfers.com/relay/
# --lan instead runs the LAN (ENet) path with the old-build role, which tests the version auth handshake.
cd "$(dirname "$0")/.." || exit 1
URL="$1"; R=""
case "$URL" in
	""|--lan|wss://swamprabbitsurfers.com/relay/|ws://127.0.0.1:*) ;;
	*) printf '%s\n' 'Use the public game relay or a loopback relay.' >&2; exit 2 ;;
esac
L=$(mktemp -d /tmp/srs-online.XXXXXX)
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
# b51: three guests (a room of four) unless GUESTS says otherwise
GUESTS=${GUESTS:-3}
ROLES="host"; k=1; while [ $k -le $GUESTS ]; do ROLES="$ROLES c$k"; k=$((k+1)); done
for r in $ROLES old; do
	XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) timeout 500 godot --headless --path . -s res://net/net_check.gd -- --role=$r --dir=$L $ARG --guests=$GUESTS --no-opening > $L/$r.log 2>&1 &
	P="$P $!"
done
for p in $P; do wait $p; done
cd ..
[ -n "$R" ] && kill $R
grep -hE "^NET|SCRIPT ERROR" $L/*.log
n=$(grep -hc "^NET .* ok " $L/*.log | paste -sd+ | bc)
MIN=$((16 + 6 * GUESTS))
if grep -qE "^NET .* FAIL|SCRIPT ERROR" $L/*.log || ! grep -q "done bad=0" $L/host.log || [ "$n" -lt $MIN ]; then echo "FAIL (ok lines: $n, logs in $L)"; exit 1; fi
echo "PASS (ok lines: $n, logs in $L)"
