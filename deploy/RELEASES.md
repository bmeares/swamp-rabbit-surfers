# Release hosting runbook: GitHub releases + small hsna

hsna (1 vCPU, 2 GB RAM, 49.5 GB disk; meant to fit a Nanode 1 GB / 25 GB) cannot keep native builds
of 1.5 to 2.3 GB per release. Release payloads therefore live on GitHub, and hsna keeps the small files.

| What | Where |
| --- | --- |
| Every file of `<archive>/releases/<version>/` | Assets of the public GitHub release `update-<version>` in `bmeares/swamp-rabbit-surfers`, with the same basenames and bytes |
| Every file of `<archive>/installers/<revision>/` | Assets of `installers-<revision>` |
| Channels `stable*.json`, `abi*.json`, the landing page | hsna `/srv/swamp-rabbit-surfers/{update,site}` |
| Each referenced directory's `manifest.json`, `SHA256SUMS`, `revision.json` | hsna, always |
| Referenced files of 16 MiB or less (patches, Steam artwork) | hsna, newest ABI first, within a 256 MiB budget |

Installed clients refuse redirects (`max_redirects = 0`), and every signed URL stays
`https://swamprabbitsurfers.com/update/...`. For `/update/releases/<version>/<file>` and
`/update/installers/<revision>/<file>`, nginx serves the file from hsna if it is there. Otherwise it
requests `github.com/.../releases/download/<tag>/<file>`, follows GitHub's redirect itself (only to
`release-assets.githubusercontent.com` or `objects.githubusercontent.com`, with TLS verified), and
streams the response unchanged. Status, `Content-Length`, `Content-Range`, HEAD and Range all pass
through, with no temp files and no cache. Only `Host`, a fixed `User-Agent`, `Range` and `If-Range`
go upstream. No cookies, credentials, client addresses or query strings are sent. Signatures, URLs,
sizes and sha256 values in the channels are unchanged.
The multiplayer relay at `/relay/` is deployed separately.

The GitHub asset CDN accepts explicit offsets such as `bytes=1000-` and
`bytes=0-1`. For a suffix such as `bytes=-65536` it can return HTTP 501.
nginx handles that case by streaming the object and returning only its final
bytes. This uses a full upstream read even for a short suffix, so those
requests have their own rate limit. Use explicit offsets for routine checks.

## Sunday Rides desktop downloads

Besides the signed channels' files the inventory holds one extra path: the full
Mac app on the website (`MAC_EDITIONS` in `tools/landing_page.py` names the
versions that have one). Run `python3 tools/deploy_hsna.py plan` for the current set.

- `/win` follows the current Windows ZIP.
- `/mac` and `/mac15` both use the full app for 2.66.1, 2.67.0, 2.67.3 and 2.68.0. The landing page also
  offers the smaller Tahoe launcher. The full app's deployment targets are
  macOS 11 for Intel and macOS 13 for Apple silicon. It is ad hoc signed
  and lacks Apple notarization. See [the native build notes](../tools/native/README.md).
- The full app lives in `installers/<version>-mac1/` under the GitHub tag
  `installers-<version>-mac1`. Include that tag in upload and verification for
  this release. Its `SHA256SUMS` and `revision.json` accompany the ZIP. The
  installer has its own checksums. The signed launcher and update packs
  retain their original bytes.
- Promotion regenerates all three short links. Future releases use the Mac
  installer in their own channel. A missing installer sends visitors to the
  main download page. Verify the installer on each supported system before
  retiring the portable build.

## Initial migration inventory before Sunday Rides

- **Original channels:** 5, all reproduced byte for byte from the archive.
  - `stable.json`: 2.19.1, ABI 2. ABI 2 clients read this file; `stable-abi2.json` correctly returns 404.
  - `stable-abi3.json`: 2.33.0
  - `stable-abi4.json`: 2.61.0
  - `stable-abi5.json`: 2.62.6
  - `stable-abi6.json`: 2.62.8
- **Referenced URLs:** 117, totalling 10.3 GiB. This includes `releases/2.38.0/...apk` and `installers/2.38.0-steam1/`.
- **GitHub releases:** 7 releases holding 160 assets, 14.2 GiB in total. No file is over 2 GiB, and no release has more than 1000 assets.
- **hsna small set:** 61 files, 248 MiB. 54 are already on hsna and hash identically. The other 7 are `manifest.json` and `revision.json` files.

## Tooling

`tools/deploy_hsna.py` (library: `tools/release_hosting.py`). Remote-changing commands are dry runs
unless they are given both `--execute` and `--notified-bennett "<when and how>"`. Each executed action
is appended to `build/hsna-release/audit.log`. Nothing deletes, prunes or overwrites remote files.
Nothing writes to the archive, uploads to hsna anything over the small-file limit, or changes the
repository's visibility. Running the script with no subcommand is an error, so the old one-shot
full-copy deploy cannot run by accident.

| Command | Effect |
| --- | --- |
| `plan` | Offline. What goes where; writes `build/hsna-release/plan.json`. |
| `verify [--tag T] [--full]` | Read only. Checks the archive against signed sizes and hashes and each directory's `SHA256SUMS`. Checks GitHub assets by name, size, `state == uploaded` and `sha256:` digest. Then makes anonymous HEAD and Range requests through GitHub's redirect; `--full` streams every asset and compares sha256. |
| `github [--tag T] [--latest T]` | Creates a draft release, uploads the missing assets (smallest first), re-reads and checks every asset, then publishes with `make_latest=false`. It refuses if an existing asset differs or is partial, and never clobbers or deletes. Resumable. |
| `promote` | Runs `verify` first, then checks free disk (2 GiB must remain). Adds the small files with `--ignore-existing`, then hashes them on hsna; any difference stops it before channels change. Then it requires every referenced URL to answer publicly (HEAD 200 with the signed length, Range 206, no redirect). Only then does it save the live channels to `release-meta/channels-<UTC>/`, rename in metadata, channels and site (content-compared, `--delay-updates`), and re-check the served channels. |
| `check-live [--full]` | Read only. Every channel and artifact URL at `https://swamprabbitsurfers.com/update/`. |

For landing page changes, run `python3 tools/check_landing_page.py` locally.
Run both offline release tests before any deployment.

```bash
python3 deploy/tests/test_release_hosting.py   # unit tests + read-only checks of the real archive
python3 deploy/tests/test_release_proxy.py     # real nginx + publisher in a private network namespace
```

`test_release_proxy.py` runs the checked-in `deploy/swamprabbitsurfers-{http,https}.conf` under
`unshare -rn`. It substitutes only paths and IPv4 listen addresses. The resolver is the real
`127.0.0.53`, answered by a DNS mock. github.com and the asset host are TLS mocks signed by a
private CA; `objects.githubusercontent.com` presents an untrusted certificate. The tests check:

- Local files take priority. GitHub redirects with over 9 KiB of headers work, and fallback returns identical bytes over HTTP/1.1 and HTTP/2.
- HEAD, Range, suffix ranges and 416 behave correctly; a missing asset returns 404
- redirects to other hosts, rogue TLS, double redirects and expired signed URLs return 502
- no client header, cookie, credential or query reaches upstream
- upstream `Set-Cookie`, Azure headers and `X-Accel-Redirect` never reach the client
- a slow 48 MiB download leaves no open temp file (a deliberately buffering config fails this check)
- only GET and HEAD are allowed, and dotfiles are never served
- old browser bookmarks redirect to downloads, archived assets are unavailable and the unlinked test site stays separate
- `/relay`, www and HTTP redirects, and the ACME webroot still work
- the full `github` → `verify --full` → `promote` → `check-live --full` cycle works, including the
  failure paths: interrupted upload, corrupt file on hsna, asset missing on GitHub, and an attempt
  without the Bennett notice

## Gates for any publication

Every executed step needs all of these, recorded in the change note:

- **G0 Notice.** Bennett is told before anything is published: GitHub releases, hsna files, the nginx
  config or a web build. Say what will change, when, and how to roll back. The tools refuse
  `--execute` without `--notified-bennett`.
- **G1 Tests.** Both test files pass on the build host at the commit being deployed.
- **G2 Archive and GitHub.** `verify` passes for every tag a channel references. Use `--full` for
  the first transition and for each new release.
- **G3 nginx.** `sudo nginx -t` passes on hsna with the new file before reload.
- **G4 Canary.** A GitHub-only path (`releases/2.38.0/linux-content.pck` is not on hsna today)
  returns 200 with the archive's length, Range returns 206, and the full download's sha256 matches.
- **G5 Live.** `check-live` passes before and after.
- **G6 Disk.** At least 2 GiB remains free on hsna after the change (today: 24 GiB free).

## One-time transition (only after approval)

Nothing in this transition changes a channel. Every URL clients use today is already a local file on
hsna, so the nginx change is invisible to them until a future release, or a separately approved
pruning, makes a file GitHub-only.

0. **Notify Bennett (G0).** Name the window and the changes: 7 public GitHub releases (`update-2.19.1`,
   `update-2.33.0`, `update-2.38.0`, `installers-2.38.0-steam1`, `update-2.61.0`, `update-2.62.6`,
   `update-2.62.8`; 14.2 GiB), a new nginx site config on hsna, and 7 new metadata files on hsna.
1. **Baseline.** Run both test files (G1), `python3 tools/deploy_hsna.py check-live` (G5), and
   `python3 tools/deploy_hsna.py promote` as a dry run. Expect 7 new files and no channel, abi or site
   content changes.
2. **Upload.**
   `python3 tools/deploy_hsna.py github --execute --notified-bennett "<date, channel>"`.
   It can be resumed: re-running skips assets that verify. If it stops on a mismatched or partial asset,
   inspect it in the GitHub UI. Deleting that asset is a manual decision; the tool never deletes.
3. **Verify (G2).** `python3 tools/deploy_hsna.py verify --full` downloads all 14.2 GiB anonymously.
4. **Install nginx (G3)**, as root on hsna:
   ```bash
   scp deploy/swamprabbitsurfers-https.conf bmeares@hsna:/tmp/srs-https.conf
   ssh bmeares@hsna
   B=/root/srs-migration-backup/nginx-$(date -u +%Y%m%dT%H%M%SZ)
   sudo install -d -m 700 "$B"
   sudo cp -a /etc/nginx/sites-available/swamprabbitsurfers-https.conf "$B"/
   sudo install -m 644 /tmp/srs-https.conf /etc/nginx/sites-available/swamprabbitsurfers-https.conf
   sudo nginx -t && sudo systemctl reload nginx \
     || { sudo cp -a "$B"/swamprabbitsurfers-https.conf /etc/nginx/sites-available/; sudo nginx -t; }
   ```
   The HTTP config is unchanged.
5. **Canary (G4)**, from the build host:
   ```bash
   U=https://swamprabbitsurfers.com/update/releases/2.38.0/linux-content.pck
   curl -sSI --max-redirs 0 "$U"                       # 200, Content-Length = archive size, no Location
   curl -sS --max-redirs 0 -r 0-1 -D - -o /dev/null "$U" # 206, Content-Range bytes 0-1/<size>
   curl -sS --max-redirs 0 "$U" | sha256sum              # = archive sha256
   curl -sSI https://swamprabbitsurfers.com/update/releases/2.38.0/nope.pck   # 404
   curl -sS https://swamprabbitsurfers.com/relay/health
   curl -sSI https://swamprabbitsurfers.com/play/  # 302 to /
   ```
   Also check `/var/log/nginx/swamprabbitsurfers.error.log` for new resolver, TLS or oversized header errors. Keep the header buffer at 16 KiB in both proxy locations. The first live GitHub redirect used 5,731 bytes, which exceeded the default on hsna. Leave body buffering off.
6. **Promote.** `python3 tools/deploy_hsna.py promote --execute --notified-bennett "<date, channel>"`.
7. **Check (G5).** `python3 tools/deploy_hsna.py check-live`.

**Rollback**, at any point:

- **nginx.** Copy `$B/swamprabbitsurfers-https.conf` back, run `sudo nginx -t`, then
  `sudo systemctl reload nginx`. Every file served today is local, so this restores the exact
  previous behaviour.
- **GitHub releases.** These can stay. Nothing points at them except the nginx fallback. Deleting
  them is a separate decision.
- **Promotion.** It only added metadata files, which are harmless to keep.

## Routine release (after the transition)

1. **Publish locally.** `python3 tools/publish_updates.py --build bN --notes '...'` writes the signed
   release into the archive (local only).
2. **Notify Bennett (G0).**
3. **Upload.** `python3 tools/deploy_hsna.py github --tag update-<version> --execute --notified-bennett "..."`.
   Older channels that `publish_updates.py` re-signs keep their tags, which are already published.
4. **Verify.** `python3 tools/deploy_hsna.py verify --tag update-<version> --full`.
5. **Promote.** Run `python3 tools/deploy_hsna.py promote`, then again with `--execute --notified-bennett "..."`.
   Channels change last, and only after every URL they name already works publicly.
6. **Check.** `python3 tools/deploy_hsna.py check-live`.

**Channel rollback.** Each promotion saves the replaced channels in
`/srv/swamp-rabbit-surfers/release-meta/channels-<UTC>/`. To restore them, run on hsna:

```bash
cd /srv/swamp-rabbit-surfers && S=release-meta/channels-<UTC>
for f in "$S"/stable*.json; do n=$(basename "$f"); cp -p "$f" "update/.$n.rollback" && mv -f "update/.$n.rollback" "update/$n"; done
```

Clients do not install an older version than they already have, so roll channels back only to stop a
release from spreading, then publish a fixed higher version.

## Godot Web retirement

Keep `play` and `play-releases/` intact on hsna. The exported preset disables progressive
web apps. Old engine and worker URLs return 410. Local exports remain available for testing.

1. Before promotion, save `site/index.html` and the active HTTPS site file outside the web root.
   Diff the live file against `deploy/swamprabbitsurfers-https.conf`. Preserve any host-specific
   changes and leave the HTTP site, relay and update proxy alone.
2. Install the HTTPS file using the backup, test and reload procedure in step 4 above.
   Promote the native download page through the normal release flow. The legacy host snippet
   is separate. Its older redirects through `/play/` also reach the download page.
3. Check `/play`, `/play/`, `/play/index.html`, `/v2` and `/v2/` without following redirects.
   Expect 302 to `/` with the query preserved. Expect 410 on `/play/index.wasm` and
   `/play/index.pck`. Check the download links on `/`, the separate test deployment,
   `/relay/health`, an update Range request and `check-live`.
4. To undo the routing change, restore the saved HTTPS file, run `nginx -t` and reload nginx.
   Restore the saved page atomically only if its downloads match the active channels.
   The archived game and the test deployment need no symlink changes.

## Later: moving to a Nanode 1 GB / 25 GB (separate approval)

A fresh host needs only these:

- nginx with these two site files, and acme.sh with the HTTP-01 webroot
- the relay (`deploy/srs-relay.service`, `server/relay/relay.py`)
- `site/` and the test release targeted by `site/new`
- `promote`'s small set (about 250 MB)

Everything else streams from GitHub. Run the full gate list against the new host, by pointing
`--host` at it and testing with `curl --resolve`, before moving DNS. Do not prune hsna as part of
that move.

## Risks

- **Bandwidth and CPU.** Every proxied byte is downloaded from GitHub to hsna, then uploaded again
  to the player. The public egress is the same as today's direct serving, but hsna's single vCPU now
  runs TLS on both sides. Concurrent proxied downloads are capped at 8 per client address.
- **GitHub availability.** An outage or rate limit on anonymous release downloads turns
  GitHub-only files into 502 errors (clients retry or fall back). Channels, manifests and patches
  under the budget stay on hsna.
- **Asset host changes.** If GitHub moves assets to a host outside the allowlist, the proxy returns
  502 rather than following it. The fix is a one-line regex in both the nginx config and
  `release_hosting.ASSET_URL`; a test keeps them equal.
- **nginx version.** hsna runs nginx 1.28.3 (Ubuntu 26.04); the tests ran on 1.30.8. All the
  directives are much older than 1.28. G3 covers the rest.
- **Logs.** On upstream failures the error log can record the short-lived signed URL. It is public
  and expires after about 5 minutes.
- **Re-signing.** `stable.json` and `stable-abi3.json` in the archive still name the old origin.
  Each promotion re-signs them with the local key. The signatures are deterministic: the output
  matches the live files byte for byte, which `test_release_hosting.py` checks.
- **Unverified TLS renewal hook.** The certificate renewal reload hook could not be read without
  root; see Pending decisions.

## Pending decisions

- **Installer revision tags.** Tag name for installer revisions: `installers-2.38.0-steam1` as implemented,
  or keep `installers/` on hsna only (460 MB).
- **Scope.** Upload whole historical directories (14.2 GiB, as specified) or only referenced files
  (10.3 GiB). Whole directories are implemented.
- **Latest release marker.** `make_latest` is `false` for every release unless `--latest` is given;
  the repository then shows no update release as "Latest".
- **Tag commit.** Tags are created when a draft is published, at the default branch's head, not at
  the release's source commit.
- **Immutable releases.** Turn on GitHub's immutable releases for the repository so published
  assets and tags cannot change.
- **Small-file limits.** The 16 MiB / 256 MiB limits, and whether hsna's existing 8.7 GiB of large
  files should later be pruned. Pruning needs its own approval: GitHub would then serve them.
- **Leftover directories.** `legacy-channels/` and `release-meta/` (ad-hoc web/native deltas) on
  hsna are leftovers nothing serves; they are kept.
- **acme.sh renewal.** Confirm with root on hsna that acme.sh renewal reloads nginx (`Le_ReloadCmd`
  in `/etc/letsencrypt/swamprabbitsurfers.com/swamprabbitsurfers.com.conf`) and which timer or cron
  runs it. The served certificate (apex + www, Let's Encrypt) expires 2027-03-12.
