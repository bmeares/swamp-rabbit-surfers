# b39 WORLD checkpoint (2026-10-06)

## Where things are
- **Stills.** Mac M1, Metal, High, summer 15:00, from `tools/render_b39_world.gd` (`--only=` prefixes):
  - `build/b39/world/before/`: 49 shots, original tree.
  - `build/b39/world/after/`, same shot names:
    - `after_*`: first fix pass.
    - `after2_*`: the first bake, plus downtown, County Square, West End and the new mission places.
    - `after3_*`: the second bake, Main St parked cars, Hudson rails and CAST's new drop spots.
  - Side-by-side pairs of the key fixes: `build/b39/world/pairs/`.
- **References.**
  - `build/b39/world/refs/unity/`: DJI Honor Tower / Unity Park stills and SC RFA aerial tree overlays (`tools/b39_tree_overlay.py`).
  - `build/b39/world/refs/downtown/`: Oh The Urbanity! Main St clip frames.
  - Scratch, logs and the original asset copies: `/mnt/data_pool/srs-scratch/b39/world/`. No footage was copied into the game.
- **Launch caches.** Rebaked twice, both with main's go:
  - Final bake: Basic 17.92 / Low 20.04 / High 25.11 / Ultra 25.11 MiB, compacted 92.3 → 52.0 MB, 4 verified.
  - It includes every agent's frozen inputs as of ~18:00.

## Fixes (location · cause · fix · reference)
1. **Unity Park overgrowth (Bennett's priority).** Unity Park polygons 42/43/58/59, around (-1100,-720).
   - Cause: the generic park scatter put a synthetic tree every 300 m² (~850 in Unity, which is mostly mown lawn).
     - `unity_landscape.json` added four invented 16-oak groves on the lawns.
     - The SRT tree rows lined the trail through the park.
   - Fix (world_builder `_scatter`, new `_park_mask` / `_park_wooded` / `_park_lawn`):
     - Park planting follows the SC RFA aerial. A random park tree or shrub stands only within ~10-20 m of a crown the aerial detected (`trees_aerial.bin`), or in the river's bank band, 7-26 m from the Reedy's centreline.
     - The rest of the park is open lawn: no trees, a quarter of the ground cover.
     - The same rule applies to the `unity_landscape` points and to the street / trail tree rows inside parks.
     - City inventory trees (TreePlotter: the real young plantings) are kept.
     - The rule is global, so the other parks follow their aerial too. Falls Park is wooded in life and keeps its planting.
   - Check: UNITY PASS, 0 synthetic trees on open lawn.
   - Stills: `pairs/pair_unity_aerial`, `pair_unity_lawn`.
   - References: `refs/unity/honor_DJI_0022.jpg`, `unity_DJI_0008.jpg`, `overlay_wide_before.jpg`.
2. **Honor Tower read black.** DJI shows a warm copper louver shell.
   - Cause: the shared `unity_park_bridge_*` atlas cell `paint` was (87,46,27) at roughness 0.35, and the louvers were 7 cm boards at a 20 cm pitch, which reads as an open lattice.
   - Fix:
     - `paint` → (176,98,48), `gold` → (150,82,38), roughness ≥ 0.67, in the identical deduped copies `unity_park_{bridge,bridge_west,observation_tower}_{albedo,orm}.png`. The source is `assets-src/build_landmark_textures.py`.
     - Louvers 11 x 15 cm (`assets-src/build_unity.py`). The re-export's positions / normals / tangents were grafted into the shipped glb (same topology and UVs), which keeps its emissive retrofit, fixtures and deduped URIs.
     - The Auro / Spinks portals take the same weathering-steel colour.
     - Originals: `/mnt/data_pool/srs-scratch/b39/world/unity_park_observation_tower.before.glb`.
     - `game/assets/v2` is gitignored, so these files ship from the working tree.
   - Stills: `pairs/pair_unity_tower`.
   - Reference: `refs/unity/honor_DJI_0026.jpg`, `honor_DJI_0029.jpg`.
3. **SRT Falls → Unity (DIFFICULTY's q_world_srt_unity ride).** `tools/check_b39_world.gd` walks the 1,398 m trail path every 1 m.
   - **Ridge / ledge across the trail** at (-96.5,-114.3) and (-64.2,136.4).
     - Cause: falls_district benches are fill-only and stood 1.1 m over a trail they cross.
     - Fix (`falls_district._bench_profile` / `_bench_regrade`): a bench is held at the trail's ground where it overlaps a trail ribbon and ramps away at ≤ 5.5 %.
   - **Launch-cache bug.**
     - Cause: `_trail_segs` is in BC_SKIP, so after a launch-cache boot (what players get) it was empty when FallsDistrict built, and every walk opening / rail gap onto the SRT closed across the trail.
     - Fix: `world_builder.trail_index()`, which `falls_district.configure` calls.
   - **S Hudson St riverbank** (-728..-808, -408..-456; the Hard-tier waypoint).
     - Cause: the trail runs along the top of the Reedy's 4 m DEM bank, so the ground drops 0.6-2.6 m within 1-3 m of the asphalt. path_grade can't flatten it at 4 m pixels without lifting the channel. Two attempts were tried and reverted: the path_grade wet pad, and a trail-bank pass.
     - Fix: `world_builder._srt_bank_rails`: a low timber rail (posts every 2 m, two rails, 1 m high) with a collider on the SRT shoulder wherever the ground 3.25 m out is > 0.8 m below the trail within 24 m of the river.
     - 305 two-metre segments over the whole SRT, one MeshInstance per run.
     - The check: Hudson 18/18 edge samples railed. Stills: `after3_srtfix_f`, `after3_srtfix_f_side`.
4. **Main St parked cars rendered as untextured pastel blobs on stub wheels.**
   - Cause: every parked car was traffic.gd's procedural far-LOD box mesh at every distance.
   - Fix (`_parked_emit`, `_parked_near_src`, new `game/world/parked_car.gdshader`): a near MultiMesh of the Codex ambient vehicle LOD1 (sedan / small_suv / pickup / delivery_van, 3,824 tris, painted per instance). Box cars only beyond the near range.
     - Near range: 0-70 m on High / Ultra; 0-35 m on Low / Basic / Steam Deck / phones.
     - Festival closures move both tiers (`_parked_apply`).
   - Measured at 5 Main St points: Low 35 m = 15-29 cars, 57-111k tris; High 70 m = 35-62 cars, 134-237k tris. Visibility is per 64 m cell (measured to its centre), so per-frame numbers vary up to ~1.5x.
   - Stills: `pairs/pair_main_smain_north` (before) vs `after3_dt_main*`.
5. **Court Square parked cars on the brick plaza.**
   - Fix: `_in_court_square()` in `_parked_add`.
   - Stills: `pairs/pair_main_court_square`.
6. **Cleveland Park trail junction slab** at (735,426).
   - Cause: a narrow-Y junction patch reached 7.5 m per arm, so its convex hull covered a 15 m wedge of lawn in asphalt.
   - Fix: reach capped at 4.5 m (`_trail_junctions`).
   - Stills: `pairs/pair_clev_shade`, `after2_clev_slab_top`.
7. **Falls Park granite ledges read as pale concrete** (DJI parks/Falls Park 2025-11-09).
   - Fix: ledge tint 0.9 → (0.7,0.67,0.66), rim 0.25 → 0.15.
   - Stills: `pairs/pair_falls_liberty_deck`.
8. **Falls Park banks.** `falls_bank.gdshader` and falls_park.glb's terrain overlay (`falls_snow.gdshader`, `_falls_lawn_overlay`) now sample terrain.gd's painted lawn / rock layers, tinted by `_terrain_snow`.
   - No visible change in the `falls_below` / `falls_lawn_west` recaptures: the big bank below the Liberty Bridge still reads flat olive. Either that mesh isn't one of these two, or the overlay's green test misses its atlas cell. It's harmless, but **unfinished** (see open issues).
9. **Navy shaded asphalt.**
   - Fix (env.gd): non-SDFGI `ambient_light_sky_contribution` 0.5 → 0.4; the 20°/45° LOOK ambient rows a little less blue.
   - env.gd's render-scale functions are PERF's; untouched.
10. **Mission stops** (`story_places.json`, before CAST took it over):
    - `world_unity_westbank` → (-1175.1,-817.0): it was on a 40 % bank.
    - `world_cleveland_labels` → (644.1,435.1): it was in the Reedy channel.
    - Relay east corner and the Furman stops: good ground, off the roads+trail graph. road_guidance's final-approach latch aims at the real stop.
    - CAST's new drops, checked on the Mac (`after3_cast_*`):
      - Earle (267.4,-1947.8): house front walk, good.
      - W Mountainview (359.7,-2716.3): brick ranch house, good.
      - Shoeless Joe Jackson Memorial Park: flat park lawn with a shelter. **But** its yard centre (-2894.3,373.1) is 0.1 m inside the focus boundary. I asked main / CAST to use (-2864.3,386.1), which is 26.7 m inside.

## Verification
- `tools/check_b39_world.gd` (new; headless, fresh build): **UNITY PASS**.
  - SRT: 18 edges, all railed, plus 12 steps + 18 unrailed edges. These are terrain-raster items:
    - the Falls south dip (-51..-64, 136..159), not on the ride;
    - the S Main arch slot's 0.4 m river-side edge;
    - none blocked.
- `tools/check_b38_bridges.gd`: CHECK PASS (after both bakes).
- `tools/check_b36_landmark_gaps.gd`: the same 5 pre-existing landmarks as b36 (Fluor stands, Furman lake wall, Hampton dock, Sirrine field corners, Unity playground decks). No new gaps.
- Probes, read-only: `tools/probe_b39_srt.gd` (ground grid at points), `probe_b39_houses.gd` (house kits near a drop), `probe_b39_parked.gd` (parked-car counts), `probe_b39_rail.gd`.

## Files changed
- `game/world/world_builder.gd`: `_scatter` + park mask helpers, `trail_index`, `_srt_bank_rails`, `_trail_junctions` reach, `_in_court_square`, parked near-LOD, granite tint, `_falls_lawn_overlay`, `_terrain_snow` hooks.
- `game/world/falls_district.gd`, `env.gd`, `falls_bank.gdshader`, `falls_snow.gdshader`, `parked_car.gdshader` (new).
- Unity textures and the tower glb.
- `assets-src/build_unity.py`, `assets-src/build_landmark_textures.py`.
- `story_places.json`: 2 stops.
- Tools: `check_b39_world.gd`, `render_b39_world.gd`, `b39_tree_overlay.py`, the probes.
- `tools/osm/path_grade.py` and `path_grade.json` are back to b38 (both experiments reverted).

## Open issues
- **Falls bank texturing** (fix 8) didn't show. The next step is to find the mesh name of the bank below the Liberty Bridge.
- **Falls south SRT dip** (-51..-64, 136..159): a 1.5 m V-notch. The trail is pinned to the DEM within 3 m of a Falls water polygon. It is off the ride.
- **Hudson St water ribbon** still drapes up the bank to near trail level (the 14 m river ribbon follows the DEM). The rails make it safe; a flat-across water surface would make it read right.
- **Translucent blue quad** at the top-left of `after2_dt_main2_e`: probably a tree crossfade / impostor against the sky. Unconfirmed.
- **Honor Tower plaza** is a plain disc. In life it has concrete spiral paths with dark mulch beds (`refs/unity/honor_DJI_0013.jpg`).
- **Mac copy** `~/projects/srs-b39-world` (with a 2.2 GB `.godot`) is left on the Mac for reshoots; delete it when b39 closes.

## Mechanics invented
None. The SRT bank rails are geometry (a low timber trail rail with a collider), not a mechanic.
