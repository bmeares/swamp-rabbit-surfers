# Checkpoint: external CC0 assets (trees, wildlife, cars, street props), 2026-09-26

**Since 2.67.0 (December 2026)** the dogs, deer and fox described here are our own models, and no file from these packs is in
a download. See [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md).

Bennett: "this may require you to use external assets for the player, NPCs, trees/animals/nature, etc." and "no jankiness".
This round brought in CC0 packs for **trees, wildlife, cars and street props** (not the rider / NPC cast: that keeps
its rig contract, docs/CHECKPOINT-npc.md), converted them to our contract, and rendered them next to ours in-engine.
Nothing under `game/**/*.gd` or the existing catalogs was edited; nothing is committed.

## What was fetched (all CC0 1.0, verified per pack)

| Pack | Licence evidence | Used |
|---|---|---|
| Quaternius Ultimate Stylized Nature (hand-painted leaf cards) | `License.txt` in the pack | 17 foliage |
| Quaternius Ultimate Nature (flat colour, seasonal variants) | `License.txt` | 6 foliage |
| Quaternius Ultimate Animated Animals | `License.txt` | deer, stag, fox, husky, shiba |
| Quaternius via Poly Pizza (Dog, Raccoon, Bunny, Bird) | model pages `"Licence":"CC0 1.0"` | 4 wildlife |
| Quaternius Cars, Public Transport, Modular Streets | `License.txt` (Public Transport: pack page, no file in the folder) | 6 vehicles, 6 props |
| Kenney Nature Kit, Car Kit, City Kit Roads, City Kit Suburban | `License.txt` | 3 foliage, 5 vehicles, 6 props |
| KayKit City Builder Bits 1.0 | `LICENSE.txt` | 2 vehicles, 5 props |

Rejected before conversion: **Poly Haven** models (photoscans, 0.3M to 7.8M tris per tree, photo PBR: the opposite
of the art direction); **Poly Pizza "Poly by Google"** animals (heron, duck, squirrel, turtle, cardinal...: CC-BY 3.0,
not CC0); Quaternius "Rabbit" / "Birb" / "Pigeon" / "Frog" (humanoid mascot characters with Punch / Sword / Wave clips).
No CC0 squirrel, duck, heron, turtle or songbird with animation exists in these sources.
Sources, URLs, licence files and the sha256 of every source file: `assets-src/external/SOURCES.json` (tracked);
downloads in `assets-src/external/<pack>/` (gitignored, 81 MB after trimming to what the jobs use). Rows in
docs/ATTRIBUTION.md ("External CC0 model packs").

## Pipeline (new files)

- `tools/external/fetch_drive.py` (public Google Drive folders, Quaternius), `make_jobs.py` -> `jobs.json` (65 jobs:
  source, target size, `replaces`, clip map), `convert.py` (Blender 5.2, `OCIO=assets-src/preview.ocio blender -b -P
  tools/external/convert.py -- tools/external/jobs.json [id ...]`), `impostors.py` (Codex's 8 x 2 impostor framing and
  JSON, so `world_builder._impostor()` reads them unchanged), `catalog.py` (reports -> `external_catalog.json`),
  `sources.py` (SOURCES.json), `install.py` (swap an external asset in under one of our ids, dry run by default).
- Contract: glb, +Y up, -Z front, origin at ground centre, metres, ONE material per glb with external PNGs beside it
  (`<id>_albedo/_normal/_orm.png`, as Codex's pipeline.export), flat-colour palette atlas 512 px (32 px cells; tree
  atlases 1024 px with the pack's leaf texture in a region and a 16 px palette band), per-face palette UVs assigned
  after decimation (no colour bleeding in LOD1).
  - foliage: vertex colour R = wind weight (trunk 0..0.2, leaves 0.5..1), alpha-masked double-sided cards; LOD1 =
    thinned + enlarged leaf-card islands and a separately collapse-decimated trunk (no collapse through cards);
    impostor atlas 2048 x 1024 + normal pass + JSON.
  - wildlife: armature + skinned mesh, clips renamed to wildlife.gd's names (map below), LOD1 decimated.
  - vehicles: Skeleton `car_rig` with bones `chassis`, `wheel_front_L/R`, `wheel_rear_L/R` (rigid skin), wheel bone
    local Y = +X (checked in the glb: the same axes as Codex's ambient vehicles, so traffic.gd's
    `rest * Quaternion(UP, -dist / r)` spins them; its lookup is by those bone names, not `wheel_fl` nodes), plus
    `<id>_paint_mask.png` (body-paint cells) and `<id>_emissive.png` (lamp cells), `paint_default_srgb`, `wheel_radius_m`.
- Output: `game/assets/v2/external/{foliage,wildlife,vehicles,props}/` (61 MB) + `external_catalog.json` each (our
  module schema plus `source`, `licence`, `pack`, `replaces`).

Counts: **26 foliage** (18 trees with impostors, 8 shrubs / grass / flowers), **9 wildlife**, **13 vehicles**,
**17 props** = 65. Budgets: trees LOD0 <= 5,884 tris, LOD1 <= 1,484; animals <= 3,879 / 1,880; cars <= 3,294 / 1,596;
props <= 1,028. Textures <= 1024 px everywhere.

Wildlife clip map (ours <- pack clip): deer / stag: `idle`<-Idle, `look`<-Idle_2, `graze`<-Eating, `walk`<-Walk,
`run`<-Gallop, `jump`<-Gallop_Jump, `alert`<-Idle_Headlow; fox: same, `look`<-Idle_2_HeadLow; husky / shiba (dog
contract): `walk`<-Walk, `trot`<-Gallop, `sit`<-Idle_2_HeadLow (**no sit clip in the pack**: standing head-low),
`idle`<-Idle, `eat`<-Eating; pp_dog: `walk`<-Walk, `trot`<-Run, `sit`<-Idle, `eat`<-Idle_Eating; raccoon: `idle`,
`walk`, `run`, `eat`<-Idle_Eating; bunny: `sit`<-Idle, `hop`<-Jump, `run`, `walk`; pp_bird: static, no rig.

## In-engine lineups

`tools/render_lineups.gd` (a copy of render_stills.gd's harness, own poses; the game's Env sky/sun/fog over a lawn,
foliage through world_builder's wind shader with the summer tint fallback, Codex impostor shader, cars through
car_paint.gdshader with a traffic.gd paint). Runner `tools/mac_run_lineups.zsh` (muted, own XDG data dir, imports
first). Headless it builds every pose and reports missing assets (0 missing, 0 script errors). Rendered on the Mac
Mini, Forward+, 1280 x 720 (the fullscreen window came up at 720p; judge proportions, not pixels):
`build/renders_lineups/lineup_{trees,trees_flat,trees_close,trees_lod,ground,animals,animals_ours,animals_ext,animals_large,cars,cars_lod1,cars_night,props,props_tall}.png`
(Mac copy: `~/projects/swamp-rabbit-surfers/build/renders_lineups_forward_plus/`).

What I saw, honestly:
- **Trees.** At 90 to 130 m our willow oak / red maple / loblolly LOD0 **and** LOD1 read as near-bare twigs (the
  alpha-tested leaf cards lose coverage in the mips), while their impostor is a full dark crown: a visible density pop
  at the impostor switch and the "sparse" look Bennett dislikes. Up close (30 m, `lineup_trees_close`) our red maple is
  the most detailed and most natural tree in the set. Quaternius Ultimate Stylized Nature trees hold one silhouette and
  density through LOD0, LOD1 and impostor (`lineup_trees_lod`), with bold painted crowns that sit closer to A Short Hike
  than ours; but their oak is a generic lime-green broadleaf (saturated against our palette), the "maple" leaf texture
  is autumn red-orange (wrong for three seasons), and the "pine" is a yellow-green spruce, not a loblolly. Ultimate
  Nature is clean faceted low-poly: the pine is handsome, the "common tree" is an umbrella / acacia crown, not an oak.
  Kenney Nature Kit is toy-like (teal cones and blocks): rejected.
- **Groundcover / shrubs.** Our grass clusters and wildflowers are better (and seasonal). The USN bushes are the best
  shrubs in the set, and we have no shrubs at all.
- **Animals.** Ours are good and in style (dog, squirrel, mallard, heron, cardinal, jay, turtle); the swamp rabbit
  is a primitive blob, but no CC0 candidate beats it (Poly Pizza's Bunny is an upright cartoon character). The
  Ultimate Animated Animals deer, stag, fox, husky and shiba are the best external assets in this round: clean
  low-poly silhouettes, sensible palettes, 12 good clips each, 1.8k to 3.7k tris. Poly Pizza Dog and Raccoon are
  voxel/cube style: rejected. Poly Pizza Bird is static: rejected.
- **Cars.** Ours are clearly better: real proportions, trim, lamps, 14k LOD0. Quaternius cars are acceptable low-poly
  but narrower and cruder; Kenney / KayKit are toy cars; the Quaternius bus is a squat cartoon (5 m wide at 12 m).
  The external paint masks and lamp emissive work (visible in `lineup_cars_night`, whose camera ended up close to the
  bus: a pose-framing slip, not an asset fault).
- **Props.** Our bench, bike rack, picnic table, planter, fountain, trail sign, mailbox and lamps are better. The
  packs fill gaps we have no asset for: fire hydrant, stop sign, traffic signal, traffic cone, dumpster.

## Recommendation

| Category | Our asset | Verdict | Reason |
|---|---|---|---|
| Trees | willow_oak_* | **mix**: keep ours near (<= 30 m); fix our distant LOD first (below); optional swap to `usn_oak_*` after a leaf-texture desaturation to our palette | USN holds density across tiers; ours pop, but USN's green is off-palette and less oak-like |
| Trees | red_maple_* | **keep ours**; USN maple only as a fall variant | the USN maple texture is red in all seasons |
| Trees | loblolly_pine_*, southern_magnolia_*, crepe_myrtle_*, dogwood_* | **keep ours** | species-specific; no pack has them (USN / UN pines are spruces) |
| Trees | (no river birch / sycamore: world_builder "ponytail") | **add `usn_birch_medium/mature`** as `river_birch_*` for riparian forest class 90 | fills a gap, reads well |
| Shrubs | (none) | **add `usn_bush`, `usn_bush_large`, `usn_bush_flowers`** | we have no shrubs; foundation plantings and park edges |
| Grass / flowers | grass_cluster_*, wildflowers_* | **keep ours** | ours are better and seasonal |
| Wildlife | dog | **mix**: keep `dog`, add `uaa_shiba` and `uaa_husky` as breed variants | variety; same walk/trot clips (their `sit` is a head-low stand) |
| Wildlife | (none) | **add `uaa_deer`, `uaa_stag` (white-tailed deer), `uaa_fox` (red fox)** | new Upstate species for Paris Mountain and the trail edges; best assets here |
| Wildlife | birds, mallard, heron, squirrel, turtle, swamp rabbit | **keep ours** | no CC0 alternative that is animated and in style |
| Cars | sedan, small_suv, pickup, delivery_van, greenlink_bus | **keep ours** | clearly higher quality; external cars would lower the bar |
| Props | bench, bike_rack, picnic_table, sidewalk_planter, lamps, signs | **keep ours** | ours are better |
| Props | (none) | **add `kk_hydrant`, `k_stop_sign`, `k_traffic_light`, `qt_cone`, `kk_dumpster`** | fill gaps along downtown streets and junctions |

Our own jank found on the way (hand to the foliage owner, independent of any swap): the Codex tree LOD0/LOD1 leaf
cards thin out beyond ~60 m (alpha-scissor coverage loss in the mips) and pop to a full impostor at the switch.
Fix in `foliage_wind.gdshader` / the leaf atlases: alpha-to-coverage (`ALPHA_ANTIALIASING_EDGE` with
`ALPHA_SCISSOR_THRESHOLD`) or coverage-preserving alpha in each mip level of the atlas; re-render
`lineup_trees_lod` to confirm.

## Hand-off (exact edits for the owners of those files)

No-code swaps go through `tools/external/install.py <category> <external id> <our id> [--apply]`, which copies the
glb (+ `_lod1`, impostor JSON/PNGs, atlases) under our id into `game/assets/v2/<category>/` and rewrites the image
URIs; the loaders pick files by name. Back up any file it overwrites.

**world_builder.gd** (world-content owner):
1. Shrubs: `python3 tools/external/install.py foliage usn_bush shrub_round --apply` (and `usn_bush_large shrub_hedge`,
   `usn_bush_flowers shrub_flowering`), then add `const SHRUBS = ["shrub_round", "shrub_hedge", "shrub_flowering"]`
   and in `_neighborhood_dressing` beside the house-lot trees: `_ground(SHRUBS[rng.randi() % 3], Vector2(p.x, p.z) + n * 1.2)`
   (foundation plantings, 1-3 per house). They are groundcover-class ids (no age suffix), so `_multimesh(..., "grass", ...)`
   and the wind shader apply unchanged (set `flatten` 0 for them in `_wind_mat`: `path.get_file().begins_with("shrub_")` -> 0).
2. River birch: install `usn_birch_medium river_birch_medium`, `usn_birch_mature river_birch_mature` and
   `usn_birch_medium river_birch_young` (scaled by the young/medium height ratio in the LOD1 path, or accept one size),
   add `"river_birch_young", "river_birch_medium", "river_birch_mature"` to `FOREST_IDS`, `"river_birch"` to
   `DECIDUOUS`, `"river_birch": Color("#6E8440")` to `CARD_TINT`, and in `_forest_species` case 90:
   `return "river_birch" if r < 0.35 else ("red_maple" if r < 0.6 else ("willow_oak" if r < 0.9 else "loblolly_pine"))`.
3. Optional oak swap (only after the leaf texture is desaturated toward `CARD_TINT.willow_oak` and Bennett has seen it):
   install `usn_oak_young/medium/mature` as `willow_oak_young/medium/mature`, and make `apply_season` skip the
   seasonal twins for that species (the seasonal_catalog `willow_oak_*_{spring,summer,fall}` files would otherwise
   swap Codex's oak back in): in the seasonal-twin lookup (`var sv := "res://assets/v2/foliage/%s.glb" % name`, ~line
   3856) return the base mesh when `name.begins_with("willow_oak")`, so SEASON_TINT drives it.
4. Street props: install `kk_hydrant fire_hydrant`, `k_stop_sign stop_sign`, `k_traffic_light traffic_signal`,
   `qt_cone traffic_cone`, `kk_dumpster dumpster` into props/, then place with `_prop_node(id, xf, "")`: hydrants every
   ~90 m on downtown sidewalks (kerb side, 0.6 m in), stop signs at non-signalised residential junction corners,
   signals on the four corners of traffic.gd's downtown junctions (`DOWNTOWN` 1500 m, the same junction list), dumpsters
   behind storefront rows. Colliders: add `-col` boxes or `_collide(BoxShape3D)` per placement (the glbs carry none).

**wildlife.gd** (exploration owner):
1. Install `uaa_deer white_tailed_deer`, `uaa_stag white_tailed_buck`, `uaa_fox red_fox`, `uaa_shiba dog_shiba`,
   `uaa_husky dog_husky` into wildlife/ (`W % kind` then loads them).
2. Dogs: in the dog-walker spawn use `var kind: String = ["dog", "dog_shiba", "dog_husky"][hash(id) % 3]` instead of
   `"dog"`; clips `walk` / `trot` / `sit` exist in all three.
3. Deer and fox (new pools, same pattern as rabbits): `const DEER_POOL = 3`, `const FOX_POOL = 1`; `_todo.append(func():
   deer.append(_spawn("white_tailed_deer" if i % 3 else "white_tailed_buck", {"state": "off", "t": 0.0})))`;
   retarget at dawn / dusk to forest-edge points (canopy raster > 40 %) within 150 m, `_clip(e, "graze")`, switch to
   `"alert"` at 30 m and `"run"` away at 18 m, then `"off"`; fox at night on trail edges with `walk` / `look`. Add
   SPECIES entries: `{"id": "white_tailed_deer", "name": "White-tailed Deer", "seen": "Dawn and dusk at the forest edges,
   Paris Mountain and the upper trail", "fact": "..."}` and `{"id": "red_fox", ...}`.
4. Keep `rabbit_visual()` (no CC0 rabbit worth it).

**traffic.gd** (crowd owner): no swap recommended. If an external car is ever added to the catalog it needs its own
maps: in `_build` replace the two hard-coded loads with the module's (`models[m.name]` gains
`[..., "res://" + m.textures.paint_mask.file.trim_prefix("game/"), "res://" + m.textures.emissive.file.trim_prefix("game/")]`
and `m.set_shader_parameter("paint_mask", load(md[4]))`, `("emission_tex", load(md[5]))`), and add the module (from
`game/assets/v2/external/vehicles/external_catalog.json`) to `ambient_vehicle_catalog.json`'s `modules`.

## Open

- Stills are 1280 x 720 Forward+ only; the Mobile renderer pass and animated clips in motion (only single frames
  were captured) were not checked. Tree LOD1s were tightened to <= 1.5k after the renders (a few hundred cards fewer).
- USN leaf textures: a greyscale set ships in the pack (`MapleTree_Leaves_BW.png`, `Leaves_BW.png`, kept locally);
  a seasonal re-tint from those would make the USN maple usable in summer.
