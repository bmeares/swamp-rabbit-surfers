# 2.62.7 / b101

Swamp Rabbit Surfers downloads installers, first-run game data and updates from `swamprabbitsurfers.com` on hsna. The Steam Deck installer uses the same updater URL. Browser play and the online relay also use that host.

ABI 6 uses `stable-abi6.json` and `user://updates6/`. ABI 5 and earlier launchers pin their original host, so players install 2.62.7 once from the download page. Save slots and settings keep their existing paths.

## Validation

- `SMOKE SUITE PASS: 21 modules in 314 s`, including save reload. See `build/smoke/20261123-210506/`.
- The Deck installer fixture verified the ABI 6 channel, preserved save slots and settings, and rejected a signed content URL on the legacy host.
- A signed legacy channel fixture kept the older content origin and linked directly to the canonical site for the new installer.
- The Linux, macOS, Windows and Android packages passed export and checksum checks. The ABI 6 updater passed its signed-download and rollback tests. See `build/b101/` and `build/b101-qa/`.

Published on 2026-11-23. The live ABI 6 channel signature, download URLs, byte ranges and release page all verified against hsna. Godot downloaded and activated the full Linux content pack from the public release server in an empty user directory. The packaged Linux launcher then loaded that pack without entering recovery.
