# b40 TRAIL2 checkpoint (2026-10-08)

BRIDGES' leftover SRT issues (docs/CHECKPOINT-b40-bridges.md, "Open issues"). Nothing is committed.

## 1. Trail buried under the terrain (Falls district walks)
- **Cause.** Not a downtown model: the "walk collider" is FallsDistrict's bench walks (`gis_walk_walks`, `falls_district.gd`). Their bench height is what `falls_y` / `surface_y` return, so the SRT ribbon, riders and walkers all followed it. Where a bench walk overlaps a trail, b39's `cap` holds it at the trail's ground and ramps away at 5.5 %. Two faults:
  - the cap's ramp was also propagated *along trail samples*, so where the SRT climbs faster than 5.5 % beside / along a walk, the walk (and the trail) stayed at a lower trail point's level: (738, 520) -0.84, (239, 399) -1.62, (181, 530) -0.31, Cancer Survivors Park -0.4 to -0.8;
  - the cap was the ground at the *walk's* centreline, so a walk lying beside a trail at the foot of a bank (Cancer Survivors Park's junction hollow) held the trail under the bank.
- **Fix (`falls_district.gd` `_bench_profile` / `_bench_regrade`):** a trail sample is pinned at its own cap (no carried-over lower value); the cap is the ground on the trails' own centrelines (the highest of those the walk overlaps). Off-trail samples ramp as before.
- **Result (probe `tools/probe_b40_trail2.gd`):** every listed point is now 0 to +0.32 m from the terrain (walk on/just above the ground); no point under it.

## 2. Hampton Station
- **Finding.** Not 0.6 m: the `hall_0` collider (the 34 x 150 m warehouse) stood **across** the SRT spur (line 77) for 26 m, and Cedar Lane Court ran through it too. The whole landmark was placed far off the SC aerial (auto heading 220.9 at (-1339.7, -2265)). No translation within ±30 m cleared both.
- **Fix:** re-placed on the aerial (`game/data/landmarks.json`): x -1321.8, z -2285.5, heading 64.2 (hand-set; `heading_auto` removed so osm_to_world keeps it; lat/lon updated by the inverse TM). `hall_0` now sits on the real 1919 warehouse and `hall_1` on the second building; the courtyard faces the parking. The SRT (line 76) is 13 m from the hall, the spur 11 m from the dock; no road crosses a hall. Overlay: `/mnt/data_pool/srs-scratch/b40/trail2/hampton_aerial_new.jpg` (old: `hampton_aerial2.jpg`).
- The layout's terrain pad was baked into the heightmap at the old placement, so `world_builder._lm_pad_grade()` (new, `LM_RUNTIME_PADS`) flattens it at the new one before Terrain3D loads (the pipeline's rule: the pads at the raster height under the origin, 12 m feather; 1555 px).
- The water tower (layout offset 120 m from the hall, nowhere near the real tower, which stands by the spur at (-1247, -2273)) is now always left out unless it lands within 25 m of the real one, and its four `tower_foot_*` colliders go with it (they used to stay behind as invisible blocks).
- Content checked: the Hampton roof cache (-1356, 19.53, -2289) is still on a roof (hall_0's); the story places, hammock spot and daily point are outside the halls.
- **Rollback:** restore the `hampton_station` entry from `/mnt/data_pool/srs-scratch/b40/trail2/landmarks.before.json` and empty `LM_RUNTIME_PADS`.

## 3. The small collider at (-197, -324)
- `/root/Main/World/tile_-1_-2/colliders` shape #131, a 0.22 x 1.12 x 4.0 m box: the **last parapet chord of River St's 28 m bridge slab** (`_bridge_structure_add`), at its west corner where the slab ends level with the bank, 1.0 m off line 27's centreline.
- **Fix:** `world_builder._parapet_on_trail()`: a road-bridge parapet piece at grade (foot < 2.5 m over the ground) within 2.2 m of any trail centreline is left out (mesh and collider). Parapets over a trail passing beneath stay. The next chord (4.4 m off) stays.
- Also found by the audit: a **fire hydrant on the SRT** at the Paperclip (1576.5, -397.5) (`_kerb_props`). Kerb props (hydrants, dumpsters, cones) now keep off trails (`_on_trail`, 2.6 m).

## 4. Cross-slopes (main OK'd; terrain.gd not edited in the end)
- `world_builder._srt_level_across()` (new), run last on the edited raster before Terrain3D loads, so terrain.gd's park42 smoothing and S Main grading (which run in `terrain._init`) are already in it and nothing in terrain.gd changed. Zones `SRT_LEVEL_ZONES`: the Paperclip (360 m), park42 ridge (110 m), S Main / RiverPlace (110 m), Willard St line 75 (45 m) and Hampton's pad feather (135 m).
- Along every SRT line in a zone: the centreline height (7-sample running mean) is carried flat 4.5 m either side, feathered to the ground by 8.5 m; each pixel takes the nearest centreline sample. Road crossings (carriageway + 2 m) and the Falls footprint are left alone.
- Cost: about 60-75 ms once at boot (desktop), 2014 px.
- Zone audits, cross-slope samples > 4 %: Paperclip 379 → 98; park42 / Willard area ~110 → 21 (max 12 %, line 75 gone); S Main 106 → 10.
- **Not fixable on the 4 m raster:** the Paperclip hairpins (1599.6, -611.8) 95 % and (1642, -620) 50 %: the switchback legs are 5-8 m apart at different heights (real retaining walls). They need an authored ramp (bench slabs with walls, as the Falls district does), not terrain.

## Verification
- Headless load of main.tscn after every save (the probe and checks): no script errors.
- `check_b40_srt_bridges` full (final code): **PASS**. 19935 samples: overhead 0, block 0, snap 0, buried 0. Cross-slope > 4 %: 1319 → 803 samples city-wide (paperclip 379 → 98, terrain_gd 263 → 31, graded 677 → 674). Log: `build/checks/check_b40_srt_bridges-20261008-04*.log`.
- `check_b40_srt_stream` (High, 30 m/s): PASS, 0 / 0 missing frames of 28427.
- `check_b38_bridges`: PASS. `check_b40_srt_buildings`: PASS (11298 footprints, 0 on the corridor).
- `run_smoke.sh --only=stream,boot` (fresh XDG): PASS; boot 76.1 s, stream 4728 m in 30 s at 47.8 fps headless.

## Stills (Mac M1, Metal, High, 15:00; swap 239 MB of 1 GB)
`build/b40/trail2/pair_<name>.jpg` (left = before = the 2.19.0 Mac copy `srs-b40-bridges-before`, right = after) plus `before_*` / `after_*`. Tool: `tools/render_b40_trail2.gd`.
- `hampton_drone`, `hampton_spur` (before: the spur ran into the brick hall), `hampton_srt`.
- `buried_cancer_park`, `buried_cleveland`, `buried_239`.
- `level_smain`: under S Main the walk bench now covers the trail cleanly (before: a jagged asphalt/concrete patchwork); the SRT asphalt is hidden under the concrete for ~30 m there.
- `level_willard`, `river_st_corner`.
- `level_paperclip` is useless (the camera is inside crowns).
- Mac copy `~/projects/srs-b40-trail2`: delete when b40 closes.
- **Art approval needed:** the Hampton Station re-placement (and its water tower now always left out). No flag: it is data; rollback above.

## Rebake needed
`game/world/world_builder.gd`, `game/world/falls_district.gd` and `game/data/landmarks.json` are cache inputs.

## Files
- Changed: `game/world/falls_district.gd` (bench cap), `game/world/world_builder.gd` (`_lm_pad_grade`, `_srt_level_across` + their calls in the build, `_parapet_on_trail` + its use in `_bridge_structure_add`, `_kerb_props` trail clearance, `_drop_nodes` water-tower rule, `HAMPTON_TOWER_REAL`), `game/data/landmarks.json` (hampton_station).
- New: `tools/probe_b40_trail2.gd` (heights, stacked colliders with node path / owner, bench segments, `--pad=` raster grid, `--dump=` collider faces), `tools/render_b40_trail2.gd`.
- Not touched: terrain.gd, path_grade.py / path_grade.json, raised_roads.gd, HITCH2's streaming functions.

## Open issues
- Paperclip hairpins (above).
- Remaining "graded" cross-slopes (path_grade.py's domain, outside the brief): line 38 (1852, 1643) 38 %, line 2 (3599, -71) 40 %, line 78 (-1310, -2443) 41 %, Cancer Survivors Park junctions (lines 47 / 54) 41-51 %, line 58 near (226-259, 519) ~30 %.
- A real water tower model beside the Hampton spur would be a nice touch (the glb's tower could be moved to (-1247, -2273)).

## Invented mechanics
None.
