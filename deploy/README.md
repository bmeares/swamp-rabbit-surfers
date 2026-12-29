# swamprabbitsurfers.com on hsna

The [public site](https://swamprabbitsurfers.com/) offers native downloads.
HTTP and www redirect to canonical HTTPS. Old `/play` and `/v2` bookmarks return
302 to the download page. The retired Godot Web files return 410.

SSH: `ssh bmeares@hsna` over Tailscale. NGINX configurations are in
`/etc/nginx/sites-available/swamprabbitsurfers-{http,https}.conf`, with symlinks in sites-enabled.
The checked-in files beside this document are their sources. Other virtual hosts are independent.

The site, signed channels, release manifests, small patches and relay live beneath
`/srv/swamp-rabbit-surfers/` on hsna. Large release files are assets of the public GitHub releases
`update-<version>` (and `installers-<revision>`) of bmeares/swamp-rabbit-surfers. nginx serves a local
file first and otherwise fetches the GitHub asset server side, so signed `/update/` URLs never redirect.
The 125 GB historical release archive remains at `/mnt/data_pool/greenville/update` on the build host.
Do not delete that archive as part of deployment. The private update signing key stays on the build host,
outside the web root. Runbook, gates and rollback: [RELEASES.md](RELEASES.md).

## Publishing

Tell Bennett before anything is published. After `tools/publish_updates.py` (local only):

```bash
python3 tools/deploy_hsna.py github --tag update-<version>        # dry run; then --execute --notified-bennett "..."
python3 tools/deploy_hsna.py verify --tag update-<version> --full
python3 tools/deploy_hsna.py promote                               # dry run; then --execute --notified-bennett "..."
python3 tools/deploy_hsna.py check-live
```

Promotion verifies GitHub, adds small files, proves every channel URL publicly, saves the live channels
in `release-meta/channels-<UTC>/`, and only then replaces channels and page files. Nothing is deleted.
Keep the historical `play` symlink and `play-releases/` outside the site for rollback.
Never rsync the full update archive to this Linode. No full repository or signing key is needed there.
Online rooms use `wss://swamprabbitsurfers.com/relay/` on hsna.

## Separate test deployment

Keep this site unlinked. nginx sends `X-Robots-Tag: noindex` on the test path.
Run from the repository root with the game's asset archive present.

```bash
(cd trail && npm ci && npm run build && npm test)
python3 tools/deploy_hsna.py trail                           # dry run
python3 tools/deploy_hsna.py trail --execute --notified-bennett "..."
curl -fsSI https://swamprabbitsurfers.com/new/  # 200, X-Robots-Tag: noindex
```

This stages the selected site files under `trail-releases/<UTC timestamp>/`, then moves
a new symlink into `site/new` atomically. The existing nginx static site serves that
directory. To roll back, run these commands on hsna with a previous release label.

```bash
cd /srv/swamp-rabbit-surfers
test -s "trail-releases/$label/index.html" &&
  ln -s "../trail-releases/$label" trail-releases/rollback.next &&
  mv -Tf trail-releases/rollback.next site/new
```

## Existing installed clients

Version 2.62.7 (installer ABI 6) uses `swamprabbitsurfers.com` for installers, first-run content,
updates and online rooms. ABI 5 and earlier launchers pin their original update host
and reject redirects. Players on those builds install the current version from the download page.
Save slots and settings keep their existing paths.

Old page bookmarks redirect to the canonical site. The old relay path returns HTTP 410.
All published channels use the canonical `/update/` location.

## HTTPS and service maintenance

Let's Encrypt certificate (apex and www) issued by acme.sh, whose config home is `/etc/letsencrypt`:
nginx reads `/etc/letsencrypt/swamprabbitsurfers.com/fullchain.cer` and `swamprabbitsurfers.com.key`.
Renewal uses HTTP challenges at `/var/www/letsencrypt` (see swamprabbitsurfers-http.conf). certbot and snapd
are removed. Check expiry: `echo | openssl s_client -connect swamprabbitsurfers.com:443 -servername
swamprabbitsurfers.com 2>/dev/null | openssl x509 -noout -enddate`; as root, confirm the domain's
`Le_ReloadCmd` reloads nginx.
The release proxy resolves github.com through systemd-resolved at 127.0.0.53 and trusts
`/etc/ssl/certs/ca-certificates.crt`.

Relay: system unit `/etc/systemd/system/srs-relay.service`, listening only on 127.0.0.1:8770.
Its isolated Python environment has websockets 15.0.1. Source: `server/relay/relay.py`.
Check: `sudo systemctl status srs-relay` and `curl -f https://swamprabbitsurfers.com/relay/health`.
NGINX logs: `/var/log/nginx/swamprabbitsurfers.{access,error}.log`.
NGINX original backup on hsna: `/root/srs-migration-backup/nginx-before`.

## Migration validation (2026-10-26)

- All 107 active update/download artifacts on hsna match original SHA-256 hashes and byte lengths.
- Canonical channels verify with `game/update/public.pem`; old-client channels remain byte-identical.
- New and old-domain update URLs serve files and byte ranges without redirecting installed clients.
- An old-domain WebSocket host and new-domain guest joined the same hsna room and exchanged a binary packet.
- Both services are enabled at boot; certificate renewal dry-run passed for apex and www.
- The Godot 4.8 beta 1 / game 2.45.2 web export preserved full focus/world/landmark catalogs.
  Required-asset and dependency checks passed (4,571 generated files; 4,076 scene roots).
- Chromium software rendering reached Story gameplay with cross-origin isolation, threads, and running
  48 kHz audio/worklets with nonzero output. Evidence: `build/hsna-web-final-qa/`.
  The software run took about 210 seconds from engine startup to gameplay; hardware and mobile browser
  performance are not established. The engine emitted font/WebGL warnings; no JavaScript/GDScript errors
  or missing-resource failures remained in the passing run. WebGL terrain and effects differ from native Vulkan.

The historical archive and prior local Godot/Three.js exports were retained for rollback.
