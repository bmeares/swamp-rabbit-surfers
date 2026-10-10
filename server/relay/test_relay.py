#!/usr/bin/env python3
"""Protocol test for relay.py: python3 server/relay/test_relay.py [ws://127.0.0.1:PORT/]
Without a URL it starts its own relay on a free port. Prints PASS or the first failure."""
import asyncio
import json
import os
import socket
import struct
import subprocess
import sys
import urllib.request

from websockets.asyncio.client import connect

HERE = os.path.dirname(os.path.abspath(__file__))


async def ctl(ws):
    while True:
        m = await asyncio.wait_for(ws.recv(), 5)
        if isinstance(m, str):
            return json.loads(m)


async def binary(ws):
    while True:
        m = await asyncio.wait_for(ws.recv(), 5)
        if not isinstance(m, str):
            return struct.unpack_from("<i", m)[0], m[4:]


async def hello(url, **h):
    ws = await connect(url, max_size=1 << 20)
    await ws.send(json.dumps({"proto": 1, "game": "9.9.9", **h}))
    return ws


async def run(url):
    host = await hello(url, op="host")
    r = await ctl(host)
    assert r["op"] == "room" and len(r["code"]) == 5, r
    code = r["code"]
    g1 = await hello(url, op="join", code=code.lower())
    j1 = await ctl(g1)
    assert j1["op"] == "joined" and j1["id"] >= 2, j1
    assert (await ctl(host)) == {"op": "peer", "id": j1["id"]}
    g2 = await hello(url, op="join", code=code)
    j2 = await ctl(g2)
    await ctl(host)
    # host -> one guest, -> all, -> all but g1; guests -> host carry their id
    await host.send(struct.pack("<i", j1["id"]) + b"\x00\x02one")
    assert await binary(g1) == (1, b"\x00\x02one")
    await host.send(struct.pack("<i", 0) + b"all")
    assert await binary(g1) == (1, b"all") and await binary(g2) == (1, b"all")
    await host.send(struct.pack("<i", -j1["id"]) + b"not1")
    assert await binary(g2) == (1, b"not1")
    await g2.send(struct.pack("<i", 1) + b"hi")
    assert await binary(host) == (j2["id"], b"hi")
    # check / errors
    c = await hello(url, op="check", code=code)
    assert (await ctl(c))["op"] == "ok"
    for h, why in [({"op": "join", "code": "ZZZZZ"}, "no_room"), ({"op": "join", "code": code, "game": "1.0.0"}, "version"),
                   ({"op": "join", "code": code, "proto": 99}, "proto")]:
        w = await hello(url, **h)
        e = await ctl(w)
        assert e["op"] == "error" and e["why"] == why, (h, e)
        if why == "version":
            assert e["host"] == "9.9.9", e
    gs = []
    for _ in range(5):
        gs.append(await hello(url, op="join", code=code))
        assert (await ctl(gs[-1]))["op"] == "joined"
    w = await hello(url, op="join", code=code)
    assert (await ctl(w)) ["why"] == "full"
    # a guest leaves: host hears; host leaves: guests hear host_left
    await g1.close()
    while True:
        m = await ctl(host)
        if m["op"] == "gone":
            assert m["id"] == j1["id"], m
            break
    await host.close()
    assert (await ctl(g2))["op"] == "host_left"
    w = await hello(url, op="join", code=code)
    assert (await ctl(w))["why"] == "no_room"
    hurl = url.replace("ws://", "http://").replace("wss://", "https://").rstrip("/") + "/health"
    body = urllib.request.urlopen(hurl, timeout=5).read().decode()
    assert body.startswith("ok rooms="), body
    print("health:", body.strip())


def main():
    url = sys.argv[1] if len(sys.argv) > 1 else ""
    proc = None
    if not url:
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
        s.close()
        proc = subprocess.Popen([sys.executable, os.path.join(HERE, "relay.py"), "--port", str(port)])
        url = "ws://127.0.0.1:%d/" % port
        import time
        time.sleep(1.0)
    try:
        asyncio.run(run(url))
        print("PASS relay protocol")
    finally:
        if proc:
            proc.terminate()


if __name__ == "__main__":
    main()
