# 2.38.0 Steam Deck installation and Steam artwork revision

This is an installer/artwork revision of b66, not a game content release. Game
version 2.38.0, ABI 4, Android version 58, Godot 4.8-beta1, native executable,
bootstrap packs, full content packs and update patches retain their existing bytes.

The Deck at `deck@192.168.0.77` started with a 2.20.0 native launcher and signed
2.33.0 ABI-3 content. Key authentication worked; no password was needed. The
existing shortcut ID is 3952275896, in Steam profile 110434433. Preserve this ID,
its controller configuration, other shortcuts and all player saves/settings.

Before installation, 152 player files were backed up and fingerprinted under
`~/srs-backup/before-2.38.0-20261017T235706`. The signed 458,444,696-byte ABI-4
Linux content pack was verified and prefetched without changing the active pack.
The installer additionally retains a timestamped prior installation and backs up
userdata and shortcuts both on the Deck and locally under `build/deck-backups`.

## Artwork and player setup

The original Deck portrait and gameplay hero remain byte-identical. The original
rounded gold/green logo with its gold swash is recovered from the Deck, trimmed
as a transparent overlay, and centered in the 920×430 wide image. The gameplay
hero stays 3840×1240 with a separate logo, avoiding duplicate titles. Steam's
per-shortcut JSON pins that logo to CenterCenter. The surfing rabbit icon is
unchanged. Sources and output checksums are in `assets-src/steam/ingame/manifest.json`;
ignored raster sources and outputs are backed up at
`/mnt/data_pool/srs-archive/steam-ingame/20261018-steam1/`.

Desktop downloads contain a `Steam/` folder with all five images, logo placement,
provenance, launch metadata, manual instructions and a portable Python helper.
After signing in once and exiting Steam, players run `Steam/add-to-steam.sh`
(Linux/Deck), `Steam/add-to-steam.command` (macOS), or `Steam/add-to-steam.bat`
(Windows). Python 3 is required. The helper detects Steam profiles, preserves
existing shortcut IDs and launch options, backs up changes, and adds the shortcut
and its artwork together. It refuses writes while Steam runs. Steam itself does
not discover arbitrary PNGs beside a non-Steam executable. Existing installations
can download the standalone artwork ZIP and extract its Steam folder beside
their launcher.

## Installer and publication

`tools/deck_install.sh` now follows the pinned ABI/current signed channel. It
verifies signatures, engine, ABI, pack hash and length before activating content,
stops only the exact installed executable, preserves caches and player files,
and retains prior healthy content. Quoted SSH paths remain shell-safe.

Current SteamOS runs `gamescope-wl` and automatically restarts Steam through
`gamescope-session.target`'s Upholds=steam-launcher.service. The installer briefly
runtime-masks only steam-launcher.service while Steam closes and artwork is
written, then removes its own mask and starts that service. Failure recovery
restores Steam, existing masks are respected, and gamescope itself is never
stopped. Desktop and no-restart/test-root paths remain supported.

`tools/publish_installer_revision.py` stages desktop archives and standalone art
under `installers/2.38.0-steam1/`. It checks every non-Steam game file against
the original archive, preserves Linux modes and macOS app ZIP attributes, signs
the new installer/art metadata, and refuses an existing revision destination.
Original `releases/2.38.0/` files remain immutable. Current and legacy channels
receive new installer links while content URLs, hashes, lengths and patch lists
stay unchanged. Android's installer stays unchanged. The landing page offers
both complete downloads and standalone artwork. Future regular publications
also include the standalone artwork ZIP.

## Validation

Focused artwork, shortcut, archive metadata and installer-revision checks pass.
The revision fixture uses fresh RSA signatures and temporary archives to verify
signature/tampering rejection, immutable game/release bytes, preserved current
and legacy content metadata, and repeat-publication guards. Repackaged macOS
passes official release UUID and sealed app layout checks.

The live Deck update succeeds with the revised Linux archive and signed 2.38.0
content. All 19 installed release files match their packaged checksums. All 152
fingerprinted player files remain byte-identical, and all 47 parsed Steam
shortcut entries remain unchanged after restarting Steam. Grid artwork and
placement match the canonical checksums, Gaming Mode and its Steam service are
active, and the temporary service mask is gone. The prior install is retained at
`~/Games/SwampRabbitSurfers.prev-20261018T040606Z-1315526`.

The installed Deck binary mounts the signed content and passes native startup
smoke in 43.1 seconds (`okay:true`, exit 0), with isolated XDG userdata under
`~/srs-install/srs-installed-2.38-*`. Headless shutdown emits skeleton disconnect
and leaked-render-resource warnings; there are no script errors. This verifies
startup/content compatibility, not gameplay performance or physical controller
interaction. Actual Steam panel logo placement is not visually inspected; its
image and placement files are verified. Evidence is under `build/b67-review/`
(`deck-install.log`, `deck-smoke.log`, before/after shortcuts and player hashes).

Published from implementation commit `2d126f6` to
`https://bmeares.com/greenville/update/installers/2.38.0-steam1/`.
Public HTTPS verification passes all three signed channels, all revised desktop
archive sizes/hashes, the standalone artwork ZIP, landing-page links, publication
checksums including its signed manifest, and original release installer/manifest
immutability. All current and legacy content metadata and patch lists remain
unchanged. Revised archive sizes are Linux 42,230,239 bytes, macOS 71,857,198,
Windows 361,323,454, and standalone artwork 6,878,596. Evidence:
`build/b67-review/verify-public-steam1.log` and `publish-steam1.log`.
