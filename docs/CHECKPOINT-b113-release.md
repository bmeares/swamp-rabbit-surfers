# 2.71.0 (b113) • Fresh from the trail

Ride out for flowers, bring a tomato home from your first delivery, or send a kart over the Poinsett Hotel. This update is built with Godot 4.8 stable and keeps the ABI 7 launcher.

## Greenville Cup and Party Mode

Each of the three local Greenville Cup courses adds a blue ramp with gold arrows on one side of the road leading over a stylized, toy-scale rooftop. The lower road stays open across the full width of the course, giving racers a route choice on every lap.

- **Swamp Rabbit Run** launches over a green-roofed trail depot flanked by two swamp rabbits, and the lower lane carries a speed strip.
- **Main Street Dash** clears the stacked rooftop sign of the [Westin Poinsett Hotel](https://www.historichotels.org/us/hotels-resorts/the-westin-poinsett/history) and two bronze [Mice on Main](https://www.visitgreenvillesc.com/mice-on-main/), and the street below lines up carrot crates.
- **Falls Park Plunge** jumps a stylized roofed [Wyche Pavilion](https://www.hmdb.org/m.asp?m=16466) between a monarch and an eastern tiger swallowtail to grab an airborne crate, and the ground route holds staggered speed strips.

Ramps launch automatically without timed button presses. Press `RB` near the lip or in midair for a trick boost on landing. **Auto gas** and **Strong** steering help guide new drivers across both routes, and Reduced Motion holds the rooftop props still and omits airborne exhaust trails. Greenville Cup remains local play on one screen when no online room is open.

Party Mode touch controls and HUD share the screen safe area across phone and tablet orientations. Item, Hop, Go and Stop sit in separated thumb targets, short-game standings wrap below the clock, and narrow screens widen camera framing so all 12 guests remain visible at spawn.

## Cottage decorating, keepsakes and music

Inside the cottage, press `Y` on a controller, `Tab` on a keyboard or tap **Decorate** to open the updated decorating drawer with **Stored**, **Room**, **Shop** and **Colors** shelves.

- **Shop** previews all 55 pieces directly in the room, using any stored spare first and keeping paid previews free until **Buy & place**.
- **Colors** previews six coordinated wall-and-floor sets alongside independent choices across all nine wall paints and six floors.
- **Undo** and **Redo** track up to 64 edits in the active session and refund Rabbit Bucks for **Buy & place** purchases made during that session.
- Resizing or rotating a touch screen recalculates layout and keeps an active trial, placement spot and wallet intact. In local co-op, the private decorating drawer remains bound to Player 1 and the regular catalog stays shared.

**Walt's tomato plant** appears on the mantel in new cottages and in **Stored** for existing cottages once unlocked. Pick a ripe tomato each morning to carry in your bike basket alongside flowers and share with a neighbor.

The cottage record player gains two original LPs, **Five Flowers for You** (*A waltz for the trail*) and **Windows on the Reedy** (*A rainy evening*). Mixer updates smooth downtown boundary fades, quiet queued tracks on entering Party Mode, start sequential Play All tracks on their first note, balance mission and shelf levels (including the pizza mission and bench pause recovery), time tracks by the mixer clock and let mission music continue across the pause menu.

## Trail flowers, story and characters

In Free Play, open **Pause → Scrapbook → Journal** and pick **Find flowers**. Riding through five seasonal bunches along the Swamp Rabbit Trail fills your rear wicker basket and updates your **Pressed flowers** postcard frame, which you can select from the Journal with **Use frame**. Giving the bouquet to a friend keeps the frame active, and saved postcards preserve their original pressed stems. During sunny spring and summer stops with flowers in your basket, an eastern tiger swallowtail or monarch butterfly may land on a sprig until you roll again. Resting trail rabbits also react to a nearby bicycle bell.

Story Mode frames Mike's storefront conversations cleanly from either approach, aligns the opening walk along the guide route clear of the East Washington willow oak and keeps the Greenville Welcome walking tour moving at a steady cadence with grounded footwork.

Character distance handoffs now share unified bounds across rider outfits, accessories and touring gear so pieces switch together at 40 meters. Distant models retain glasses for eight named residents, facial stubble, male freckles, helmet-compatible hair and mounted satchel and scarf gear. Seated poses (`game/player/seated_pose.gd`) fit all outfits, skirts included, above picnic benches, park benches, café patios, reading benches, shelter tables and bistro chairs with grounded shoes on both detail levels.

Bike Valet now honors the promise that there is no time limit on any difficulty. In the finale, the loading ring follows the truck when it backs up to help. The lap and overlook messages stay up long enough to read.

## Map, responsive UI and save safety

The Greenville map adds tabbed place search and parks directories with virtualized scrolling, safe-area layout across desktop, phone and rotated viewports, collision-aware label and event placement and readable pin cards. Title, settings, Scrapbook, cutscene and Party Mode menus also adapt cleanly to small and rotated screens.

Save handling (`game/save_file.gd`) writes atomically with read-back verification, archives existing slots before a version's first write and protects unreadable slot files from overwrites by background saves or late network messages. When `slots.json` is missing in a multi-slot household, **Continue** asks which rider to load before writing or joining online.

Online and couch co-op wallet synchronization (`game/net/guest_progress.gd`, `game/ride_wallet.gd`) reserves pending shop orders so in-flight purchases prevent double spending, reconciles delayed host receipts alongside local pickups and wardrobe edits, stops stale join coroutines on disconnect and separates shop checkout and Undo adjustments from shared couch co-op income. Community garden beds and harvests tended on a visit are saved with the visitor's own ride, and a Trail Cookie bought there collects coins right away. If the host leaves while a guest is indoors, the city returns for the next ride, and a purchase that could not be written earlier is saved again.

## Real-world Greenville trail repairs

- **Cancer Survivors Park west garden walk** (`game/world/survivors_park.gd`, `game/world/falls_district.gd`) — Regraded the concrete switchbacks and side landing into a continuous ramp (5.9% steepest grade), removing the half-meter ledge and unintended stair risers in line with [OpenStreetMap](https://www.openstreetmap.org/copyright) ways `818157223` and `1148927231`, [City of Greenville](https://www.greenvillesc.gov/) trail geometry and [Cancer Survivors Park Alliance](https://cancersurvivorspark.org/park-elements-2/) site context.
- **Unity Park at Auro Bridge** (`game/world/unity_grounds.gd`) — Reshaped the curved Mayberry walk flare to follow [SC RFA](https://rfa.sc.gov/) orthoimagery via [Swamp Rabbit Analytics](https://swamprabbitanalytics.com/), lined the upper bank with stones and shrubs and added a mulch bed under the seven city-inventory serviceberries.
- **Unity Park river crossings and Willard inlet** (`game/world/unity_trail_bridges.gd`, `game/world/world_builder.gd`) — Restored open Reedy River water and road-bridge profiles beneath Willard Street and South Hudson Street beside the 70-foot Hagins Family Bridge, aligned trail decks and southwest riprap and cleared the 66-meter upstream Willard inlet water wall. In-game lore (`game/data/content/lore.json`) now names all three Unity Park footbridges—Hagins Family Bridge, Auro Bridge and Spinks Bridge—linking to the official [City of Greenville Unity Park Trails and Bridges](https://www.greenvillesc.gov/trails-bridges?contentId=29fd0010-e2ef-4426-b780-a5767e01bbc8) page.
- **Willard Street** — The [2026 replacement bridge](https://greenvillejournal.com/construction/willard-street-bridge-near-greenvilles-unity-park-reopens/) carries the trail in a protected lane next to the road. The game's older map showed a separate wooden crossing. The map, steering assistance, guide arrows and event pickup now follow [the new route](https://www.greenville.com/news/2026/03/willard-street-bridge-to-close-for-four-months/).

The city loads surveyed terrain on software-rendered Vulkan as well as in the browser. Streamed terrain around the Falls Park excavation now keeps non-finite heights out of collision queries even after reloading a region.

## Browser edition, website and asset manifest

The Godot browser edition (`/play/`) is rebuilt on Godot 4.8 from the full Greenville world, 2.71.0 gameplay and soundtrack. It uses WebGL 2 with S3TC texture caps, streamed heightmap ground fallback (`game/web/web_terrain.gd`), restored canopy intermediate meshes and nearby meadow visibility, precompressed Brotli and gzip startup bundles, an updated loading shell (`game/web/shell.html`) with measured progress and recovery notices and WebSocket online rooms.

The public website (`tools/landing/`) has been redesigned around responsive galleries, playable 30-second previews of **Five Flowers for You** and **Windows on the Reedy**, platform downloads, browser launch links, refreshed player guides and full public map, imagery and canopy attributions covering OpenStreetMap, SC RFA via Swamp Rabbit Analytics, City of Greenville, Greenville County GIS via [Bike Walk Greenville](https://www.bikewalkgreenville.org/), [MRLC NLCD 2021](https://www.mrlc.gov/) and Godot Engine.

The model inventory (`assets-src/asset_manifest.json`) has been updated via `assets-src/december_manifest.py` for the December 2026 additions and rebuilds across `game/games/art/`, `game/content/`, `game/assets/v3/` and `game/assets/v2/landmarks/`.

## Build and verify

Use Godot 4.8 stable and follow [the native release procedure](CHECKPOINT-b107-release.md#making-the-next-release). When regenerating the two new cottage records from instrument samples, run the audio script before importing.

```sh
python3 tools/audio/river_band.py --write five_flowers river_windows
```

After world, trail or terrain changes, regenerate launch caches, static detail and both High and Ultra city tile seeds. Run focused verification from the project root with Godot 4.8 stable on `PATH`.

```sh
tools/run_check.sh --fps tools/party/check_cup.gd
tools/run_check.sh --fps check_decor_journey -- --cam --coop --furnished --rebind
tools/run_check.sh --fps check_porch_framing -- --touch --no-opening --cam
tools/run_check.sh --timeout=900 check_flower_ride -- --no-opening --safe-updates
tools/run_check.sh check_online_recovery -- --no-opening --safe-updates
tools/run_check.sh check_counter_sync -- --no-opening --safe-updates
tools/run_check.sh check_map_layout -- --touch --no-opening --safe-updates
tools/run_check.sh --timeout=900 check_unity_crossings -- --no-opening --safe-updates
python3 tools/check_porch_records.py
bash tools/party/play_check.sh
bash tools/party/net_check.sh ducks
bash tools/party/net_check.sh soccer
bash tools/smoke/run_smoke.sh
python3 tools/check_us_locale.py
python3 tools/check_december_manifest.py
python3 tools/check_landing_page.py
python3 deploy/tests/test_release_hosting.py
```

For the browser edition, stage, export and check with the web tools.

```sh
python3 tools/check_web_stage.py
python3 tools/check_web_shell.py
tools/run_check.sh check_web_runtime
bash game/web/export_web.sh
```

## Known limitations

- No physical Steam Deck, Windows, macOS, Android or mobile browser playtest results are recorded for 2.71.0.
- The browser edition targets desktop browsers with WebGL 2 and S3TC texture support, uses Basic foliage density, smaller textures and the streamed heightmap fallback, keeps saves in browser site storage and omits native Terrain3D, Vulkan effects, Sunday Rides and direct UDP/LAN play.
- Explicit `--no-terrain3d` 32-meter visual fallback still obscures parts of the Reedy River at the Unity Park crossings, and its 4-meter collision uses the repaired bed.
- The mapped dead-end side landing on the Cancer Survivors Park west garden walk ends cleanly above a steep retaining drop with no unmapped guardrail added.
- South Hudson Street ends at the trail on the south side of its Unity Park bridge, with grass between the two sidewalks beyond it. OpenStreetMap continues the street about 270 m southwest (way `421540033`), but no released version of `world.json` has included that stretch. Adding it needs new road grading and a full rebake.
- The city tour in the finale can go dark for about 1.5 seconds between shots in the browser edition while the next place loads. Builds with the city tile cache are not affected.
- Houses outside downtown and Hampton-Pinckney continue to use the neighborhood kit.
- Greenville Cup rooftop tracks are toy-scale arcade adaptations for local play, including a stylized pitched roof on Wyche Pavilion and a trail depot beside Honor Tower.
- Headless and software-rendered OpenGL runs continue to log Godot shutdown cleanup warnings and two pre-existing OpenGL texture leaks at exit.
- Three legacy landmark catalogs and 322 manifest entries outside the four refreshed December 2026 folders remain queued for separate review.
- On desktop, the map's **Nearby places** list has no button back to the full list. Type in the search box or reopen the map. Undo on the cottage catalog's **Colors** tab updates the room and balance without a message.
- Winter snow does not whiten the streamed heightmap ground used by the browser edition and software Vulkan.

## Release verification

The source for both GitHub tags is [4e4639e](https://github.com/bmeares/swamp-rabbit-surfers/commit/4e4639e01c1270d7c2b35b2c865136c6cc73e648). All three independent council reviewers signed off on that commit before publication.

- The full smoke suite passed all 22 modules, and `check_us_locale.py` passed across 607 files.
- Online and save-recovery regression suites passed with zero failures (`check_online_recovery` 49/0, `check_counter_sync` 38/0, `check_guest_sync` 58/0, `check_guest_rewards` 15/0, `check_family_saves` 26/0, `check_couch_ledger` 47/0, `check_slot_safety`, `check_community`, and touch `check_scrapbook_layout`).
- All 27 local Party Mode rounds passed at 2, 8 and 12 players, and both `soccer` and `ducks` passed online relay checks.
- Story finale checks passed on Easy (126 checks) and Hard (127 checks), along with finale save migration; the 12-shot city tour held a 0.08 s maximum transition gap with the city tile cache.
- Exported Linux content passed 690 High and 220 Ultra city tile checks plus `check_building_walls`, `party/check_ducks`, `party/check_cup`, `check_soundtrack`, `check_terrain_draw`, `check_trail_flowers`, `check_flower_ride`, `check_auro_bank` and `check_unity_crossings`.
- Both 2.70.0 test slots (Story and Free Play) loaded cleanly in 2.71.0, and both the 2.70.0 (`b112`) and 2.71.0 (`b113`) ABI 7 launchers booted 2.71.0 with an unchanged `launcher-source.json`.
- All 14,406 pack entries matched between the standard Mac pack and the full Mac app (`arm64` macOS 13.0+ and `x86_64` macOS 11.0+).
- The rebuilt browser edition passed 11 web-stage tests, 6 shell tests and frozen-browser smoke checks across Free Play, Story Mode and Party Mode with zero errors (`index.pck` 424 MB, `.gz` 340 MB, `.br` 326 MB).
- No physical Steam Deck, Windows, macOS, Android or mobile browser playtest was used for this release.

An in-game Linux or Steam Deck update downloads 764.8 MB. The Android patch from 2.70.0 is 56.2 MB (56.5 MB from 2.69.0). Use **Settings → World → Game updates** and restart to load the new version.

## Publication on December 28, 2026

The [main release](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/update-2.71.0) and [full Mac app](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/installers-2.71.0-mac1) are available from the [download page](https://swamprabbitsurfers.com/), alongside the rebuilt [browser edition](https://swamprabbitsurfers.com/play/). Native feeds, the redesigned website and `/play/` went live at 1:35 am EST.

Publication was authorized in the development chat. Pre-publication notice at 12:13 am EST covered GitHub, the download page, the signed feeds, `/play/` and rollback. All 18 hosting and 14 proxy tests passed at the release commit. The GitHub canary and all 15 new release assets passed anonymous full-download SHA-256 verification. The update host had 9.8 GiB free before promotion and 9.1 GiB free afterward. No nginx change was needed.

Six signed channels matched the archive before and after promotion, and all 127 public URLs passed length and byte-range checks with no redirects. Previous channels are saved in `/srv/swamp-rabbit-surfers/release-meta/channels-20261228T063443Z/` on the update host (see [channel rollback](../deploy/RELEASES.md#routine-release-after-the-transition)). `/play/` now points to `play-releases/20261228T063521Z` (previous: `play-releases/20261125T192459Z`), and live `/play/` files (including COOP/COEP headers) plus all website assets under `listen/`, `fonts/` and `shots/` passed public SHA-256 verification.

After publication, the in-game HTTPS updater (`tools/check_update_service.gd`) in an isolated Linux profile reported 2.71.0 as current, downloaded the full 764,834,484-byte content pack from the public service, verified it and selected it atomically.
