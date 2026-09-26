# Checkpoint: pack size, Ultra on 8 GB, falls pool, build cache, signs, photo check (2026-09-26)

Owner this round: game/** and tools/**. Nothing is committed. Ultra (task 2) ran as a forked sub-agent on the Mac
(env.gd, menus.gd Settings + loading screen, check_env, check_perf.sh, render_stills.gd timing); the rest is mine.

## Result

- **Suite:** `bash tools/check_all.sh` on the final tree: **ALL PASS, 26 of 26** in 20 min 22 s (osm, content, quit, presets,
  env, terrain, assets, world, world_mobile, player, camera, movement, rider, economy, flyball, map, activities, ui,
  wildlife, first_five, audio, interact, events, net, weather, crowd)
- **Linux pack 1,465 -> 932 MB, Android APK 862 MB** (target: Android under 1.0 GB, Linux near 1.0 GB).
- **Ultra Continue 362 s -> 5 s** on the 8 GB M1 (a loading-screen redraw loop, not memory); Ultra now needs 12 GB of RAM.
- **Warm launch to title 9.8 s -> 7.2 s** on the M1 (High, Mobile renderer): the build cache is read, unpacked and
  hashed on worker threads, 317 ms left on the main thread (was about 850 ms).
- **Falls pool:** the invisible floor over the plunge pool was Terrain3D's stale dynamic collision; fixed, and asserted
  at the title and at the pool, with swimming checked at three drops under the Liberty Bridge.
- **Signals from data:** 416 junctions carry an OSM `highway=traffic_signals` node, 126 more are arterial crossings,
  151 downtown; stop signs only at residential / tertiary junctions. None on a carriageway or the trail.
- **Photo check:** waits on photo mode's `eased` signal; the other flake (the title still up) is gone.

## Found on the way

- **`tools/build_release.sh` never linked `game/assets/v2/downtown` or `game/assets/v2/external/*`** into the build
  worktree (a hard-coded list). The 7b85ab4 builds in ../srs-build have no downtown model and none of the external
  CC0 content (shrubs, birch, props, deer, fox, dog breeds): their 1.26 GB / 1.15 GB were measured without 200 MB of
  it. The script now links every directory under `game/assets`. `SRS_BUILD_TREE=1 tools/build_release.sh ...` exports
  the live working tree into `./build/` (uncommitted edits included), and every build prints the pack by category
  (`tools/pack_report.py`).
- **A 22-hour-old orphaned `check_first_five` co-op friend process** (parent 1, 98% CPU, 12 GB RSS) was loading this
  box. I stopped it. It probably explains the "under box load" photo flake and slow suites of the last rounds.
- **A historic marker stood in the plunge pool** (the Falls Park / Liberty Bridge marker went 18 m east of the shared
  origin), 2 m over the water. The two falls markers now go to the bank-top lawns (falls-local x = +-34 m).
- **A hidden wildlife spawn's log collider sat at the world origin**, 4.1 m over the pool under the bridge (spawns wait
  there hidden). Wildlife glbs no longer keep physics bodies. Sliders' logs no longer use the uncut heightmap inside
  the falls footprint.

## 1. Pack size

Measured with `tools/pack_report.py` (reads the .pck / .apk, maps `.godot/imported` back to sources). "Before" is the
live tree at 7b85ab4 exported as a Linux pack (1,465.5 MB: what a correct 7b85ab4 build holds). The shipped 7b85ab4
Linux pack was 1,264 MB and the APK 1,148 MB, both without downtown and external (see above).

MB per category (`.godot/imported` counted under its source; the APK sizes are the zip's stored sizes):

| category | Linux before | Linux after | Android 7b85ab4 APK | Android after |
|---|---|---|---|---|
| v2/landmarks | 351.9 | 286.6 | 351.8 | 286.6 |
| v2/foliage | 229.3 | 162.3 | 229.1 | 162.1 |
| v2/buildings | 208.4 | 61.2 | 208.2 | 61.0 |
| v2/external | 183.8 | - | - | - |
| v2/audio/music | 157.8 | 157.8 | 89.9 | 89.9 |
| data | 157.1 | 114.3 | 122.2 | 93.1 |
| v2/props | 57.6 | 32.4 | 57.5 | 32.2 |
| v2/npc | 22.1 | 22.1 | 22.1 | 12.7 |
| v2/downtown | 19.5 | 19.5 | 0.3 | 17.0 |
| v2/roads | 18.9 | 18.9 | 18.9 | 18.9 |
| v2/vehicles | 18.6 | 17.6 | 18.6 | 17.6 |
| v2/audio (effects, ambience) | 13.4 | 13.4 | 12.6 | 12.6 |
| v2/rider | 7.4 | 7.4 | 7.3 | 7.3 |
| v2/wildlife | 5.2 | 4.6 | 5.2 | 4.6 |
| ui (loading stills, fonts) | 3.9 | 3.9 | 3.9 | 3.9 |
| code, scenes, other | 3.7 | 3.7 | 3.7 | 4.4 |
| assets/models (v1) | 2.1 | 2.1 | 2.1 | 2.1 |
| v2/vista | 1.6 | 1.6 | 1.5 | 1.5 |
| v2/sky | 1.5 | 1.5 | 1.5 | 1.5 |
| addons | 0.2 | 0.2 | 0.2 | 0.2 |
| apk: other | - | - | 1.0 | 1.6 |
| apk: engine + libs | - | - | 29.1 | 29.1 |
| **total (file)** | **1,465.5** | **932.2** | **1,148.0** (no downtown / external) | **862.3** |

What was cut:

| cut | Linux MB | how |
|---|---|---|
| duplicate textures across the Codex kits | 309 | `tools/dedupe_textures.py`: 425 byte-identical pngs in 89 groups (58 modules shared one normal map, one emissive, one ORM). glb image uris point at one canonical png (original kept in `extras.srs_uri`; `--restore` undoes it), the copies' `.import` is `importer="skip"`, `game/data/texture_alias.json` maps them for code that derives texture paths (`TexAlias.of()` in `game/world/tex_alias.gd`: `_has`, emissive / impostor / road loads, content bus, traffic). Canonical = the copy in the highest-cap directory (landmarks 2048), so nothing loses resolution. `check_assets.sh` runs it before the import, so new Codex drops are deduped too. Also one GPU texture instead of up to 58 in memory. |
| `assets/v2/external/**` | 184 | the CC0 staging pool: `tools/external/install.py` copies what is used under our ids; nothing loads from `external/` at runtime. Export filter. |
| `data/buildings.json` | 26 | fallback when `buildings.bin` is missing (check_world still reads it from the tree). Export filter. |
| `data/control_4m.bin` | 17 | fallback when `control_4m_regions.bin` (pre-cut per region) is missing. Export filter. |
| `assets/v2/pipeline/*` | 0.1 | Codex probe files. |
| Android: `data/aerial_2m_core.*` | 5 | the 8 m aerial stays; terrain.gd and the map skip the core when it is absent. |
| Android + iOS: LOD0 of 6 adult NPC libraries (slim / athletic / sturdy x male / female) | 9 | `content.npc_glb()` falls back to the library's LOD1 (8k tris) at every distance; average_* keep LOD0. |

Not cut, and why:
- **Unused assets:** a static audit (code + catalogs) and a `--verbose` load log of check_world High + Mobile found no
  large dead glb set outside `external/`. `props/trail_counter.glb` is dead (counters removed) but check_assets still
  asserts it (0.2 MB). The v2 statues (`statue_charles_townes`, `_joel_poinsett`, `_shoeless_joe`,
  `sterling_high_memorial`, 7 MB) are never loaded: the landmarks still use the v1 `statue_bronze` (a content gap, not
  cut).
- **v1 glbs (`assets/models`, 2.1 MB):** the v2 override does not always apply: `statue_bronze`, `statue_max_heller`
  and `trash_can` load at runtime, and the rider / vehicle / kit fallbacks point there. Kept.
- **Oversized flat maps:** `tools/texture_imports.py` already imports flat maps at 256 px and uniform-block atlases at
  a quarter; nothing new.
- **Loading stills:** all three are under 1 MB (0.77-0.91 MB).
- **Landmark normal maps at 2048 (124 MB)** would be the next lever (1024 saves ~90 MB) but they are the heroes'
  surface detail at 1080p; not needed for the targets.
- **Music (158 MB desktop / 90 MB Android)** unchanged.

## 2. Ultra on 8 GB machines

Profiled by a forked sub-agent on the M1 Mac mini (8 GB), Forward+ Ultra at 1080p, runs
`build/renders_pack/u0_base` .. `u7_gated` (Mac-side runner /tmp/run_prof.zsh samples swap, page-outs and CPU).

- **Cause:** Continue took 349-362 s because the loading screen's `_loading_tick` (`ui/menus.gd`) forced a full 3D draw
  (`RenderingServer.force_draw`, 0.6 s or more on Ultra) on every node added to the scene, throttled only to 33 ms.
  Streaming adds thousands of nodes a frame on Continue, so single process frames took 80-110 s (u0: 349 s for 90
  frames). A stack sample of the long frames showed the main thread issuing draws and waiting on the GPU inside a
  script call.
- **Not the cause:** swap (swap-ins flat), shader compilation (the compiler sat at 0% CPU), SDFGI (Continue still
  212 s with SDFGI off, with two 80 s frames).
- **Fix:** the loading screen forces a draw only in its first 0.5 s (the fullscreen resize clears the back buffer) or
  while the main loop is blocked (no process frame for 150 ms, as in a first-launch world build), and the throttle
  stretches to the cost of the last forced draw.

| M1, 1080p | before | after |
|---|---|---|
| Ultra Continue to play | 349 s (u0), 362 s (f5) | **4.7 s (u4), 5.1 s (u6)** |
| High (Mobile renderer) Continue | 5.6 s (perf round) | **1.9 s (u5), 1.8 s (k2)** |
| Ultra fps (title / Main St day / night) | 14 / 14 / - | 14 / 15.5 / 13.7 (GPU-bound, unchanged) |
| Ultra peak memory footprint | 4.26 GB | 4.27 GB |
| High (Mobile) peak memory footprint | - | 3.46 GB |

- **Memory:** Ultra fits in 8 GB only just: the system sits at 16-20% free, the process is mostly compressed (0.4-0.7 GB
  resident of a 4.3 GB footprint) and about 5,000 pages (80 MB) swap out during a run. High sits at 34-39% free with
  no swap-outs. And Ultra draws 13-15 fps on the M1's GPU whatever the SDFGI setting (18 with SDFGI off).
- **Decision: Ultra needs 12 GB of RAM** (`env.gd` `ULTRA_MIN_GB`, `ultra_ok()`, `effective_quality()`): below it a
  saved or chosen Ultra runs High and the Forward+ override is not written; a machine reporting ~11.6 GiB counts as
  12 GB; unknown memory allows Ultra. Settings disables the Ultra item and says "Ultra needs 12 GB of memory; this
  machine has 8 GB, so it runs High." `--ultra-any-ram` (user arg) lifts the gate for measurement runs;
  `tools/check_perf.sh` passes it. `check_env` asserts the gate at 8, 11.6 and 16 GB. On the Mac, a run without the
  flag loaded High (u7, 78 fps title).
- `render_stills.gd` samples Continue frames: a `CONT` line every 5 s and `continue_frames` in `frametimes.json`.

## 3. Falls pool

- **Cause:** Terrain3D's dynamic collision (`collision_mode` 1, shapes round its camera) builds shapes on the frames
  after a region loads and does not rebuild them when the control map changes. The falls hole is cut in `build()`
  after the start ring has loaded and the loading bar has yielded frames, so the shapes round the title camera (the
  Liberty Bridge) kept the uncut heightmap: 1,586 points of the pool 0.2-5 m under an invisible floor (2-4.5 m over
  the water). It lasted until the camera crossed a shape cell, which the title camera never does, and a Continue that
  spawns near the bridge can stay inside the same cell. That is also why "there was no swim volume under the bridge":
  the pool volume (falls-local |x| < 18, -40 < z < 10, the glb's water exactly) was there; the rider stood on the
  floor above it and never went under the surface.
- **Fix:** `terrain.gd` `_collide_rebuild()` (`Terrain3DCollision.update(true)`) after every `hole()` and after
  `stream()` re-cuts the holes in newly loaded regions.
- **Also:** the historic marker in the pool and the hidden wildlife log at the origin (above).
- **Check (`check_interact` `falls_pool`):** at the title, before any rider exists, and again at the pool: no collider
  0.2-5 m above the pool water inside the pool box except the falls glb's own banks; dropped 3 m over the water at
  falls-local z = 6 (the plunge pool), 0 (under the bridge deck) and -12, the rider swims within 0.8 s each time.
  With the rebuild disabled the check fails (1,586 blockers at the title), so it guards the regression.

## 4. Build cache

| M1, High (Mobile renderer), warm | before (a16) | after (k2) |
|---|---|---|
| file on disk (zstd) | 52.9 MB | 52.1 MB |
| unpacked state | 162.0 MB | 133.9 MB |
| main thread: md5 of the data files | ~120 ms | 0 (worker, 120 ms, under the terrain setup) |
| main thread: read + unpack | 520 ms | 0 (worker: read 15 + unpack 387 ms, under the landmark / json / KGMU stages) |
| main thread: decode + replay | 330 ms | 317 ms (decode 297, replay 20) |
| **launch to title** | **9.8 s** | **7.2 s** (includes the loading-screen redraw fix) |

- The "162 MB" in CHECKPOINT-world was the unpacked size; the file was already zstd, 53 MB.
- `_bc_start()` at the top of `build()` hashes the data on a WorkerThreadPool task; `_bc_open` waits for it (the
  landmark stage needs the path) and starts the read + unpack task; `_bc_load` waits for that. `bc_stats.loaded`
  prints what the main thread still paid.
- The road / carriageway grids are packed before the save (`_pack_grids()`, which the build did after the cache
  anyway): 39 MB of Variant arrays become flat tables, 28 MB less to unpack, and a warm launch no longer packs them.
- Left: decode (297 ms) walks the containers that hold objects (`_cols`, `_later`, `_specs`); their transform lists
  would have to be split from the objects in the encoding to go further.

## 5. Signs and signals

No sign inventory exists in data/geo or the SRA/BWG exports, but `data/geo/osm_paths.geojson` carries OSM
`highway=traffic_signals` nodes (tools/bwg keeps them as 2-point stubs). `tools/osm/osm_to_world.py` writes them to
world.json `signals` (456 in the bounds, fire-station `emergency` signals left out).

| | before (world round) | after |
|---|---|---|
| signal junctions | downtown only (junctions of two through streets) | 693: 416 OSM, 126 arterial crossings, 151 downtown |
| traffic signal poles | 727 | 2,075 |
| stop-sign junctions | (every residential arm meeting a bigger street, residential 4-ways, T stems) | 6,640 |
| stop signs | 9,108 | 8,131 |
| on a carriageway / on the trail | 0 of 1,241 sampled / not checked | 0 / 0 of all 10,206 (12 dropped off the trail) |

Rules (`world_builder._junction_props`): a junction with an OSM signal node within 22 m gets signals; otherwise every
junction where two arterials meet (primary / secondary / trunk / Main St: 3+ arterial arms, or 2 that are not one
road running straight through) gets them; downtown keeps its rule. Stop signs only where no arm is arterial and no
signal stands: on the residential arms (all arms of a residential 4-way, the stem of a T). Props within 2.6 m of the
trail centreline are dropped. check_world asserts the counts and 0 on a carriageway / trail.

## 6. Photo check

- `photo_mode.gd` emits `eased(to)` when the time-scale tween lands and `postcard_saved(meta)`; `easing()` says whether
  a tween runs. check_interact waits on `eased` (10 s real-time cap) after enter and exit instead of 0.9 s / 0.7 s.
- The other failure seen this round (`Invalid access 'fov' on Nil`, 3 runs of 5 under load) was the title: the check
  called `_offline()` while the title was up or about to be, and photo mode refuses to open over the title. The check
  now waits for the title, measures the pool (above), hides the title, then plays. The zoom line no longer
  dereferences a null camera. 5 of 5 later runs (2 in parallel) passed.

## Stills (Mac mini M1, High on the Mobile renderer, 1080p)

`build/renders_pack/k2_warm/` (warm) and `k1_cold/`:
- `title_vista`: the falls and the Liberty Bridge, residents on the deck, the pool clear.
- `look_signal_osm` (an OSM-signalled junction west of downtown), `look_signal_art` (an arterial crossing without an
  OSM node): a pole on each corner's kerb, heads toward the approach; `look_stop_res`: stop signs at a residential
  junction, on the verge. Nothing in the road.
- `main_street_day`, `unity_commons`, `hero_hampton_dusk`, `falls_park_lawn`, `main_street_crosswalk`,
  `trolley_downtown`: unchanged by the texture dedupe (side by sides in `build/renders_pack/cmp/`).
- Ultra: `build/renders_pack/u0_base` .. `u7_gated` (the fork's runs).

## What is left

- Ultra draws 13-15 fps on the M1 GPU (now gated off below 12 GB); it needs a bigger GPU to profile. Ultra day stills
  right after Continue read dark (SDFGI settling at 14 fps, not verified).
- Build cache decode 297 ms on the main thread (see 4).
- The v2 statues are unused (landmarks still load the v1 bronze statue); `trail_counter.glb` is dead but asserted.
- Rusty's BCycle station, the shrub cap and the leaf-off aerial are unchanged from CHECKPOINT-world.
- Just downstream of the pool (falls-local z -40 to -50) swim.gd's river segments take their surface from the uncut
  heightmap: up to 1.5 m above the pool's water. A swimmer leaving the pool downstream meets that step (not checked in a still).
- The ../srs-build worktree still holds the 7b85ab4 builds without downtown / external; rebuild after the commit.
