# Steam library artwork

Desktop downloads use the Falls Park set in `sunday/`. The rider, bicycle,
flowers, storefronts and bridge come from the Godot game. The Steam Deck
wordmark and overlay placement come from the archived `ingame/` library.
The portrait and wide views use separate compositions. Steam draws its own
moveable logo on the title-free banner.

## Rebuild this set

1. With Godot 4.8 and a display that supports 3840×1800, run
   `godot --path game -s ../tools/render_postcards.gd -- --out=/tmp/srs --library`.
   Inspect the result and copy `cover.png`, `capsule.png` and `banner.png`
   to `assets-src/steam/sunday/raw/`.
2. Run `godot --headless --path game -s ../tools/compose_library.gd -- --write`
   from the repo root. This rebuilds the images and records their SHA-256
   checksums. Omit `--write` for a byte comparison with the current outputs.
3. Run `GODOT=godot python3 tools/check_steam_art.py` with Pillow installed.
   This also stages a test download and checks each shipped byte. Packaging
   fails if an image or the logo placement is missing or changed.

Source PNGs and final artwork are local assets in this source-only repo.
`ingame/` and `build_ingame.py` preserve the b40 set and the original Steam
Deck artwork. The b40 backup lives at `/mnt/data_pool/srs-archive/steam-ingame/`.

## Shortcut placement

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
