# b40 HERO checkpoint (2026-10-07)

Hero-area postcard pass (Falls Park first, then Main St and Unity), plus Bennett's two mid-round requests: floating trail markings, and buildings on the SRT. All stills are Mac M1, Metal, High, 1280x720, rendered by `tools/render_b40_hero.gd` (`--only=` prefixes, `--tint=` mesh finder). Swap was 0.69 GB used of 2 GB on every session. No timings are reported.

## Stills
- `build/b40/hero/before/` (38 shots): Falls, Main St and Unity at HEAD before any HERO change.
- `build/b40/hero/after/` (25 shots): the first pass.
- `build/b40/hero/after2/` (17 shots): the second pass. Falls sightlines are open, the Honor plaza shows and the Liberty glow reads.
- `build/b40/hero/after3/` (12 shots, 17:30): the final state, with the denser understory, the darker plaza mulch, Court Square dressed, CANOPY's trees and no blue quads. Contact sheet: `/mnt/data_pool/srs-scratch/b40/hero/after3_sheet.jpg`.
  - `after3_falls_liberty_night` is black: that camera pose sat inside a crown. The pose is now A(8,140,4) over the river (not reshot). The Liberty glow reads in `after3_falls_below_night`.
  - After after3, the Honor plaza got a concrete apron from the centre to 8.3 m; the glb's 8 m disc was under the terrain and read as a grass hole (not reshot).
- DJI | before | after triptychs: `build/b40/hero/pairs/pair_falls_{bridge_down,drone_dji,liberty_deck}.jpg`.
- Aerial evidence for the SRT building decisions: `/mnt/data_pool/srs-scratch/b40/hero/aerial/` and `aerial_sheet.jpg`.

## Changes (each new look behind a const, `true` = on, pending Bennett's approval)

### 1. Falls Park banks (`FALLS_PLANTING`)
- **Cause of the "flat olive" bank.** The bank below the Liberty Bridge is `falls_core.glb`'s `falls_park_terrain` mesh; `tools/probe_b40_pick.gd` maps still pixels to meshes. b39's lawn overlay *was* applied (use_lawn = true). The real problem was that the bank had nothing on it:
  - `falls_core.glb` has no `garden_N` planting markers;
  - the inventory, park and forest scatters all skip the Falls footprint (`_in_falls`).
- **Fix.** `tools/b40_falls_planting.py --write` generates `game/data/falls_landscape.json`, and `world_builder._falls_planting()` plants it through `_tree` / `_ground` and the round/flowering shrub meshes.
  - Points sit on the glb's grass atlas cells only. They stay off the falls_district paths, the Liberty deck line (trees 11 m off it) and the water.
  - Trees go on steep banks and the river edge. Flat tops stay mown lawn, with a few shade trees beside the walks.
  - A tree is culled if it blocks the view from any of these to the cascade sheets, the granite ledges or the deck: the DJI drone pose, two aerial poses, the Liberty deck, and the S Main bridge.
  - Result: 34 trees (about 24 accepted after the `_tree` checks), 133 shrubs, 735 ferns/grass.
  - The planting uses its own seed and restores `rng.state`, so the rest of the city's scatter is unchanged.
  - `_free_spot` lets this planting into the Falls footprint, including the falls/liberty glb rects (`_falls_plant`).
- `falls_landscape.json` was added to `CACHE_DATA`.

### 2. SRT south of Falls Park
- The 1.9 m V-notch at (-53.5, 155.7) and the 1.4 m step in 3 m at (-63, 138) are now one even ramp. `world_builder._falls_srt_south_grade()` runs after `_path_grade_apply` / `_xing_grade`, before Terrain3D loads.
- Probe profile (`tools/probe_b40_profile.gd`): -7.23 → -4.04 m over 30 m, smooth.
- An attempt in `terrain.gd` was reverted: path_grade's edits are applied later, in world_builder.

### 3. River flat across (`RIVER_FLAT`)
- The 14 m river ribbon used to drape the DEM's cross-section, climbing the banks on narrow reaches (S Hudson St).
- Its level is now the bed plus a third of the depth to the lower bank (0 to 0.9 m), continuous along the river. The banks rise out of it. At Hudson it is flat at 1.7 m, about 3.5 m below the trail.
- `river_level(c, dir)` is a new public function. Callers: `wildlife.gd` (ducks float on it) and `interact/swim.gd` (the swim surface; main approved the edit). `check_interact`: swim, swim_jump and glide are ok.

### 4. Falls water, rock and night
- `falls_water.gdshader`: thin foam lines drift on the pools below the drops.
- `spray.gdshader`: opacity 0.2 → 0.26, backlight 0.6 → 0.9, so the mist catches the sun.
- Wet granite (`FALLS_WET`, `falls_snow.gdshader use_wet`): the ledges darken and turn glossy within about 1 m of the water (the glb's water level along the flow) and in the drops' spray.
- `falls_sheet.gdshader`: the cascade foam keeps a warm-white glow at night (floodlit falls).
- Liberty Bridge night glow (`LIBERTY_GLOW`, `world/liberty_glow.gdshader`): an additive overlay on the bridge's steel cell (cables, mast), brightest at the deck and fading with height.
  - It is assigned on the lamp tick only while it is dark, so it costs nothing by day.

### 5. Main St
- **Real business signs.** They were silently off: `business_signs.json` was stale (the search_index hash had changed). Its frontage keys also no longer matched the current builder (0 matched).
  - Regenerated with `assets-src/build_v3_business_signs.py`, using a fresh frontage inventory from `tools/probe_business_frontages.gd` (145 storefronts).
  - 50 real OSM names now show on the kit storefronts: City Tavern, Trio, Bricktop's, Coffee Underground, Carolina Ale House, Rey's, Paloma and more.
  - `check_business_names.py`: PASS. The PNG pages are byte-identical; only the JSON changed.
  - This breaks again whenever storefront placement changes; rerun both tools then.
- **Evening tree lights on downtown Main St** (`STRING_LIGHTS`, `world/string_lights.gdshader`): a spiral up each trunk and four strands under the crown.
  - 292 Main St trees within 1.5 km of Main Street, so not Travelers Rest; 31 MultiMeshes of 2-triangle billboards, `night_only`.
  - Built lazily on the first dark lamp tick from `main_st_trees`, which the build cache keeps. No lights and no shadows.
- **Blue translucent quads: found, not mine to fix.** They are tree tiers mid-crossfade. `_multimesh` gives trees `VISIBILITY_RANGE_FADE_SELF` on Forward+, measured to the 152 m tree cell's AABB centre, so a cell of crowns right over the camera can draw alpha-blended. Reported to main / CANOPY with the suggested fix (`FADE_DISABLED` for trees, margins as hysteresis). Crop: `/mnt/data_pool/srs-scratch/b40/hero/pizza_crop.jpg`.
- Court Square (`COURT_SQUARE_DRESS`, `_court_square_dress`): the empty brick plaza gets 8 café table sets (the patio_table_set prop the crowd's diners use), 4 benches along the east edge and 6 corner planters. Patio diners themselves come from `crowd.gd` (not my file).

### 6. Unity: Honor Tower plaza (`HONOR_PLAZA`, `world/honor_plaza.gd`)
- A 41 m round dark-mulch bed with a concrete path spiralling in to the tower and a granite-gravel spiral inside it, per `build/b39/world/refs/unity/honor_DJI_0013.jpg`.
- One draped vertex-colour mesh (polar grid, 6 cm over the terrain) around the glb's 16 m disc, plus about 100 low plantings (grass, ferns, round shrubs) via `hero_plants`.

### 7. Bennett request A: floating trail markings
- No painted SRT mile codes or mile signposts within 210 m of (-40, -10), which covers Falls Park, RiverPlace and the S Main St bridge (`MARKS_NO_ZONE`). They are removed, not moved.

### 8. Bennett request B: buildings on the SRT
- Generated OSM/county footprints within 4 m of any trail centreline (half width + 2 m, `SRT_CLEAR`) are not built: the footprint filter and `_nb_extras`.
- Footprints under a downtown model are never touched, so RiverPlace (`dt_m0179_m0235`) reads as before.
- Real buildings beside the trail are kept (`SRT_KEEP`, checked on the SC RFA aerial with `tools/b40_aerial_check.py`).

| Footprint | Decision | Aerial |
|---|---|---|
| 2 Furman "university" (-3489,-5091), (-3547,-5176) | removed | gravel lot / trees, no building |
| church (-4131,-8014), 2958 m² | removed | woods / marsh |
| "yes" (-3898,-6393), 15898 m² | removed | woods; garbled multipolygon |
| 3 houses + roof (-3830, -6136..-6258) | removed | forest |
| "yes" (-4066,-8388) | removed | woods |
| "yes" (1453,447), 78 m² | removed | park lawn |
| Cancer Survivors Park round pergola (310,454) | removed | open pergola extruded as a solid box across the trail loop; the downtown model still draws the park |
| RiverPlace (-175,-235) | kept (downtown model) | real |
| apartments (112,836), Springer St bldg (15,774), shed (1309,292), small bldg (93,232) | kept (`SRT_KEEP`) | real, beside the trail |

- New check: `tools/check_b40_srt_buildings.gd` (run with `tools/run_check.sh --timeout=400 check_b40_srt_buildings`).
  - Remaining corridor hits are landmark rects, trail-bridge decks, downtown models with the centreline clear, the kept list, and one reserved downtown lot at (-155,-327) where nothing is drawn. The last run was before that lot was classed as reserved; rerun to confirm PASS.

## Verification
- Headless world loads with no script errors from my files: `tools/probe_b40_pick.gd` reports Falls planting [24, 117, 735], 292 string-light trees / 31 cells, 33 to 35 business signs matched in a streamed area, and 33 SRT ramp pixels.
- `check_interact`: swim, swim_jump, glide, loop and shake ok. Its one FAIL (31/35 foliage materials on foliage_wind_disturb) is CANOPY's.
- `check_business_names.py`: PASS.
- `check_b40_srt_buildings`: see above.
- Smoke before the bake (16:32): 15 PASS, 1 FAIL in stream. "Rider under the ground" fired 1 sample, with no position (it passed in 2 reruns). The stream "finishes loading" failure (75 %) also shows in others' earlier runs; main assigned it to STREAMFIX. `tools/smoke/mod_stream.gd` now notes the position of an under-ground sample.

## Files
- **Changed:**
  - `game/world/world_builder.gd`: falls planting, `_free_spot` gate, SRT south grade, `RIVER_FLAT` + `river_level`, Liberty glow tick, string lights, Honor plaza hook + `hero_plants`, marks zone, SRT corridor filter + `trail_corridor_hit`, `CACHE_DATA`, `BC_SKIP`, `nature_split` stat.
  - `game/world/{falls_water,falls_sheet,falls_snow,spray}.gdshader`, `game/world/{wildlife,falls_district,far_field}.gd`, `game/interact/swim.gd`, `game/assets/v3/business_signs/business_signs.json`, `tools/smoke/mod_stream.gd` (a diagnostic note).
  - `world_builder.gd` also gained `_court_square_dress`.
- **New:**
  - `game/world/{honor_plaza.gd,liberty_glow.gdshader,string_lights.gdshader}`, `game/data/falls_landscape.json`.
  - Tools: `tools/{b40_falls_planting.py,b40_aerial_check.py,render_b40_hero.gd,probe_b40_pick.gd,probe_b40_profile.gd,check_b40_srt_buildings.gd}`.
- Scratch: `/mnt/data_pool/srs-scratch/b40/hero/`. The Mac copy `~/projects/srs-b40-hero` (with its `.godot`) is the renamed b39 copy; delete it when b40 closes.

### 9. CANOPY follow-ups in HERO files
- `falls_district.gd` garden beds: CANOPY's opaque round-shrub twin (`Canopy.src` / `Canopy.material`) replaces the plain spheres when the canopy is on. The preload sits after `class_name`; a misplaced first version briefly broke parsing around 17:00 and was fixed at once.
- `far_field.gd`: the combined far impostor material copies the family `variety`.
- `north_vista.gd` is unchanged (16 km photo impostors; not worth the risk).

### 10. Loading-screen stills (main's final task)
- New stills in `game/ui/loading/`, rendered on the Mac at High (`tools/render_b40_hero.gd --only=load_ --res=1920x1080 --png`, one Godot process per shot behind a 420 s guard). Each came out 1920x1048 (exclusive fullscreen minus the menu bar), scaled 3 % and centre-cropped to 1920x1080. Imports use the b9 settings.
  - `b40_falls.png`: golden hour over the gorge.
  - `b40_liberty.png`: the Liberty Bridge glowing at night.
  - `b40_unity.png`: Honor Tower and its plaza.
- The Main St evening still was dropped: no pose was postcard-good.
- Rewired:
  - `menus.gd` STILLS and the title background (:312, :1467);
  - both `cutscenes.json` copies (byte-identical);
  - `tools/check_b9_assets.py` (build_release) and `check_b9_art_pack.py`.
- Deleted: every b5-b9 loading png/.import, plus the unreferenced `falls_park_lawn` and `trail_tunnel_summer`. `unity_reedy_spring.png` is kept (compact/web title).
- Smoke `title_ui` and `content`: PASS.
- **Open (main):** `project.godot` `boot_splash/image` still names `b9_unity_ultra.png`; change it to `b40_unity.png`.

## Rebake (done, 17:44-17:48, main's go)
- `python3 tools/bake_launch_cache.py --write` took 4 m 32 s. It includes everyone's frozen inputs: HOME SITE (-293.66,-1188.22), ROBUST/STREAMFIX (CACHE_VER world2, BC_SKIP), CANOPY and HERO.
  - Basic 17.95 / Low 20.12 / High 25.17 / Ultra 25.17 MiB.
  - Compacted 92.5 → 52.3 MB, `COMPACT_CACHE verified=4`.
  - 265 files rewritten, 819 added, 826 removed; game/data/bootstrap is 1084 files, 53 MB. No script errors.
- Full smoke after the bake (build/smoke/20261007-174817): **SMOKE SUITE PASS**, 16 modules, 183 s, stream included.
- Any later edit to a cache input (world_builder.gd, falls_district.gd, data/*.json in `CACHE_DATA`) needs another bake.

## Open issues
- **Unity** wetland meadow and Auro bridge: no change; playground life comes from the crowd.
- **HOME's report:** 50 of 6,884 house door triggers sit over a carriageway. The `_house` porch shift is clamped at 4.5 m, so very shallow lots put the porch at the kerb. Raising the clamp moves every house near a road, so I left it pending stills.
- **CANOPY:** shrubs read bright green at night (forwarded); the blue quads (tree tier fade, above).
- **Main St "real business names" coverage** is limited to the 145 storefront-kit frontages; downtown model facades carry no names.

## Invented mechanics
None. Everything here is look and layout (planting, lights, plaza paving, grading, building filtering).
