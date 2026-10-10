# b48: online co-op through a room relay (2026-10-10)

Goal (Bennett): play co-op with friends on other networks. The host gets a short room code, friends type it in,
nobody touches their router. Must work on Linux/Deck, Windows, macOS and Android.
Progress rule (unchanged): the host's world and missions; guests keep the Rabbit Bucks, ears and friendship they
earn in their own saves (`main.gd` hello/set_save, untouched).

## Design

- **WebSocket relay, not a UDP relay.** The game wraps the relay in a `MultiplayerPeerExtension`
  (`game/net/relay_peer.gd`), so SceneMultiplayer, the RPCs, `MultiplayerSpawner` and the sync nodes run exactly as on
  LAN. The relay peer is the server (id 1) on the host, and it supports server relay like ENet does, so guests only
  ever talk to the host. Why WebSocket:
  - It is one outbound TLS connection on port 443 through the nginx we already run, so it passes home routers,
    carrier NAT on phones, and school or office firewalls.
  - Godot's `WebSocketPeer` with TLS works on every platform, Android included, with no new permissions (Android
    already has `internet`).
  - It needs no new UDP port on the box and no NAT punching.
  - The cost: unreliable packets ride TCP too, so a lost packet delays the ones after it. For 8 riders on a co-op
    trail game this is fine. The checks measure time sync under 0.05 s.
- **Relay** (`server/relay/relay.py`, Python asyncio + `websockets` 15). It is a dumb pipe. Rooms are 5 Crockford
  base-32 characters; codes are case-insensitive and O/I/L/U are folded. A room exists only while the host's socket
  is open. Binary frames are an `int32 peer` header plus the payload. The host addresses one guest, or all guests
  (0), or all but one (-n), so broadcasts leave the host's home connection only once. The full protocol is in the
  module docstring.
- **Version handshake, two layers:**
  1. **Relay check.** Before the guest builds its world, a `check` probe asks the relay whether the room exists,
     whether it runs the same `application/config/version`, and whether it has a free seat. A typo or an old build
     gets its answer in about a second, not after the 1-3 minute world build.
  2. **SceneMultiplayer auth** (`net.gd` `_auth*`). This covers LAN too. The guest sends `v:<version>`. The host
     answers `ok`, or answers `update:<host version>` and then drops the guest. It all happens before any RPC or
     spawn. A pre-b48 host has no handshake, so the guest times out after 30 s with the generic update message.
- **The join field accepts everything.** It takes a 5-character room code (online), a 6-character LAN code, or an
  IP address. The title Co-op panel is still built in `net.gd`: "Host an online room", the join field, a status
  line, and "Host on local network" as the fallback. `menus.gd _side_coop` only positions the panel.
- **Player-facing statuses** (US English; `tools/check_us_locale.py` PASS):
  - "Opening an online room...", then "Room ABCDE is open".
  - "Looking for room ABCDE...", then "Getting Greenville ready...", then "Joining room ABCDE...".
  - "No room ABCDE. Check the code with your friend; rooms close when the host leaves."
  - "Update to play together: the host has version X, you have Y."
  - "Room ABCDE is full (8 riders)."
  - "The host left, so the room closed." The guest lands on the title with the Co-op panel open on this message.
  - "Could not reach the online server. Check your internet connection."
  - The host losing its relay link mid-ride: "Lost the online room (internet connection?). You're riding solo now."
    The host keeps riding and its guests are removed.
  - In-game, top right: `Room code ABCDE   3 / 8 riders` for the host, `Room ABCDE   3 / 8 riders` for a guest.
- Relay URL: `wss://bmeares.com/greenville/relay/`. Override it with `--relay=ws://...` (user arg) or the
  `SRS_RELAY_URL` environment variable.
- No `project.godot` change, no new autoloads or input actions, and no `main.gd` change.

## Limits (relay.py constants)

| Limit | Value |
|---|---|
| Rooms | 200 at once ("busy") |
| Riders per room | 8, host included ("full") |
| Connections per IP | 24 |
| Host/join/check attempts per IP | 30 a minute ("rate"); slows down room-code guessing |
| Hello | must arrive within 10 s |
| Packet size | 1 MiB max |
| Per-connection input | 512 KB/s sustained, 4 MB burst, 600 packets/s. Above that the relay stops reading, so TCP backpressure slows the sender; nothing is dropped |
| Slow receiver | more than 16 MB queued gets disconnected |
| Idle | a room with guests but no packets for 10 min closes ("idle"); a room nobody joins closes after 2 h; any room closes after 12 h |
| Pings | every 20 s, 120 s timeout. A game blocked by a long world-build frame keeps its link |

## Files

- `server/relay/relay.py`: the relay.
- `server/relay/test_relay.py`: protocol test. With no URL it starts its own relay.
- `server/relay/srs-relay.service`: the systemd --user unit.
- `game/net/relay_peer.gd` (new); `game/net/net.gd` (online host/join, handshake, statuses, title panel, info line);
  `game/net/net_check.gd` (`--relay=` mode, host-left and old-build roles).
- `game/web/nginx-relay.conf` (new); `game/web/nginx-greenville.conf` (mirrors the live include).
- `tools/install_relay.sh`: install or update the service and nginx.
- `tools/check_online.sh`: end-to-end check.

## Deploy (done 2026-10-10, live)

```
tools/install_relay.sh            # relay.py -> ~/.local/lib/srs-relay/, user unit srs-relay (linger on), nginx include + reload
tools/install_relay.sh --no-nginx # relay only
```

The live relay runs a copy of `relay.py`, so edits in the checkout do nothing until you reinstall. nginx:
`/etc/nginx/greenville.relay.conf` is included from `/etc/nginx/greenville.locations.conf`; the backup is
`greenville.locations.conf.before-relay`. The relay listens on 127.0.0.1:8770 only and trusts `X-Real-IP` only from
loopback. It needs the `websockets` package in bmeares's user site-packages (installed).

## Monitor

```
curl -s https://bmeares.com/greenville/relay/health   # ok rooms= riders= conns= made= joins= rejects= mb= up=
systemctl --user status srs-relay
journalctl --user -u srs-relay -f                     # one line per room open/close and per rider joining/leaving
```

## Checks

- `python3 server/relay/test_relay.py [url]`: routing, broadcast and exclude, check, no_room, version, proto,
  full, guest leaving, host_left, health.
- `tools/check_online.sh [url]` runs a host, 2 clients and an "old build" (version 0.0.1) through the relay. It
  checks: room code join, riders replicate (bike ride seen), time sync, weather and festival banner, chat phrase,
  trishaw passenger, version refused, host quits so both guests land on the title saying "The host left".
  `tools/check_online.sh --lan` runs the same over ENet and tests the auth handshake.
- `tools/check_net.sh` (LAN, plus the dedicated server) still passes.

## Open

- Real off-network test with a friend: the Mac Mini test used the public URL, but from the same home network.
- Web build: `_attach_title` still skips the panel on web. A WebSocket peer would work in browsers if the web tier
  ever wants co-op.
- No in-game "Leave room" button. Closing the game ends the session. Quit to title does not close the peer; that
  was already true on LAN and is still unchanged. A pause-menu "Leave co-op" would be a menus.gd/main.gd change
  for agent E.
