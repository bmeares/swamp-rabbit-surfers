# 2.14.0 (b35): Knox's final chapter, Swamp Rabbit ears, secrets, and a calmer HUD

Published 2026-10-05 at https://bmeares.com/greenville/update/ (stable.json serves 2.14.0, ABI 2). Android version code 27 (2.13.0 was 26), versionName 2.14.0, checked with aapt2. Nothing is committed.

Changes to release files:
- `game/project.godot`: only `config/version` changed, from 2.13.0 to 2.14.0.
- `game/export_presets.cfg`: Android `version/code` changed from 26 to 27, and `version/name` to 2.14.0.

Before the bump, both files matched the b34 release-source hashes exactly.

Pipeline: `bake_launch_cache.py` → `build_release.py --build b35` → `build_small_launchers.py --build b35` → `check_updater.py` → `publish_updates.py --build b35`. Logs are in `build/b35-{bake,build,launchers,updater,publish}.log` and `build/b35-qa/`.

## Patch sizes

The client limit is 64 MiB (67,108,864 bytes) of patch and of literal data.

| from | Linux / macOS | Android |
|---|---|---|
| 2.13.0 | 64.08 MB | 63.59 MB |
| 2.12.0 | 64.07 MB | 63.58 MB |
| 2.11.0 and older (13 releases) | full download, 440.7 MB | full download, 262.9 MB |

- Small launchers: the APK is 31,655,400 bytes and the Linux bootstrap is 1,988,984 bytes. check_updater passes.
- **Coverage gap:** players still on 2.11.0 or older get the full download. Their changed data would be 72 to 75 MB, which is over the patch budget. 2.12.0 and 2.13.0 shipped on 2026-10-04, so most players should be on one of them.
- The bulk of the patch:
  - 45 MB is the rebaked launch cache. The cache is stored in whole parts per state key (`_specs`, `nature`, `_later`, `_cols` and so on), so any world change rewrites each part completely.
  - About 17 MB is WORLD's re-exported NPC and rider glbs (the new wave).

## 1. The check_all fallout was found and undone

The integration agent's `tools/check_all.sh` run (osm step at 04:15–04:17 UTC, plus `texture_imports.py`) had regressed the tree against the shipped 2.13.0:

- **World data:** `osm_to_world.py` regenerated these from raw sources, losing the hand and compaction passes:
  - `world.json` (parks 62→61, roads 4306→4312, lamps)
  - `railbed.json`, `places.json`, `focus.json`, `search_index.json`, `landmarks.json`
  - `buildings.bin` (1.4→6.5 MB, uncompacted), `canopy_8m.bin`, `terrain_tex.bin`
  - `content/events.json` (festival food trucks, banners, trash cans and art pedestals were lost)
  - `content/profiles.json` (neighbourhood architecture mixes)
  - the unshipped `heightmap_4m.bin`, `control_4m*.bin` and `buildings.json`
  - `data/geo/focus.geojson` and `data/elevation/falls_park_footprint.json`
- **Imports:** all 258 rewritten `.import` files had `process/size_limit` reset to 1024, losing the shrink pass's 256, 512 and 2048 limits. One normal-map flag changed too.

How it was restored:
- The reference was the Mac copy `~/projects/srs-b35-world`, rsynced before check_all. Its data files match the shipped 2.13.0 pack byte for byte; this was verified by extracting `releases/2.13.0/linux-content.pck`.
- Every osm-rewritten `game/data` file and the 258 `.import` files were restored from that copy.
- After the restore, every shipped data file matches 2.13.0 except the intended b35 content.
- No ctex changes appear in the patch, which confirms the imports match what shipped.
- Backups of the clobbered versions are in the session scratchpad (`osm-clobbered/*.tar`).

Story data is kept:
- `quests.json`, `dialogue.json`, `npcs.json` and `cutscenes.json` in `game/data/content` are byte-identical to the `data/` sources again, as `patch_b35_story.py` requires. The osm step had re-minified them.
- They hold STORY's chain, Tina and Knox's six stages, and WORLD's `"face": "oval"` fields.
- `check_content` and the other Python data checks pass.

WORLD's code is present, and the cache was rebaked:
- `_parked_bay_ok` (parked cars) and `_ground_low` with the end caps (Falls Park walls) are in place.
- Launch caches: Basic 17.8, Low 20.07, High 25.38 and Ultra 25.57 MiB, 57.3 MB after compaction. The parked-car changes are now baked.

## 2. Getting the desktop patch under 64 MiB

- The first build's desktop literal was 68.6 MB, so no desktop base could patch. Android was 65.1 MB.
- Fix: the 10 NPC `*_lod1.glb` (drawn only beyond 40 m) were pinned to their 2.13.0 versions:
  - the glbs come from the Mac's `srs-b33` tree, and their md5 matches the shipped source_md5;
  - the shipped `.scn` bytes went into `.godot/imported`, with matching `.md5` files.
  - Godot assigns new node ids on every reimport, so reverting only the glb was not enough.
- Effect: a resident waving more than 40 m away uses the old wave. Up close (LOD0, where residents wave within 6 m), the new attached-arm wave is kept, and so are the riders and the wardrobe.
- WORLD's re-exported LOD1s are backed up (scratchpad `npc-lod1-b35.tar`).
- **Future rebuild trap:** if a later round re-exports the NPC library, the LOD1s pick up the new wave again; that is fine whenever the patch budget allows.

## 3. Verification

Linux headless, each run with its own XDG_DATA_HOME, after the restore and bake:

| check | result |
|---|---|
| b35_parse | OK |
| check_b35_story | 73 / 0 |
| check_b35_explore | 57 / 0 |
| check_b35_ui | 0 failures |
| check_b35_integration | 30 / 0 |
| check_b33_missions | 90 / 0 |
| check_b34_cutscenes | 39 / 0 |
| check_content · world_missions · b27_activity_data · b32_lore (py) | pass |
| check_b24_guidance | **stale:** 2 FAILs on objective/pickup peeks, then a script error. It calls the removed `mission_guide._update_road_arrows` at line 47 and then hangs. This is a harness problem; check_b35_ui covers the peek card. |

Export checks:
- android assets, android and linux pack_required, and android pack_load all pass.
- The Linux release boots headless.

Mac Mini (M1, Metal, Forward+), from the release tree. Stills are in `build/b35-release-smoke/`, with a contact sheet at `sheet_story.jpg`:
- **check_b35_story --render: 72 / 0.**
  - The new game's chain is played through all six chapters, each granting its ear.
  - It includes Knox's six stages (crew ride, supplies, Commons build, bunting climb, opening night) and the victory card.
  - The crew scenes hold 7 actors on a lawn with no overlaps.
  - The finale covers 11 shots, then "Thanks for playing" and the story-complete panel.
  - The finale ran through the real chain. There is no separate debug hook; `tools/render_b35_finale.gd` exists for shots.
- **check_b35_integration --render: 30 / 0.** It covers the wave, the ear in the store, the Collection Secrets tab, the Falls Tower roof and the race rabbit.
- **check_b35_ui --render: 0 failures.** It covers the map mission card, the secrets markers and progress on the map, and Visit Reedy Rides.
- **check_b34_cutscenes --render (opening): 38 / 1.**
  - The one failure, "the rider can move again", comes from the first-steps "welcome" panel. It offers on a fresh device and parks the rider until dismissed.
  - A probe confirmed `onboarding.stage=welcome panel=true`, so this is intended behaviour, not a bug.

Not done:
- **No windowed play of the release .app.** The Mac's console session is screen-locked (`CGSSessionScreenIsLocked=Yes`), so any main-scene window blocks forever in `CAMetalLayer nextDrawable`. 2.13.0's app does the same. The `-s` harness renders fine.
- **`--launch-smoke-test` is dead since the title-first loading flow.** It waits for `world_ready`, but the world only builds after New Game. The release smoke therefore came from the harness plus the pack checks.
- One mistake: an unisolated `--quit-after 30` run of the 2.14.0 .app touched the real Mac user dir for 30 title frames (title only, no save written by the game flow). Saves are intact.

## Player notes (2.14.0)

In-game notes: "Knox's final chapter and a Greenville finale, Swamp Rabbit ears (up to 15 midair hops), secret caches, overlooks, a golden rabbit and rabbit race, Rabbit Bucks gigs, a mission card on the map, a calmer HUD, and many fixes."

- **Story:**
  - The story now runs Mike → Steve → Shannon → Mary → Tina → Knox, and each friend sends you to the next.
  - Tina's name is right everywhere.
  - Knox White's final chapter, the Community Opening, has six stages: round up the opening crew against the clock, carry the supplies, build the Riverfront Commons, climb and hang the opening bunting, play opening night with Steve, then celebrate.
  - It ends in a cinematic finale across real Greenville: the Falls, Liberty Bridge, Main Street, the Peace Center, the Swamp Rabbit Trail, Unity Park and the Hughes Main Library.
- **Rabbit Bucks gigs:** after the story, community missions become paid gigs.
- **Swamp Rabbit ears:**
  - Each one adds a midair hop, up to 15 in a row.
  - Six come from story chapters, some are hidden around town, and three can be bought at Reedy Rides or the Ear Keeper's Cart.
- **Secrets:**
  - Secret caches and stashes in every neighbourhood, tracked in the new Collection → Secrets tab and on the map.
  - Gossip hints from residents.
  - Scenic overlooks with a camera pan, including the Falls Tower's new roof terrace.
  - A golden rabbit of the day.
  - A rabbit race on the trail.
  - A prize for finding all the Mice on Main.
- **Map and HUD:** the map shows your current mission card. The HUD is calmer: the mission card peeks in when something changes, then fades.
- **Fixes:**
  - Waving keeps the arm attached.
  - Women no longer get beards.
  - Parked cars stay out of the roadway and plazas, and traffic no longer stalls behind people.
  - You can no longer walk under the Falls Park stairs and raised walks.

## Open

- Suite repair for `check_all.sh`: its osm step must not rewrite shipped data. Either run it on a copy, or drop osm and texture_imports from check_all. Also repair `check_b24_guidance` (`_update_road_arrows`).
- Patch coverage for 2.11.0 and older bases. A finer-grained launch-cache part format (per tile) would cut rebake patches a lot.
- A hand play of the release on an unlocked Mac or Deck: the opening, Knox's timed ride Silver/Gold, and the bunting climb.
