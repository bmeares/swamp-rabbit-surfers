# Checkpoint: performance, load time, memory (2026-09-26)

Owner this round: world_builder.gd, env.gd, golden_hour.tres, world/*.gdshader, terrain.gd, main.gd, menus.gd (loading
bar, Quit), crowd/**, npcs.json (outfit_style), project.godot (rendering), check_world / check_crowd / check_all /
render_stills, tools/check_perf.sh (new). Outside my list, edited because the brief or the coordinator asked (all
small, listed under "Edits outside my files"). Nothing committed.

Reference box: M1 Mac Mini (Metal). Measured with `tools/render_stills.gd` under `/tmp/srs-mac.lock`, stills and
`frametimes.json` in `build/renders_perf/<round>/`. Before: `base_fp` (HEAD dff8f49, instrumented, Forward+) and
`build/renders_merge/mobile`. After: `r16_fp` (Forward+, High) and `r16_mob` (Mobile renderer, Low), `r15_mobHigh`
(Mobile renderer, full High world).

## What the old numbers meant (profile first)

- `cpu_ms` in the earlier frametimes was `TIME_PROCESS + TIME_PHYSICS_PROCESS`. Those monitors are the **maximum over the
  last second** (Godot main.cpp), not a frame's time: the "97 ms of CPU" were streaming hitches, averaged. render_stills
  now measures per frame with marker nodes at the lowest / highest process priority (`proc_ms`, `phys_ms`), the
  viewport's render CPU time, `max_ms` and p95, and has `--ablate=<poses>` (one feature at a time off: SDFGI, SSR, SSAO,
  volumetric fog, glow, shadows, cascades, foliage, trees LOD0, cards, buildings, props, streets, terrain, lights,
  window overlay, FSR, half resolution, each script system). Script time per frame was 1-3 ms; the frame was GPU.
- The Mac's game window stays 1280 x 720 on its 1920 x 1080 screen (fullscreen from an ssh launch does not take), so
  every earlier round (and this round's first ten) measured 720p. `--target-height=1080` renders 3D at 1080p on
  whatever window there is: the final numbers below are 1080p.

## Frame rate (fps, 120 frames after the pose has streamed in; **bold** = under 60)

| pose | before F+ 720p fps / draws | after F+ High 1080p fps / p95 ms / draws | before Mobile 720p fps | after Mobile Low 1080p fps / p95 ms / draws | Mobile High 1080p fps |
|---|---|---|---|---|---|
| falls_park_lawn | **24.0** / 1113 | **56.2** / 19.2 / 448 | 84.6 | 89.0 / 13.0 / 349 | 61.5 |
| hero_furman_night | 63.3 / 689 | 76.3 / 14.3 / 179 | 110.7 | 115.1 / 10.6 / 104 | 86.5 |
| hero_hampton_dusk | **49.9** / 337 | 71.4 / 15.1 / 155 | 109.4 | 113.7 / 10.7 / 109 | 82.1 |
| hero_hyatt_night | **41.7** / 562 | **58.5** / 18.2 / 230 | 100.5 | 103.9 / 11.6 / 151 | 66.2 |
| hero_ruin_golden | **33.9** / 1028 | 72.5 / 15.8 / 198 | 107.3 | 114.8 / 10.6 / 135 | 85.4 |
| hero_sirrine_friday | **39.6** / 945 | **59.5** / 17.8 / 254 | 102.1 | 106.3 / 10.8 / 126 | 66.6 |
| main_street_crosswalk | **27.2** / 1345 | **57.9** / 18.5 / 262 | 84.6 | 94.5 / 11.9 / 243 | 61.6 |
| main_street_day | **30.3** / 896 | **53.3** / 20.8 / 433 | 88.1 | 86.8 / 13.7 / 370 | 60.9 |
| main_street_night | **26.0** / 905 | **47.6** / 22.6 / 400 | 88.4 | 95.9 / 11.7 / 260 | 61.6 |
| paperclip | **28.5** / 1047 | **58.7** / 18.0 / 319 | 93.4 | 104.8 / 10.9 / 208 | 64.6 |
| paris_mountain_golden | **31.7** / 1051 | 70.7 / 16.6 / 175 | 105.4 | 113.9 / 10.8 / 107 | 81.6 |
| title_screen | **27.6** / 799 | 69.3 / 14.8 / 469 | 114.9 | 120.2 / 9.0 / 406 | 101.7 |
| title_vista | **27.7** / 769 | 69.2 / 15.4 / 443 | 110.8 | 114.5 / 9.6 / 382 | 86.4 |
| trail_code_summer | **26.4** / 648 | 60.5 / 17.2 / 262 | 94.8 | 101.8 / 11.2 / 201 | 68.6 |
| trail_furman_summer | **30.0** / 963 | 72.5 / 15.0 / 267 | 111.5 | 115.6 / 11.4 / 132 | 77.8 |
| trail_snow_winter | **49.6** / 510 | 75.5 / 14.4 / 172 | 105.1 | 109.2 / 11.0 / 127 | 86.0 |
| trolley_downtown | **28.7** / 980 | **55.6** / 19.4 / 355 | 88.7 | 96.5 / 11.7 / 315 | 62.8 |
| unity_park_paving | **16.6** / 1317 | **59.2** / 18.0 / 325 | 75.7 | 97.6 / 11.8 / 280 | 66.2 |
| unity_park_trail_summer | **21.4** / 1343 | **55.1** / 19.6 / 379 | 74.1 | 97.0 / 11.6 / 243 | 62.1 |
| unity_reedy_spring | **23.3** / 774 | **54.0** / 20.6 / 276 | 91.6 | 102.8 / 11.1 / 223 | 65.5 |

Summary: Forward+ at the old settings ran 17-63 fps at 720p; now High runs 47.6-76.3 fps **at 1080p** (at 720p it
ran 53-80, the last 720p round r12/r9), 11 of 20 poses still under 60 (47.6-59.5: the city and the parks). The Mobile
renderer at the Low tier (phones, the Iris Xe laptop class) runs 86.8-120 fps at 1080p on every pose; the Mobile
renderer with the full High world holds 60.9-101.7 on every pose. Draw calls: max 1345 -> 469 (F+), 406 (Mobile).
p95 frame times are within ~1.3 x the mean in every settled pose (the old 100+ ms p95 were streaming stalls).

### Where Forward+ High still spends it (ablations, 1080p, `r13`/`r14`/`r15`)
Nothing single: at Main St by day, all foliage off gives +8 fps at native 1080p, shadows off +17 %, the LOD0 trees
(alpha-tested leaf cards within 30 m) +20 %; FSR 1 at 75 % +25 %. The M1 is pixel- and alpha-test-bound in
Forward+ (its depth prepass runs every leaf card's discard); the same scenes on the Mobile renderer are 1.2-2 x faster.
The two options to close it (Bennett's / Fable's call, not taken here):
1. **High on the Mobile renderer on desktop** (Ultra stays Forward+). Measured: every pose 60.9-101.7 fps at 1080p with
   the full world; by day the stills are indistinguishable (High already has SDFGI / SSR / SSAO off; volumetric fog
   shafts are lost). But at night the Mobile renderer lights a mesh with at most 8 omni lights, so a whole tile of
   streets (one mesh) shows only a few lamp pools: `r15_mobHigh/main_street_night.png` against
   `r15_fp/main_street_night.png`. Fix before switching: street meshes per 64 m (4 x the street draws, still cheap on
   Mobile) so each piece sees <= 8 lamps. `env.renderer_for()` already maps a tier to a renderer (Low -> Mobile).
2. Forward+ High at FSR 60-65 % with trees LOD0 to 20 m: probably 60 in the city, visibly softer.

## Load time

| | before | after |
|---|---|---|
| launch to title, M1 Forward+ | 53.9 s | **17.6 s** |
| launch to title, M1 Mobile renderer | ~75 s (brief) | **17.6 s** (Low), 18.4 s (High world) |
| Continue to playable (title -> rider, the place round the rider streamed in), M1 | (blocking tile builds, minutes on Bennett's laptop) | **1.5 s** F+ High, **2.1 s** Mobile Low (cold tile cache), 5.6 s Mobile High |
| build stages, this box (headless) | 80.5 s: buildings 26.2, scatter 18.7, stream 8.0, terrain 6.9, json 4.5, mills 4.2, filter 4.1 | **25.4 s**: buildings 9.8, scatter 4.0, stream (first ring) 3.0, filter 2.1, ribbons 1.9, furniture 1.5, terrain 0.9, json 0.2 |

Targets were 8 s (Forward+) / 12 s (Mobile) to the title: not reached. What is left is the global build (the house
pass: `_house` 5.8 s of the buildings stage, `_fbd` 1.7 s; see "Left").

## Memory

| | before | after |
|---|---|---|
| mobile tier (`check_world -- --mobile`), static / resident peak | 896 / 1186 MB (budget 950 / 1200) | **689 / 950 MB** (budget now **800 / 1000**) |
| High (`check_world`), static / resident peak | 1637 / 1850 MB | **1215 / 1393 MB** |
| Mac render run, peak resident (F+ / Mobile) | 2.09 GB / - | 1.29 GB static, 1.8 GB resident (F+) / 0.96 GB static (Mobile Low) |
| triangles near the Liberty Bridge (High estimate) | 3.87M | 2.82M (budget 4M) |
| Android pack (`--export-pack Android`, this tree) | 1008 MB (last release) | **1183 MB**: music pool 145 -> ~72 MB with the Android exclude, the rest is content added since (downtown assets 65 MB, wardrobe riders, tree inventory) |

## What changed

### CPU / streaming (world_builder.gd, crowd/, wildlife.gd)
- **Lazy canopy forest**: no 2.4M-cell loop and 789k transforms at load; each tile generates its trees when it streams
  in (seeded by the tile key), adds them to `tree_spots` once, colliders with the tile. `forest_data(c, r)` gives a
  region's trees for checks.
- **Budgeted streaming** (`STREAM_BUDGET_MS` 4 ms, `pump_budget_ms`, `_pump` / `_step`): tiles within 300 m (the first
  ring) build at once; the rest are queued and built a few items a frame; every heavy emitter (ribbons, polygons,
  boxes, colliders, MultiMesh cells, forest cells, the commits) returns follow-up items after 2.5 ms, so no item stalls
  a frame (the worst step fell from ~100 ms to ~10 ms). glbs load on a worker thread (`load_threaded_request`) and
  instantiate at most 2 a call.
- **Tile mesh cache** (Bennett): after a tile's first build its geometry meshes (streets, trail, shoulders, river,
  banks, water, box buildings, painted codes) are saved one a frame to `user://cache/tiles/<md5 of the data files, the
  builder, CACHE_VER, version, tier>/`; a cached tile loads them instead of running those emitters (r16: 1,327 tile
  builds from cache). Off headless and on servers; stale sets are deleted.
- **MultiMesh buffers** written at once (`multimesh.buffer`), not `set_instance_transform` per instance.
- **Build hot loops**: spatial indices for storefront frontages (`_seg_index` / `_facing`, was ~14 s), house fronts,
  mills, Main St lamps; ring search in `_road_dir`; cached falls / landmark inverses, style orders, kit collision boxes,
  a storefront counter; threaded Terrain3D region prep and lazy far-field meshes (terrain 6.9 -> 0.9 s).
- **Binary footprints** `game/data/buildings.bin` (written by `tools/osm/osm_to_world.py write_buildings_bin`), read
  as packed arrays; a Dictionary per footprint only where a stage needs one (json 4.5 -> 0.2 s, ~120 MB less at peak).
- **Pre-cut control regions** `game/data/control_4m_regions.bin` (pipeline `write_control_regions`): terrain.gd reads a
  region's blob when it streams in.
- **Crowd**: identity comparisons (`is_same`: Dictionary `==` compared every field, O(n^2)), agents drawn as cards move at
  half rate, ground re-sampled per 0.75 m, cached crossings, bones posed only on the visible LOD within 70 m; traffic
  out of sight at a third of the rate, wheel bones cached. Crowd logic 4.6 -> 3.3 ms in the proxy's busiest stretch.
- **Wildlife** pools fill 3 glbs a frame from the title on (64 glbs were instantiated before the title).
- `trees_near()` (64 m grid over `tree_spots`) for wildlife perches, squirrels, hammocks and tree shake: the old scans of
  every tree were ~100 ms hitches once the forest joined `tree_spots`.

### GPU / tiers (env.gd, world_builder.gd, project.godot)
- **Tiers Low / High / Ultra** (`env.TIER_FX`; Medium dropped). Ultra = the old look (SDFGI, SSR, full SSAO,
  volumetric fog 64^3, 4 cascades to 500 m, 4096 atlas, MSAA 2x, DOF, trees LOD0 80 m / LOD1 190 m, lamp-lit trees).
  **High** (default): no SDFGI / SSR / SSAO (ambient x1.35 and sky share 0.5 stand in), volumetric fog 48^2 x 32 to
  180 m, one orthogonal shadow map over 80 m (2048), FXAA, **3D at 75 % with FSR 1 at 1080p and above**, trees LOD0 to
  30 m / LOD1 to 110 m / impostors to 380 m, foliage casting shadows only from the LOD0 tier through a LOD1
  shadows-only twin, terrain not casting. **Low**: the mobile-tier world (density 0.5, impostors from 90 m), one
  orthogonal shadow to 60 m, FSR at 80 %, and on desktop the **Mobile renderer** from the next launch
  (`user://renderer_override.cfg` via `application/config/project_settings_override`).
- **First launch**: an integrated GPU that is not Apple silicon (Iris Xe, UHD, AMD APUs) gets Low at once and the game
  restarts onto the Mobile renderer before any build (~2 s); others keep High and a 2 s frame-time probe after the
  title picks High or Low (Ultra by hand). Settings has the three-item dropdown.
- **Draw calls**: one impostor-card MultiMesh per species and cell (was per species x age), LOD1 mid tier and shadow twins
  merged per species (ages scaled to height); cards end at 380 m on High.
- **Night**: below Ultra the trees sit on visual layer 2, which the lamp / cobra / porch pools do not light (lamp light
  through the leaf cards was 13 ms of the Mobile renderer's Main St night; sun and moon still light them). Lamp pool 32
  lights (was 48) to 120 m.
- Sky radiance updates incrementally below Ultra (the sky shader's TIME re-rendered the cubemap every frame).
- Landmark glbs draw (and load) to 675 m on Low (was 900); foliage and props textures cut to 512 px on Low (`_mob` cap).

### Load, progress, quit (main.gd, menus.gd)
- `build()` ends with the first ring; the title shows while the rest streams. **Continue / New game** keep the loading
  screen (with the real progress bar) until the tiles within 450 m of the rider are built, pumping 24 ms a frame, at
  least 1 s, at most 20 s. The loading bar reads `world.load_progress` (stage shares re-measured) or, on Continue,
  `world.ring_progress()`.
- **Quit** (menu and window close): saves, then ends the process at the OS level on desktop (`OS.kill` on its own pid),
  no world teardown.
- New game keeps the wardrobe's `save.appearance` (coordinator); the Cafe "Wear:" buttons and `set_outfit()` are gone.

### Memory
Index-based footprints, packed segment / carriageway grids after the build (`_pack_grids`, ~90 MB of Arrays of
Variants before), packed box specs (`_pack_boxes`), 64 m cells for the building / carriageway grids, tighter segment
registration, lazy building trimesh colliders (made when a rider comes within 300 m), a half-resolution canopy raster on
Low, lazily read control blobs, only the card impostor atlases loaded, 512 px foliage / prop maps on Low.

### Headless proxy and the manual gate
- `check_world` **frame proxy**: a rider rides 8 m/s down Main St, past Falls Park and out the trail for 1,800 frames with
  the Crowd autoload active (a stand-in main), the world streaming; script time per frame (every node's process +
  physics between marker nodes) must average under 4 ms: **3.76 ms** (p95 8.2, max 29.6) on this box; `-- --proxy`
  runs only it. Also printed: crowd sections and the slowest world steps.
- `tools/check_perf.sh` (run **on the Mac**; README "Checks"): Forward+ on High and the Mobile renderer on Low, every
  pose, 3D at 1080p, under the render lock; fails under 60 fps, warns on launch-to-title over 8 s / 12 s. With today's
  numbers it **fails on Forward+** (the 11 poses above) and passes on Mobile.

## Polish in my files

- **Title vista** (`main.TITLE_CAM` over Codex's menu_vista.json): 66 m downstream and 20 m up over the gorge, looking up
  the Reedy: pools, ledges and the cascade under the Liberty Bridge masts, the lawns, downtown and the river beyond
  (was 1.75 m over the rail with the white sheets filling the frame). `falls_water.gdshader`: its "thickness" read its
  own prepass depth (an opaque material) and lit every pool as white lace: now flat teal pools with soft patches, the
  drops ~35 % white streaks over a tea-dark sheet, a white lip where a reach tips over; `whitewater.gdshader` sheets
  thinner and dimmer; glints sparse on both waters; the granite ledges' material is grey-brown with a soft rim (read
  as black slabs).
- **Terraces**: `tools/osm/osm_to_world.py river_carve` measures bank distance exactly from the river line and the mapped
  water (it was an EDT of the rasterized channel: a sawtooth along every diagonal reach), a rounded toe, a smooth-min into
  the natural ground, the water level smoothed along the river (40 m) and across bends, the flat channel 7.5 m half
  width (the 14 m ribbon no longer climbs the bank). check_terrain: median bank 4.38 m.
- **Box buildings**: `world/building.gdshader` (new): every footprint without a kit module is a colour block with a
  darker plinth, a light parapet cap, a centred window grid (glass with a sky sheen, frames and sills), a shopfront band
  on every third tall one, a tar roof (Main St, the Paperclip and Furman stills).
- **Trolley stops**: main.gd calls `place_trolley_stops` once the crowd's trolley exists; `trolley.stop_points()` puts
  the Main St stops on the kerb (`world.main_hw_at() + 0.6`).
- **outfit_style** in npcs.json (both copies) for the six Bike Taxi drivers (biketaxi), the trolley driver (trolley),
  the barista (June Okafor), the gardener (Hattie Sims) and the Furman students (Priya Natarajan, Quinn Delgado);
  crowd.gd `rider_outfit()` gives the cab riders their kit; check_crowd asserts them.
- Also landed before the coordinator trimmed them to the next world-content round (all asserted in check_world): the
  Vardry McBee statue on the Main St sidewalk by the courthouse (landmarks.json, 34.849783 N, -82.399269 W, facing the
  street), the nine Mice on Main at storefront bases between the Hyatt and Court St, Hampton Station's courtyard tree
  pits planted (layout `trees`), S Main's Reedy bridge without parking stalls (a plain two-way street there), the Main
  St curb extensions start at the junction patch's edge (the grey sliver at (149.2, -461.6)).
- Loading stills `game/ui/loading/{unity_reedy_spring,trail_tunnel_summer,falls_park_lawn}.png` regenerated from
  `r16_fp` (1920 x 1080, palettized, 0.77-0.91 MB).

## Hand-offs applied (other agents)
- Tree inventory (terrain agent): `tools/bwg/handoff_world_builder.py --inventory` applied (21,336 city trees placed
  first). `INV_CLEAR` 6 -> 3 m: at 6 m no synthetic tree stood 3-6 m from a real one, so no hammock pairs by the Cafe.
- Music (coordinator): Android `exclude_filter` drops fragments 7-12 of each set; music.gd drops manifest entries whose
  file is missing. Android pack 1183 MB (above).

## Edits outside my files
`tools/osm/osm_to_world.py` (buildings.bin, control regions, river carve), `game/data/*` (regenerated; landmarks.json
McBee), `game/world/wildlife.gd`, `game/content/content.gd` (nearest tree via the grid), `game/interact/touch.gd`
(same), `game/audio/audio.gd` (`on_road` through the packed grid), `game/audio/music.gd` (missing fragments),
`game/export_presets.cfg` (Android exclude only), `tools/check_env.gd`, `tools/check_ui.gd` (three tiers; the title
pose from main.TITLE_CAM), `tools/check_content.py` (role outfits allowed), `tools/check_interact.gd` (sit wait), `tools/check_first_five.gd` (the hammock pair: with the inventory's trunks beside the rider,
every swept test failed and the first "clear" pair was 375-498 m out of lamp range; now the nearest pair within 200 m
with a clear ray), `README.md` (the gate). `main.wear()` stays: `tools/check_activities.gd` (not mine) calls it.

## Suite
Full `bash tools/check_all.sh` after the last edit: **ALL PASS** (26 steps, 18 min 22 s). The run before it stopped at
`content` (tools/check_content.py's outfit list lacked the NPC library's role outfits: added) and, after that fix, at
`audio` (bus_door / church_bell_noon not played; passed alone twice and in the rest of the suite: load flake, as in the
roads round) and `interact` (`sit`: the check read `seated` exactly two frames after the press; the sit lands a frame
later now that glbs load on threads; it waits up to 10 frames). check_first_five, check_world (frame proxy 3.76 ms),
world_mobile (950 MB, budget 1000) and check_crowd (outfits) pass.
`tools/check_perf.sh` (manual, Mac) would fail today on Forward+ High (11 poses under 60 at 1080p).

## Left
- **Forward+ High at 1080p on the M1**: 11 of 20 poses 47.6-59.5 fps. Options above (High on the Mobile renderer with
  split street meshes, or a lower FSR scale); both are a look / design decision.
- **Launch to title** 17.6 s on the M1 (targets 8 / 12 s): the global build. Next: the house pass without a Dictionary per
  footprint and without re-deriving its style loop per lot; or cache the whole build's data per data hash (needs the
  deferred emitters stored as data, not Callables).
- The Iris Xe laptop itself is unmeasured: the Low tier on the M1 has 1.4-2 x headroom at 1080p (86.8-120 fps); Bennett's
  Lemur Pro is the check. Continue there should be a few seconds (the ring at 24 ms a frame).
- Shader / pipeline warm-up: nothing added; Godot 4.7's ubershaders + pipeline cache and the streaming budget left no
  pose with a max frame over ~1.6 x its mean once settled. A teleport still builds its first ring at once.
- Steep carved banks still show 4 m terrain facets at 0.6 m/m (title vista, lower left); a gentler BANK_SLOPE would widen
  the channel into the lawns.
- A pale concrete polygon lies on the trail at a Unity Park junction (`r9_fp/unity_park_trail_summer.png`): the
  world-content round.
- The trees under the Low / High tiers are not lit by street lamps at night (a stylistic cost of the night fix).
