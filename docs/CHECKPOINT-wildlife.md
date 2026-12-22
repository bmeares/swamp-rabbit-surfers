# Checkpoint: stylised wildlife (2026-09-26)

**Since 2.67.0 (December 2026)** dogs, birds and forest animals come from `assets-src/wildlife/{dogs,birds,forest}.py`, with new
skeletons and clips. This page is the record of the round before. See [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md).

Our wildlife looked poor next to the CC0 deer and fox (docs/CHECKPOINT-external.md lineups), and no animated CC0
alternatives exist. So every one of our wildlife models was rebuilt in the art-direction style (Firewatch / Sable /
A Short Hike), on Codex's existing rigs and clips, using the same method as the NPC rebuild
(docs/CHECKPOINT-npc.md). File names, bone names, bone rests, clip names and clip lengths are all unchanged, so
`game/world/wildlife.gd` needs no edit. No `.gd` file was edited and nothing is committed.

## What was wrong before (`assets-src/wildlife/renders/before_*_strip.png`)
- **Folded wings** (heron, mallard, songbirds): the resting clips only rotate and scale the span of a spread wing. That
  left a comb of separate feather cards sticking up and back from the body. It was the ugliest thing in the set.
- **Mallard:** a grey body with no white neck ring and no chestnut breast, and an oversized head.
- **Birds generally:** a noisy 2K photo-style shared atlas with normal maps.
- **Squirrel:** the tail was a flat slab.
- **Turtle:** a green blob with orange spikes on the log.
- **Dog `sit`:** a hovering crouch. The body only dropped, so the hind legs stayed standing and splayed.
- **Squirrel `sit`:** lying flat on all four legs.
- **Swamp rabbit:** only the primitive-sphere placeholder in wildlife.gd, with no glb.

## Style rules applied
- **Shapes:** clean closed lofts (superellipse rings along bone paths, pole caps). Silhouettes are chunky and
  readable, with key features slightly exaggerated: the heron's S-neck, dagger bill and plumes; the crests; the
  squirrel's tail curl; the drake's head.
- **Colour:** one 512 px palette atlas per species (`<species>_albedo.png`, `_orm.png`). Each swatch has a base half
  and one shade step, and down-facing loops sample the shade. Colour blocks follow the loft rows and columns, so the
  edges are crisp: crown stripe, neck ring, speculum, wing bars, socks, blaze. Hard-edged pattern tiles are used only
  where blocks can't carry the look: hen mottling, the slider shell's scutes and yellow bars, log bark.
- No normal maps, no photo textures. ORM is per swatch: eyes and bills have lower roughness.
- **Faces:** simple dark eyes with a small highlight, plus an eye ring where the species has one (heron yellow,
  squirrel white, rabbit pale).
- **Weights:** analytic. Each piece is weighted only to its own bones, using inverse distance to those bone segments
  or a blend along the chain, so wings never pull the body and the neck blends along its chain. This stands in for
  "automatic weights + cleanup" and is deterministic.

## Species (LOD0 / LOD1 triangles; catalog budget LOD1 <= 2400)
| glb | tris | LOD1 | clips (unchanged unless noted) |
|---|---:|---:|---|
| great_blue_heron | 2424 | 1060 | stand, fish, takeoff |
| mallard (drake) | 1576 | 538 | float, idle, preen |
| **mallard_hen** (new, mallard rig) | 1528 | 490 | float, idle, preen |
| grey_squirrel | 1816 | - | run, sit (sit re-keyed) |
| cardinal / blue_jay / mockingbird | 1396 / 1396 / 1348 | 510 / 510 / 474 | perch, fly |
| turtle_on_log (two sliders) | 2292 | - | **bask, slide added** (was static) |
| butterfly_monarch / _swallowtail | 72 / 72 | - | flutter |
| dog | 2018 | 852 | walk, trot, sit (sit re-keyed) |
| **swamp_rabbit** (new rig) | 1568 | - | sit, nibble, hop (0.375 s), run (0.54 s) |

Codex's LOD0s were 2.9k to 5.8k triangles and their LOD1s 2.4k.

## Clip value re-keys (same key times, same names, same lengths)
- **Resting wing clips** (heron stand/fish, mallard float/idle/preen, songbird perch): the wing channels are one
  constant pose per clip. `fold_wings()` now lays the wing along the flank: span back and down, chord hanging down
  and scaled to about 0.45, top edge tucked in. Flight clips are untouched.
- **Dog `sit` and squirrel `sit`** (`wl_poses.py`): real sits. The body is pitched up, the feet are planted with
  two-bone IK, and the head is levelled. The dog's front legs are straight and its tail lies on the ground with a slow
  wag; the squirrel is upright with its paws at the chest and its tail up its back.

## Verification
- **Strips:** `assets-src/wildlife/renders/r<round>_<species>_strip_{three,back}.png`, 4 frames per clip. Rounds r1 to
  r5; r4 is the final for most species, and r5 has the LOD1 sheet (`r5_lod1_sheet.png`).
- **Lineup at 5 m:** `lineup_r1.png`.
- **Game view at 20 m** (1080p, 70 degree FOV, 1.75 m eye): `lineup_20m.png`, with `lineup_20m_crop4x.png`. Every
  species reads by colour and silhouette at that range.
- **Contract:** `validate_wildlife.gd` passes for all 19 glbs: same bones and rests as Codex's original, clips and
  lengths identical (except the clips listed above as added), budgets met, textures <= 1024. Run it with:
  `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../assets-src/wildlife/validate_wildlife.gd`.
  The file itself is gitignored, like every `.gd` under assets-src.
- **tools/check_wildlife.gd:** PASS (birds 24, mallards 5, heron took off when approached, squirrels 6, butterflies 10,
  turtle 1, leashes ok). This run used HEAD's wildlife.gd and check_wildlife.gd in a hardlinked copy of the project, because the
  working-tree wildlife.gd (another agent's deer/fox edit, in progress) didn't parse during this session.
- **Import:** `godot --import` produced no warnings. `tools/texture_imports.py` ran and reports 0 changes.

## Hand-offs (not mine to edit)
- **wildlife.gd, mallard hens:** in the duck pool, spawn `"mallard_hen" if i % 2 else "mallard"`. Same clips, same
  0.085 m waterline.
- **wildlife.gd, swamp rabbit:** replace `rabbit_visual()` with `_spawn("swamp_rabbit", ...)` and play `sit`/`nibble`
  while sitting and `hop` while hopping (0.375 s cycle, in place). `_rabbit_tick` currently rotates `get_child(0)` as
  the body; drop that and play clips instead. `render_lineups.gd` also calls `rabbit_visual()`.
- **wildlife.gd, turtles:** `slide` is non-looping and meant for when the player comes near (as with the heron's
  `takeoff`). `_spawn` sets every clip except `takeoff` to loop, so add `slide` to that exception.

## Files
- **Sources** (`assets-src/wildlife/`): `build_wildlife_stylised.py` is the entry point (it also holds the heron and
  songbird builders and `fold_wings`); `wl_species.py` has the other species, the rig authoring and the butterfly
  painter; `wl_lib.py`, `wl_poses.py`, `render_strip.py`, `montage.py`, `render_lineup.py`, `write_catalog.py`.
- **Originals:** Codex's glbs, pngs and blends are in `assets-src/wildlife/codex_original/` (the binaries are
  gitignored).
- **Removed from the game folder:** `bird_atlas_*` (including `bird_atlas_layout.json`), `dog_b_*` and the butterfly
  normal maps. Backups are in `codex_original/`.
- **Catalogs:** `wildlife_catalog.json` and the `wildlife/*` rows of `assets-src/asset_manifest.json` are refreshed
  (hashes, bytes, triangles, textures, clip lengths). There are new rows for mallard_hen(+lod1) and swamp_rabbit.

**Reproduce:** `OCIO=assets-src/preview.ocio blender -b -P assets-src/wildlife/build_wildlife_stylised.py -- [targets]`
(one process per target is safe), then `python3 assets-src/wildlife/write_catalog.py`, then `godot --import`.
