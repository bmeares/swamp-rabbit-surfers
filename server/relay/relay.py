#!/usr/bin/env python3
"""Swamp Rabbit Surfers online co-op relay (b48, docs/CHECKPOINT-b48-online.md).

A WebSocket relay that forwards opaque Godot multiplayer packets between one host and up to 7 guests per room.
The game wraps it in a MultiplayerPeerExtension (game/net/relay_peer.gd), so RPCs, the spawner and sync run
unchanged; the host stays authoritative. nginx terminates TLS at wss://bmeares.com/greenville/relay/ and proxies here.

Protocol (PROTO 1). Text frames are JSON control messages, binary frames are game packets.
  client -> relay, first frame:  {"op": "host"|"join"|"check", "proto": 1, "game": "2.23.2", "code": "ABCDE" (join/check)}
  relay -> host:   {"op": "room", "code": "ABCDE", "max": 8}  |  {"op": "peer", "id": n}  |  {"op": "gone", "id": n}
  relay -> guest:  {"op": "joined", "id": n, "code": ...}  |  {"op": "host_left"}
  relay -> check:  {"op": "ok", "riders": n} then close
  relay -> any:    {"op": "error", "why": "no_room"|"version"|"proto"|"full"|"busy"|"rate"|"bad_hello"|"idle", "host": "<host game version>"}
  host -> relay:   {"op": "kick", "id": n}
  binary: int32 LE peer + payload. Host sends peer = target (0 all guests, -n all but n, n one guest); the guest
  receives peer = 1. A guest sends any peer (ignored); the host receives peer = the guest's id.
Plain HTTP GET /health (or /greenville/relay/health through nginx) returns a one-line status for monitoring.
"""
import argparse
import asyncio
import http
import json
import logging
import secrets
import struct
import time

from websockets.asyncio.server import serve
from websockets.datastructures import Headers
from websockets.exceptions import ConnectionClosed
from websockets.http11 import Response

PROTO = 1
ABC = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"  # Crockford base 32, as the LAN join codes
CODE_LEN = 5
MAX_ROOMS = 200
MAX_PER_ROOM = 8               # host + 7 guests, = Net.MAX_PLAYERS
MAX_CONN_PER_IP = 24
HELLOS_PER_MIN_PER_IP = 30     # host/join/check attempts: room-code guessing stays slow
HELLO_TIMEOUT = 10.0
IDLE_TIMEOUT = 600.0           # a room with guests but no game packets for 10 min closes (riders sync many times a second)
EMPTY_TIMEOUT = 2 * 3600.0     # a room nobody joins closes after 2 h (the host may wait a while for friends)
ROOM_MAX_AGE = 12 * 3600.0
MAX_MSG = 1 << 20              # one packet
RATE_BYTES = 512 * 1024        # per connection, sustained bytes/s in; over it the relay stops reading (TCP backpressure)
BURST_BYTES = 4 << 20
RATE_MSGS = 600                # per connection, sustained packets/s in
BURST_MSGS = 3000
MAX_QUEUED = 16 << 20          # bytes waiting for one slow receiver before it is dropped

log = logging.getLogger("relay")
rooms: dict = {}
ip_conns: dict = {}
ip_hellos: dict = {}
stats = {"rooms_made": 0, "joins": 0, "rejects": 0, "bytes": 0, "started": time.time()}


def norm_code(c: str) -> str:
    c = str(c).strip().upper().replace("-", "").replace(" ", "")
    return c.replace("O", "0").replace("I", "1").replace("L", "1").replace("U", "V")


class Bucket:
    def __init__(self, rate: float, burst: float):
        self.rate, self.burst, self.level, self.t = rate, burst, burst, time.monotonic()

    def take(self, n: float) -> float:
        """Spend n; returns how long to wait before reading more (0 when within budget)."""
        now = time.monotonic()
        self.level = min(self.burst, self.level + (now - self.t) * self.rate)
        self.t = now
        self.level -= n
        return 0.0 if self.level >= 0 else -self.level / self.rate


class Conn:
    def __init__(self, ws, ip: str):
        self.ws, self.ip = ws, ip
        self.q: asyncio.Queue = asyncio.Queue()
        self.queued = 0
        self.bytes_in = Bucket(RATE_BYTES, BURST_BYTES)
        self.msgs_in = Bucket(RATE_MSGS, BURST_MSGS)
        self.writer = asyncio.create_task(self._write())
        self.dead = False

    def send(self, data):
        if self.dead:
            return
        n = len(data)
        if self.queued + n > MAX_QUEUED:
            log.warning("drop slow receiver %s (%d bytes queued)", self.ip, self.queued)
            self.dead = True
            asyncio.create_task(self.ws.close(1013, "too slow"))
            return
        self.queued += n
        self.q.put_nowait(data)

    def ctl(self, **msg):
        self.send(json.dumps(msg))

    async def _write(self):
        try:
            while True:
                data = await self.q.get()
                if data is None:
                    break
                self.queued -= len(data)
                await self.ws.send(data)
        except (ConnectionClosed, asyncio.CancelledError):
            pass

    async def flush_close(self, code=1000, reason=""):
        """Send what is queued, then close."""
        self.dead = True
        self.q.put_nowait(None)  # the writer stops after the queued frames
        try:
            await asyncio.wait_for(asyncio.shield(self.writer), 2.0)
        except (asyncio.TimeoutError, asyncio.CancelledError):
            self.writer.cancel()
        try:
            await self.ws.close(code, reason)
        except Exception:
            pass


class Room:
    def __init__(self, code: str, host: Conn, game: str):
        self.code, self.host, self.game = code, host, game
        self.guests: dict = {}
        self.created = self.active = self.lonely = time.monotonic()


def new_code() -> str:
    while True:
        c = "".join(secrets.choice(ABC) for _ in range(CODE_LEN))
        if c not in rooms:
            return c


def client_ip(ws) -> str:
    ip = ws.remote_address[0] if ws.remote_address else "?"
    if ip in ("127.0.0.1", "::1"):  # behind nginx: trust its X-Real-IP only from loopback
        ip = ws.request.headers.get("X-Real-IP", ip)
    return ip


def hello_allowed(ip: str) -> bool:
    now = time.monotonic()
    t = [x for x in ip_hellos.get(ip, []) if now - x < 60.0]
    ok = len(t) < HELLOS_PER_MIN_PER_IP
    if ok:
        t.append(now)
    ip_hellos[ip] = t
    return ok


async def throttle(c: Conn, n: int):
    w = max(c.bytes_in.take(n), c.msgs_in.take(1))
    if w > 0:
        await asyncio.sleep(min(w, 5.0))


def health(connection, request):
    if request.path.rstrip("/").endswith("/health"):
        body = "ok rooms=%d riders=%d conns=%d made=%d joins=%d rejects=%d mb=%.1f up=%ds\n" % (
            len(rooms), sum(1 + len(r.guests) for r in rooms.values()), sum(ip_conns.values()), stats["rooms_made"],
            stats["joins"], stats["rejects"], stats["bytes"] / 1e6, time.time() - stats["started"])
        return Response(http.HTTPStatus.OK, "OK", Headers([("Content-Type", "text/plain"), ("Cache-Control", "no-store")]), body.encode())
    return None


async def handler(ws):
    ip = client_ip(ws)
    if ip_conns.get(ip, 0) >= MAX_CONN_PER_IP:
        await ws.close(1008, "too many connections")
        return
    ip_conns[ip] = ip_conns.get(ip, 0) + 1
    c = Conn(ws, ip)
    try:
        await session(c)
    except ConnectionClosed:
        pass
    except Exception:
        log.exception("session error %s", ip)
    finally:
        ip_conns[ip] -= 1
        if ip_conns[ip] <= 0:
            ip_conns.pop(ip, None)
        c.writer.cancel()


async def reject(c: Conn, why: str, **extra):
    stats["rejects"] += 1
    c.ctl(op="error", why=why, **extra)
    await c.flush_close(1000, why + (":" + extra["host"] if "host" in extra else ""))  # Godot may drop the frame; the reason survives


async def session(c: Conn):
    try:
        first = await asyncio.wait_for(c.ws.recv(), HELLO_TIMEOUT)
        hello = json.loads(first) if isinstance(first, str) else {}
        assert isinstance(hello, dict)
    except (asyncio.TimeoutError, ValueError, AssertionError):
        return await reject(c, "bad_hello")
    op, game = hello.get("op"), str(hello.get("game", ""))[:32]
    if not hello_allowed(c.ip):
        return await reject(c, "rate")
    if hello.get("proto") != PROTO:
        return await reject(c, "proto")
    if op == "host":
        return await run_host(c, game)
    if op in ("join", "check"):
        room = rooms.get(norm_code(hello.get("code", "")))
        if room is None:
            return await reject(c, "no_room")
        if room.game != game:
            return await reject(c, "version", host=room.game)
        if 1 + len(room.guests) >= MAX_PER_ROOM:
            return await reject(c, "full")
        if op == "check":
            c.ctl(op="ok", riders=1 + len(room.guests), host=room.game)
            return await c.flush_close(1000, "ok")
        return await run_guest(c, room)
    return await reject(c, "bad_hello")


async def run_host(c: Conn, game: str):
    if len(rooms) >= MAX_ROOMS:
        return await reject(c, "busy")
    room = Room(new_code(), c, game)
    rooms[room.code] = room
    stats["rooms_made"] += 1
    log.info("room %s open (%s, game %s, %d rooms)", room.code, c.ip, game, len(rooms))
    c.ctl(op="room", code=room.code, max=MAX_PER_ROOM)
    try:
        async for msg in c.ws:
            if isinstance(msg, str):
                try:
                    m = json.loads(msg)
                except ValueError:
                    continue
                if isinstance(m, dict) and m.get("op") == "kick" and m.get("id") in room.guests:
                    g = room.guests[m["id"]]
                    asyncio.create_task(g.flush_close(1000, "kicked"))
                continue
            if len(msg) < 4:
                continue
            await throttle(c, len(msg))
            room.active = time.monotonic()
            stats["bytes"] += len(msg)
            target = struct.unpack_from("<i", msg)[0]
            out = struct.pack("<i", 1) + msg[4:]
            if target > 0:
                g = room.guests.get(target)
                if g:
                    g.send(out)
            else:
                for gid, g in list(room.guests.items()):
                    if gid != -target:
                        g.send(out)
    finally:
        rooms.pop(room.code, None)
        log.info("room %s closed (%d guests)", room.code, len(room.guests))
        for g in list(room.guests.values()):
            g.ctl(op="host_left")
            asyncio.create_task(g.flush_close(1000, "host_left"))


async def run_guest(c: Conn, room: Room):
    gid = 0
    while gid < 2 or gid in room.guests:
        gid = secrets.randbelow(0x7FFFFFFF - 2) + 2
    room.guests[gid] = c
    room.active = time.monotonic()
    stats["joins"] += 1
    log.info("room %s +%d (%s, %d riders)", room.code, gid, c.ip, 1 + len(room.guests))
    c.ctl(op="joined", id=gid, code=room.code)
    room.host.ctl(op="peer", id=gid)
    head = struct.pack("<i", gid)
    try:
        async for msg in c.ws:
            if isinstance(msg, str) or len(msg) < 4:
                continue
            await throttle(c, len(msg))
            room.active = time.monotonic()
            stats["bytes"] += len(msg)
            room.host.send(head + msg[4:])
    finally:
        if room.guests.pop(gid, None) is not None and rooms.get(room.code) is room:
            room.host.ctl(op="gone", id=gid)
            if not room.guests:
                room.lonely = time.monotonic()
            log.info("room %s -%d (%d riders)", room.code, gid, 1 + len(room.guests))


async def janitor():
    while True:
        await asyncio.sleep(15)
        now = time.monotonic()
        for room in list(rooms.values()):
            quiet = now - room.active > IDLE_TIMEOUT if room.guests else now - room.lonely > EMPTY_TIMEOUT
            if quiet or now - room.created > ROOM_MAX_AGE:
                log.info("room %s idle/expired", room.code)
                room.host.ctl(op="error", why="idle")
                asyncio.create_task(room.host.flush_close(1000, "idle"))
        for ip in [k for k, v in ip_hellos.items() if not v or now - v[-1] > 120]:
            ip_hellos.pop(ip, None)


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8770)
    ap.add_argument("--idle", type=float, default=IDLE_TIMEOUT)
    a = ap.parse_args()
    globals()["IDLE_TIMEOUT"] = a.idle
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    logging.getLogger("websockets").setLevel(logging.WARNING)  # no line per connection; rooms are logged
    # Pings every 20 s; a game blocked for a long frame (world build, up to ~1 min on slow machines) still has 2 min.
    async with serve(handler, a.host, a.port, max_size=MAX_MSG, ping_interval=20, ping_timeout=120,
                     process_request=health, compression=None, max_queue=64):
        log.info("relay listening on %s:%d (proto %d)", a.host, a.port, PROTO)
        asyncio.create_task(janitor())
        await asyncio.Future()


if __name__ == "__main__":
    asyncio.run(main())
