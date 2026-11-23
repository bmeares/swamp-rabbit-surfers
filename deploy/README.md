# swamprabbitsurfers.com on hsna

Public site: https://swamprabbitsurfers.com/; optional Godot game: /play/.
The www hostname and HTTP redirect to the canonical HTTPS domain. Three.js /v2/ redirects to /play/.

SSH: `ssh bmeares@hsna` over Tailscale. NGINX configurations are in
`/etc/nginx/sites-available/swamprabbitsurfers-{http,https}.conf`, with symlinks in sites-enabled.
The checked-in files beside this document are their sources. Other virtual hosts are independent.

The site, active update artifacts, original signed compatibility channels and relay live beneath
`/srv/swamp-rabbit-surfers/` on hsna. Only artifacts referenced by stable*.json are copied;
the 125 GB historical release archive remains at `/mnt/data_pool/greenville/update` on the build host.
Do not delete that archive as part of deployment. macOS/Linux identical content packs are hard-linked remotely.
The private update signing key stays on the build host, outside the web root.

## Publishing

After building and running `tools/publish_updates.py`, run:

```bash
python3 tools/deploy_hsna.py
```

To include a fresh browser build from current game source:

```bash
bash game/web/export_web.sh
python3 tools/deploy_hsna.py --web-build build/current-web-godot
```

The web staging default preserves the full world, current gameplay and music, with WebGL texture
caps and the heightmap terrain fallback. The old inner-city crop is only used when build_stage.py
runs without --full-content. Native Vulkan effects and direct ENet/UDP are browser limitations;
online rooms use the same secure WebSocket relay as downloads.

Deployment copies artifacts before replacing channels and page files. Browser releases go in
`play-releases/<UTC timestamp>` and switch using the `play` symlink. Keep the previous release for rollback.
Never rsync the full update archive to this Linode: it does not fit. No full repository or signing key is needed there.

## Existing installed clients

Installed launchers disable HTTP redirects and constrain artifact URLs to the old domain.
`greenville-legacy.conf` replaces `/etc/nginx/greenville.locations.conf` on the old host:
page requests redirect to the new domain. Update requests proxy to the public release server with
verified TLS. WebSocket requests proxy to hsna over Tailscale with verified TLS. These compatibility
routes must remain until old launchers are retired.
The original signed channel URLs are served through `/legacy-update/`; canonical `/update/` channels
are signed for the new domain. Artifact hashes, versions and payload bytes are unchanged.
The relay and release publisher use the new domain. The ABI 4 native updater bootstrap stays
byte-identical to its published boundary; move its BASE to the new domain when shipping the next
installer ABI. The web stage has a separate bootstrap copy. The old host's relay service can remain disabled.

## HTTPS and service maintenance

Let's Encrypt certificate: `/etc/letsencrypt/live/swamprabbitsurfers.com/` (apex and www).
The existing `snap.certbot.renew.timer` renews it using HTTP challenges at `/var/www/letsencrypt`.
`/etc/letsencrypt/renewal-hooks/deploy/srs-nginx-reload` tests and reloads NGINX after renewal.
Check: `sudo certbot renew --cert-name swamprabbitsurfers.com --dry-run`.

Relay: system unit `/etc/systemd/system/srs-relay.service`, listening only on 127.0.0.1:8770.
Its isolated Python environment has websockets 15.0.1. Source: `server/relay/relay.py`.
Check: `sudo systemctl status srs-relay` and `curl -f https://swamprabbitsurfers.com/relay/health`.
NGINX logs: `/var/log/nginx/swamprabbitsurfers.{access,error}.log`.
NGINX original backup on hsna: `/root/srs-migration-backup/nginx-before`.

Rollback the old host's routing by restoring `/etc/nginx/greenville.locations.conf.before-hsna`,
then test and reload NGINX and re-enable its user srs-relay service.

## Migration validation (2026-10-26)

- All 107 active update/download artifacts on hsna match original SHA-256 hashes and byte lengths.
- Canonical channels verify with `game/update/public.pem`; old-client channels remain byte-identical.
- New and old-domain update URLs serve files and byte ranges without redirecting installed clients.
- An old-domain WebSocket host and new-domain guest joined the same hsna room and exchanged a binary packet.
- Both services are enabled at boot; certificate renewal dry-run passed for apex and www.
- Current Godot 4.8 beta 1 / game 2.45.2 web export preserves full focus/world/landmark catalogs.
  Required-asset and dependency checks passed (4,571 generated files; 4,076 scene roots).
- Chromium software rendering reached Story gameplay with cross-origin isolation, threads, and running
  48 kHz audio/worklets with nonzero output. Evidence: `build/hsna-web-final-qa/`.
  The software run took about 210 seconds from engine startup to gameplay; hardware and mobile browser
  performance are not established. The engine emitted font/WebGL warnings; no JavaScript/GDScript errors
  or missing-resource failures remained in the passing run. WebGL terrain and effects differ from native Vulkan.

The old host's user relay is disabled. Compatibility update/relay proxy routes remain active there.
The historical archive and prior local Godot/Three.js exports were retained for rollback.
