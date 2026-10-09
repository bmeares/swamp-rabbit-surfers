# b44 — Cottage, rabbit energy and downtown

Version 2.21.0 (Android version code 37), prepared on 2026-10-08. User requested implementation, review of delegated GPT-6.1 Sol work, and commit/push/publication.

## Player and cottage

The decorating action bar wraps and measures its final height inside 1280×800 and 1152×720 viewports. Controller labels identify the actual placement actions. Cottage Catalog starts with storage, includes scrollable mail and room options, and routes Shop to the real Reedy Rides Interior Design department. All purchasable decorations are available there, including houseplants and a mushroom garden.

Indoor transitions hide and stop exterior NPCs, event crowds, wildlife and world visuals, then restore their prior states on exit. Indoors uses a level 1.62 m first-person camera and suppresses jumps/hops. Settings also offers first-person gameplay. An exterior cottage label and teal beacon mark the player's home.

Skate store previews retain their skeleton update binding after the temporary player instance is freed, so boots follow animated feet. Airborne movement can accelerate from a stationary hop. Fast travel permits mini-games and cancels their local/server activity state; an active story chapter blocks travel. Unsolicited Rabbit Bucks gigs cards are removed while NPC markers/dialogue remain.

## Rabbit energy

Swamp Rabbit tails are saved, found in the world, earned from chapter NPCs and bought in Reedy Rides. Each adds a sequential sprint ring. Three visual radii use colored overlaid layers for further energy. Sprint/recovery/swimming perks apply consistently across capacity. Additional purchasable and mission-earned perks are included. Ear HUD icons apply transparency to a single head/ears silhouette; their backdrop follows the curved arrangement.

## Downtown

Church Street has a continuous raised arch, broad white sidewalks, four-lane markings and corrected deck/marking surfaces. Streetlights below the deck are excluded. Fall for Greenville uses white tents, food trucks and stages; crowd batch bounds and near-character replacement prevent accidental disappearance.

Historic facades, the Poinsett rooftop sign, Poinsett Plaza, Wells Fargo buildings/plaza, ONE's fountain/light-wrapped trees/yellow furniture and Scout's window use photographic and existing Nextcloud drone reference sheets. ONE paving subtracts the actual roadway/junction polygons; Main Street remains asphalt with painted crosswalks. Architectural evidence and limitations are recorded in [the landmark checkpoint](CHECKPOINT-downtown-landmarks-20261008.md).

## Validation

- `tools/check_cottage_controls.gd`: 31 checks passed headless and in native Compatibility rendering, covering camera, passive-seat return, hop suppression, stationary-hop acceleration, live skate preview binding, travel rules, controller routing and Deck-size bounds. Store tabs and purchase controls fit both tested resolutions. Logs `/tmp/check_cottage_passive3.log`, `/tmp/check_cottage_passive_render.log`.
- Actual `main.tscn` cottage integration: 28 checks passed, including exterior visibility restoration, long mail scrolling, actual shop purchase/storage/placement, and fixture restoration. Log `build/smoke/20261008-211823/main.log`.
- `tools/check_rabbit_tails.gd`: 48 checks passed (save identity, capacity, shop/gifts, layered rings and perk behavior).
- `tools/check_b36_home.gd`: 83 checks passed without script errors, including placement, purchases, save/reload, and indoor/outdoor transitions. Log `/tmp/srs-b44-home-final.log`.
- `tools/check_b9_travel.gd`: real mini-game travel/cleanup, story restriction, completed destination streaming and restored controls passed without script errors. Log `/tmp/check_b9_travel2.log`.
- `game/player/tests/check_b40_move.gd`: passed.
- `tools/render_hud_capacity.gd`: native drawing passed without polygon errors for single and multiple ear icons, spent silhouettes, curved backdrops, and layered sprint rings. Capture `build/downtown-polish-20261008/hud-capacity.png`.
- Church native Compatibility/llvmpipe captures show the continuous arch, sidewalks and road paint; festival near/far views retain crowds and food tents.

## Release gate

The frozen-source full suite passed **19 modules in 264 seconds**, with no script errors: `build/smoke/20261008-221354/summary.txt`. Streaming crossed 4,728 m in 30 seconds and completed within the unchanged settling limit (46.7 seconds total, 61.5 fps headless). Fresh-process save/reload passed 15 checks. This supersedes the earlier failing streaming run; no threshold was relaxed.

All four launch-cache tiers were rebuilt and byte-for-byte verified by compaction: 51,640,130 bytes after sharing. Source hashes matched the frozen world/assets. Log `build/b44-qa/launch-cache.log`. The compactor emitted an engine Unicode diagnostic but completed reconstruction verification for all four tiers; the subsequent full game suite passed.

Focused logs and the full smoke logs are collected under `build/b44-qa/`. Final landmark review accepted the ONE asphalt curb boundary, corrected roof heights and roadside Scout's window. The last Court Square defect came from a duplicate pedestrian-road perimeter, not the clipped plaza polygon; removing that perimeter cleared brick triangles from Main Street parking in `build/landmark-review/court-final/judson.png`.

## Publication

Published **2.21.0 / b44** on 2026-10-08 at [the download page](https://bmeares.com/greenville/update/), with signed `stable-abi3.json`. Linux, macOS, Windows and Android packages completed. Required-asset checks passed; Windows and Android pack loading passed; the exported Linux binary booted. Smaller Linux/macOS/Android installers were built and Android signed. Windows remains the existing full-download distribution.

`tools/check_updater.py` passed signed download, cancellation, rollback, repair, signature/hash rejection, skipped-version patch/fallback, ZIP overlay and legacy ABI-2 compatibility cases. `tools/check_updater.py --published` passed signatures and exact reconstructed hashes for every published patch from 2.20.0, 2.20.1 and 2.20.2 across Linux, macOS and Android. The ABI-2 channel retains its compatible release and fresh-install notice.

The public signed channel exactly matched the locally verified envelope. All four public installer URLs returned HTTP 200. Evidence: `build/b44-qa/{build,small-launchers,updater,publish,published-check,public-channel}.log`; package provenance and checksums are in `build/b44-release/`.

The source commit includes generators, metadata, runtime fixes, regression tools and compact launch-cache indexes. Generated GLBs and larger binary chunks stay outside Git under the repository's source-only policy and are included in the published content packs.

## Hardware limits

Native Linux software rendering and headless game integration were exercised. Physical Steam Deck/controller, Windows, macOS and Android device validation was not performed in this session. Architectural proportions are stylized over City massing; no claim of a surveyed reconstruction is made.
