# 2.67.0 (b107), December 2026: Falls Park, winter and a faster Steam Deck

**Published on December 22, 2026, at 8:12 pm** (Linux, Steam Deck, macOS, Android and Windows; built from `c1948eb`). Minutes later
a Steam Deck with 2.66.1 and copies of real saves fetched it from the live server: message on the title, download (718 MB in about a
minute), one restart on the first start, the question about winter, her game goes on.

Bennett approved the round on 2026-12-21. The game is a present for his wife, who loves Animal Crossing and riding her bike in
Greenville. When two goals compete, that decides: calm, kind, and Greenville as it really looks.

## What is new, and where it lives

| Part | Game | Source |
| --- | --- | --- |
| Reedy River Falls, paths, banks and planting, in their true places | `game/world/reedy*.gd`, `game/data/falls_field.bin` | `assets-src/landmarks/falls_2026.py`, `stone.py` |
| Liberty Bridge with both leaning masts, cables and curved deck | `game/world/liberty.gd` | `assets-src/landmarks/liberty_2026.py` |
| Falls Tower, 55 street-level fronts, museums, library, statues | `game/assets/v2/` | `assets-src/downtown/december/` |
| Dogs, birds, deer, fox, zoo animals, backpacks and gliders | `game/assets/v2/` | `assets-src/wildlife/{dogs,birds,forest,zoo,gear}.py` |
| Fishing at every water | `game/interact/fishing/`, `game/data/content/fish.json` | `assets-src/fishing/` |
| Christmas on the porch (December 24 to January 1), the ride with Santa, snow | `game/events/christmas/` | |
| First evening, cottage, garden, neighbors, Bike Valet, errands by hand | `game/content/`, `game/home/` | |
| Saves written to a second file first, and copied aside once per version | `game/save_file.gd` | |
| Drawing on a thread of its own at Ultra on a Steam Deck | `game/world/draw_thread.gd`, [PERF.md](PERF.md) | |
| Prepared graphics inside the update | `game/world/deck_graphics.gd`, `game/data/deck_graphics/` | `tools/steamdeck/bake_graphics.py` |

Christmas follows the real calendar. `--today=2026-12-24` pretends another date in a test. The presents come from December 24 to
January 1 and wait until January 6. The question "Should winter come here, too?" is asked from December 20 to 31, because the
lights and Santa end with the year.

## Rules that came out of this round

- Lines spoken by real people are only shortened or reordered. Nobody real gets a new line.
- Bennett's own photos and aerials are for looking at. They are in no commit and no build. The same goes for copies of his saves.
- Never ask the renderer for an answer while she rides ([PERF.md](PERF.md)).
- Save through `preload("res://save_file.gd").write(path, dict)`, never with `FileAccess` directly. A full disk shows only when
  the file is read back, so `write` does that.
- `parked` is one switch with many owners: a dog, a door, a fishing rod, the print table. Whoever remembers it and puts it back
  writes `p.parked = was_parked and p.parked`. The owner may have let go in between, and then nobody would free her again.
  A new owner also gets a `let_go(p)` and a line in `_release_travel_activities` (`main.gd`).
- What lies behind her stays in memory until it is taken apart. `_clear_left_blocks` in `main.gd` does that in every picture;
  the city's own pace alone fell behind after three trips across town, and memory grew by 400 MB with every tour.

## Making the next release

The engine is Godot 4.8 stable. The `godot` on this server's path is a beta, so the scripts bring their own.

1. Raise `config/version` in `game/project.godot` first: the prepared tiles carry it in their key.
2. Bakes, in this order: import, `bake_prepared_city`, `bake_terrain_startup`, `bake_downtown_far`, `bake_launch_cache.py`,
   `bake_static_detail_cache`, then the party tiles for High and Ultra. About 14 minutes.
3. Build once without launchers, copy it to a Deck and record the prepared graphics: every kind of place, season and activity once,
   in a private folder, **without** the drawing thread. With it, the engine does not write its pipeline cache when it closes.
   The 72 scenes take about two hours. Then `bake_graphics.py SOURCE assets-src/cache/steamdeck --engine … --game game/data/deck_graphics`.
4. Build again, with launchers and the Mac app. Change no source file from here on: the publisher compares checksums.
5. Try the update on a Deck from the installed version, with copies of real saves: `tools/steamdeck/try_update.sh`. Keys work
   there. A simulated stick does nothing, because the Deck's own stick, at rest, overrides it.
6. Follow [RELEASES.md](../deploy/RELEASES.md). GitHub takes the files, then the update server gets the channel.

A new shader or material after step 3 means recording that scene again. Changes to scripts or texts do not.

## Checks

The release test (`tools/smoke/run_smoke.sh`, 22 modules) has to pass. On December 22 the 158 checks that
[TEST-SUITE.md](TEST-SUITE.md) marks as worth keeping ran against the finished scripts as well: 117 pass, and
`check_update_service` since the version is live. The rest:

| Check | Why |
| --- | --- |
| `check_falls_benches` | half-meter ledge in Cancer Survivors Park where two mapped paths meet; a rider gets past it. The only one that passed in 2.66.1 |
| `check_crowd` (give it 420 s) | two time budgets that a server without a graphics card does not keep, and the share of cars on the arterials, which varies |
| `check_update_service` | asks the live server for the version of this working copy, so it passes only once that is published |
| `check_b39_save`, `check_city_contacts`, `check_focus_cache`, `check_rabbit_network` | need arguments or a second process; see their first lines |
| `check_b88_audio`, `check_tyre_mix` | need a sound device |
| `check_b32_progression`, `check_b33_missions`, `check_b83_party_content`, `check_b88_party_ground`, `check_camera`, `check_interact`, `check_movement`, `check_presets`, `check_rider`, `check_focus_park42_ridge`, `check_vista_ring_contact` | fail in 2.66.1 with the same messages: they expect older texts, numbers or stand-ins |
| 21 more | do not finish within 280 s, in 2.66.1 either. (`check_detail_city` and `check_tree_popin` pass when they get 420 s, `check_spawn_dry` when it gets 900 s) |

What a check says about a place or a person is worth a look in the game before anything is repaired. Twice on that day the
check was out of date and the game was right. The dogs on a leash were the other way round: every check passed, and
nobody could pet them.

## 2.67.3, the evening of December 22

Published at 11:49 pm: twelve pairs of glasses, a dress that moves with the legs, a camera setting that also counts on
foot, new title and loading pictures, five pieces of music by GPT 6.3 Astra. The build is b109, from `2e263ab`.
2.67.1 and 2.67.2 were tried on one Deck only and never published.

- **`game/ui/icons.gd` belongs to the installed base game.** One new icon in it made `publish_updates.py` refuse b108
  ("Native/bootstrap boundary changed"). New icons for the wardrobe go into `closet_icons.gd`. The same holds for
  `palette.gd`, `ui_fonts.gd`, `game/update/`, `game/launcher/` and everything in `project.godot` except the version.
- **A version for one Deck:** `try_private.py` signs it, `try_update.sh` tries it on a copy, `install_private.sh` takes it
  into the real game and backs up the saves (all in `tools/steamdeck/`). The next version always needs a higher number.
- **The very first startup picture** is in the base game, so an update does not change it. `swap_in_pack.py` does.
- Sitting at a picnic bench, the back of the skirt still dips slightly into the seat.

## Left for later

- The browser edition is still the older one.
- Houses outside downtown and Hampton-Pinckney, and the Downtown Airport, keep their first models.
- `wildlife_catalog.json`, `asset_manifest.json` and `life_catalog.json` still describe the animals before this round.
