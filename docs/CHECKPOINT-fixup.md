# CHECKPOINT: FIXUP (b39 follow-up: parallel Android export plus four issues)

Nothing is committed and nothing is published. The only git index change is the `git mv` of check_content.py out of the archive.

**Final gate:** `SMOKE SUITE PASS: 14 modules in 193 s` (build/smoke/20261007-001013). That run used the final tree, after the launch-cache rebake.

## 1. Parallel Android export (tools/build_release.py)

- The Android chain (stage, import, export, sign, assets, required, pack-load) now runs in a worker thread at the same time as the Linux, macOS and Windows exports.
  - It has its own `XDG_DATA_HOME`, with the export templates symlinked in.
  - The keystore variables go only into the Android env copy.
  - The logs stay separate (`android-*.log` in build/<b>-qa).
- **One change from the proposal: the copy of game/ is taken synchronously.**
  - The `cp -a game STAGE` copy runs right after `release-import` and before the desktop exports start. It takes about 3 s.
  - The worker then runs `android_variant.py --no-copy` on that copy.
  - Why: desktop exports rewrite game/.godot caches (uid_cache.bin, filesystem_cache10, exported/…/file_cache, global_script_class_cache.cfg). I found this from the file mtimes during the b39 export. A copy taken during a desktop export could therefore be torn.
- **Failure handling.**
  - The desktop block is wrapped in try/finally, so the worker is always joined.
  - `android_job.result()` re-raises an Android failure before packaging.
  - If the desktop side fails, it still waits for Android and then raises.
- Every existing check is kept, including the manifest recheck at the start and the provenance / "Source changed during export" assert at the end.
- **Proof run: `python3 tools/build_release.py --build b399`** (on the tree as it was before the game edits below).
  - Exit 0, "b399 2.18.0 packages and checksums complete".
  - Same artifact set as b39's build_release stage: apk + idsig, Linux x86_64/pck/so/launchers/README, macOS zip, Windows exe/pck/dll/README, Linux tar.gz, Windows zip, release-source.json, SHA256SUMS.
  - Linux and Windows pck are byte-for-byte the same size as b39's (440,809,796).
  - Passed: PACK_LOAD (Windows and Android), B9_ASSETS, pack-required (×3) and the Linux smoke.
  - Afterwards I deleted build/b399-release, build/b399-qa and /tmp/srs-b399-*. The logs and SHA256SUMS are kept in /mnt/data_pool/srs-scratch/fixup/.

| | wall time |
|---|---|
| b39 (sequential), 20:54:28 → build log done 20:59:22 | **294 s** |
| b399 (parallel), `/usr/bin/time` | **197 s** (−97 s, −33%) |

Desktop exports were barely slowed by running beside Android: Linux 32 s (was 29 s), macOS 66 s (was 66 s), Windows 30 s (was 29 s). Android finishes before Windows does, so the desktop side is now the critical path.

## 2. Stale data/ source copies

- **Which side is the source.**
  - data/ is the source by design. `tools/osm/osm_to_world.py` (CONTENT list) copies data/ into game/data/content minified.
  - `patch_b35_story.py` keeps quests/npcs/dialogue/cutscenes byte-identical in both places.
  - These four were byte-identical at b38 (97107f7). b39 edited only the game copies. Per docs/TESTING.md rule 4, the shipped copies are the reference.
- **Synced from game/data/content.**
  - npcs.json, quests.json, cutscenes.json: byte-identical copies.
  - events.json and neighborhoods/profiles.json: pre-b39 drift, where the game copies held hand edits (event props, Alta Vista architecture mix). I rewrote these with the game copy's content, indent 1.
  - The originals are in /mnt/data_pool/srs-scratch/fixup/data-before/.
- **Left alone on purpose:** restaurants.json. The game copy is the v3 focus-area subset (437 of 609, every entry identical, commit 65ca384). The check now verifies the subset relation.
- Already in sync: dialogue, friends, lore, photo_requests, hammock_spots, tips, parks, events_content and rides (the last five match when parsed).
- **`tools/check_content.py` is restored from tools/archive (git mv).** It is updated to the b39 rules:
  - No "a dialogue gives every quest" rule.
  - Orphaned quest-branch nodes (june_okafor.accept/bye and others, 18 in all) are printed as NOTEs.
  - Counts are 55 NPCs and 44 quests.
  - Hair "bun" and "afro" are allowed (crowd.gd HAIR_F, Tina).
  - A new sync block checks data/ against game/data/content.
  - Result: **ALL OK**.
- `check_b32_lore.py` passes again.
- `check_world_missions.py` stays archived: it asserts 10 World Missions and Coach Lena. docs/TEST-SUITE.md is updated.

## 3. check_b36_district_api "the site has parked cars": a regression, now fixed in the game

- **Cause.** b37 DISTRICT appended the site ring to `lm_keep`, to keep scatter trees out of the lot. Every lm_keep ring is also indexed into `bld_grid` as a footprint. So `_parked_lots` rejected every stall in the lot through both `_free_spot` and `_in_keep`.
- It had nothing to do with b39's near-LOD change or `_in_court_square`: Court Square is about 365 m away.
- The b36 contract (CHECKPOINT-b36-district "Before": the World's parked cars stay until `set_district_cleared` hides them) means this was a regression, not an intended change.
- **Fix (game/world/world_builder.gd).**
  - `_district_keep` remembers the ring.
  - `_in_keep(p, skip)` and `_free_spot(p, check_roads, skip)` take an optional ring to ignore.
  - Only `_parked_lots` passes it, so trees, groundcover and props still keep out of the lot.
- **Result:** 188 cars in the ring (lot_cars 911 → 1100). **check_b36_district_api PASS 13/13** (225 s, run with `--timeout=300 --fps`). game/district/tests/check_b36_district.gd **130 passed, 0 failed**.

## 4. Water detection

- **(-12, 40) is not in the Reedy.**
  - It sits in swim.gd's "drop" rectangle, the no-swim zone of the cascade and the reach above the falls (falls-local |x|<60, 5<z<160).
  - It is about 32 m from the river centreline, and its ground (0.12) is about 6 m above the water there (≈ −5.9).
  - So "dry" is the right answer for that point.
- **The real gap.**
  - `water_at()` returns depth 0 for the whole drop zone, so that the swim logic never enters it.
  - Because of that, `_wet_at` (and `content._dry`) treated the actual river channel above the falls, and the cascade water, as dry ground.
  - Example: `safe_spawn` on a falls point fell through to returning the point itself.
- **Fix.**
  - New `swim.still_water_at(at)` in game/interact/swim.gd:
    - The cascade gets its water from the falls water mesh over its granite (kind "cascade").
    - The reach gets its water from the river segments that `bind()` skipped (kind "reach"), with the same depth profile as any other reach.
    - `water_at()` and all swim behaviour are unchanged.
  - `world_builder._wet_at` and `content._dry` use it, with a `has_method` fallback.
  - The thresholds are unchanged: depth > 1.2 m with the ground below surface + 0.4 for spawns, and 0.2 m wading for NPCs.
- **Banks and bridges stay dry.** A probe map of the drop zone (34×34 cells) shows:
  - Wet only in the centre of the channel.
  - The banks are dry.
  - A ~30 m stretch at falls-local z 130–154, where the ground is above the water (the deck), stays dry.
  - Cascade ledges shallower than 1.2 m stay dry too.
- **Results.**
  - game/district/tests/check_npc_dry: **NPCDRY DONE 0 wet of 151**.
  - check_spawn_dry: **PASS** (all hubs, bench, pool rescue and map pin). It takes 462 s, so use `--timeout=900`.
  - Smoke `difficulty`, `story` and `district`: PASS (separate run), then the full suite PASS.
- swim.gd and content.gd are not launch-cache inputs.

## 5. The compile-time preload trap

- **Scan.** I started all 250 `tools/*.gd` for 25 s each under `tools/with_data_guard.sh` (data_guard PASS). Only two logs had "Identifier not found: ControllerUI":
  - **repro_college_heightmap.gd** now `load()`s ground_ray.gd in `_initialize`. It runs: PASS, 28 s.
  - **b27_content_probe.gd** is not a check. It is a helper that check_b27_story_guidance `load()`s at runtime, where it compiles fine. I left it unchanged.
  - The "dozen" checks the suite agent saw dying were the ones it had already archived.
- Also fixed: a type-inference parse error in probe_west_mcdowell_pixels.gd (`for pixel: Vector2 in PIXELS`).
- **Sample of 10 through run_check.sh** (run concurrently).
  - PASS: check_b19_locomotion, check_b27_story_guidance, check_b28_batting, check_community, check_festival_closure, check_traffic_spacing, repro_college_heightmap.
  - Start but fail for real reasons: **check_traffic** (39 overlapping footprint samples, 3 pairs), **check_crowd** (perf budgets, measured with 10 Godot processes running, so not a clean timing; it also ran past 300 s), **check_b35_integration** (still running at 300 s; it took ~317 s in b35).
  - These are recorded in docs/TEST-SUITE.md.

## Rebake

- **Yes.** The world_builder.gd fix lives in cached data (`_parked` is in the build cache), and world_builder.gd is a manifest input, so build_release's manifest assert would have failed without one.
- I ran `tools/with_data_guard.sh --write -- python3 tools/bake_launch_cache.py --write` twice:
  - The first bake had only half of the fix (`_in_keep`). The probe still showed 0 cars, because of the `_free_spot` footprint.
- Final bake: Basic 17.85 / Low 20.05 / High 25.12 / Ultra 25.11 MiB. COMPACT_CACHE verified=4, 92.2 → 52.8 MB.
- The manifest matches the source again (0 mismatches).
- The b399 proof build ran before this rebake, so the next real release build will be the first on the rebaked cache.

## Files

- tools/build_release.py
- tools/check_content.py (restored and updated)
- tools/repro_college_heightmap.gd
- tools/probe_west_mcdowell_pixels.gd
- game/world/world_builder.gd
- game/interact/swim.gd
- game/content/content.gd
- game/data/bootstrap/* (rebake)
- data/npc/npcs.json, data/activities/quests.json, data/activities/cutscenes.json, data/events/events.json, data/neighborhoods/profiles.json
- docs/TEST-SUITE.md

## Leftovers

- check_traffic overlap failure (3 car pairs), unowned.
- check_crowd perf should be re-timed on the Mac or an idle box.
- check_b35_integration needs `--timeout=600`.
- From the suite checkpoint, not touched here: the zoo gate x mismatch (zoo.gd 1177.4 vs landmarks 1176.1) and the check_business_names food_truck hash.
- 18 orphaned dialogue nodes for ambient NPCs (harmless; listed as NOTEs by check_content).
- data/activities/restaurants.json is still the 609-entry superset by design. Re-running osm_to_world would put all 609 into the game copy.
- /tmp holds five old Android stage dirs from earlier rounds (srs-b33…-android-stage, several GB of RAM-backed tmpfs). I left them because they are not mine; they can be deleted.

## New mechanics invented

None.
