# Steam library artwork

Desktop downloads use `ingame/`, built from the original b40 Mac Ultra captures of
Falls Park and Liberty Bridge and the original gold/green swash logo recovered
from the test Deck's installed artwork (appid 3952275896, October 17). The prior
Fraunces approximation is retired. `raw/deck-logo.png` retains the recovered
source exactly; the builder trims its transparent padding for the Steam overlay.
`portrait.png` preserves the installed Deck portrait byte-for-byte. The hero is
the same original Falls Park capture, without a baked title. The wide cover
centers the original logo. The shortcut icon remains copied from `game/icon.png`.

Run `python3 assets-src/steam/build_ingame.py` with Pillow installed to rebuild.
`ingame/manifest.json` records original capture paths, capture checksums and final
image checksums. The packager checks those final checksums before staging artwork
and fails if an image or placement file is missing or changed. It never falls back to the old
`swamp_rabbit_surfers_*.png` AI artwork alongside this directory.

PNG assets follow the repository's source-only policy and are not committed.
Canonical capture copies live in `ingame/raw/`; the original scratch captures
remain at the paths recorded in the manifest. A complete backup of this artwork
and the capture copies is retained in `/mnt/data_pool/srs-archive/steam-ingame/`.

`logo-position.json` requests Steam's `CenterCenter` overlay at 50% width/height.
The bundled helper installs it as `grid/<existing-appid>.json`, backing up old
placement and retaining unrelated JSON fields. It never bakes another logo into
the hero, so Steam displays one title. The schema and position enum are recorded
in the [Steam client API type definitions](https://jsr.io/@steamclienthomebrew/millennium/doc/~/LogoPositionForApp)
and [LogoPinPosition_t](https://jsr.io/@steamclienthomebrew/millennium/doc/~/LogoPinPosition_t).

Exit Steam, then run `Steam/add-to-steam.sh` (Linux/Deck),
`Steam/add-to-steam.command` (macOS), or `Steam/add-to-steam.bat` (Windows).
Python 3 is required. The helper discovers native/Flatpak Steam profiles,
preserves existing shortcut IDs and custom options, and installs all artwork.
It refuses to write while Steam runs. `--steam-dir` supports custom locations.
