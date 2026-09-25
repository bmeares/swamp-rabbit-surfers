# Flight, water and trail additions

This batch implements Fable0091. Seven new base assets each have a distance model: two paraglider liveries, a road bike, a stroller, a bistro table with two chairs, and jogger/skater rider outfits. It also extends three accepted rider outfits and their LODs with five clips, and the four original NPC body types with four water clips.

| Asset | Contract |
|---|---|
| vehicles/paraglider, paraglider_swamp_rabbit |10m span,25 modeled cells, suspension lines and harness; wing_root, brake_L/R; seat empty; purple/white or green/cream livery |
| vehicles/road_bike |Accepted bike frame/crank/wheel/steering contract; narrow tires, wrapped drop bars, brake hoods; hand targets in metadata |
| props/stroller |push_handle and child_seat; curved canopy, wheels, harness and basket; closed structural collision |
| props/patio_table_set |Bistro table and two chairs; seat_1/2 at0.48m with facing rotations; tabletop marker |
| rider/rider_jogger |Shorts, sleeveless tank and cap; accepted18-joint rider skeleton |
| rider/rider_skater |Shorts/jersey, vented helmet, knee/elbow/wrist protection; accepted18-joint skeleton |

The vehicle, rider and original NPC catalogs are each `life_catalog.json` in their output folder. Props append to `street_prop_catalog.json`. Every entry has final hashes, dimensions, map dependencies, markers and LOD partner. The global manifest and source Blends remain authoritative for rebuilding.

## Animation and placement

`glide`, `swim` and `tread` loop in place. `climb_out` and `dive` are nonlooping transitions with authored pelvis movement; the engine should coordinate that movement with its controller and edge alignment. The water surface is at modelY=0. Glide's pelvis is at0.59m; use a rider root offset of+0.12m when combining it with this paraglider so the pelvis sits above its0.59m seat marker. The paraglider proof demonstrates the delivered rider and harness together.

The three existing riders (casual, cycling, Furman) and their LODs retain their exact original GLB BIN prefix, mesh/skin/rest-node/material records and old animation channels. Only new animation accessors/channels and the extension declaration are appended. Intermediate export data adds unused bytes to the file but does not replace the accepted draw geometry. The original NPC bodies slim/average/athletic/sturdy receive swim/tread/climb_out/dive; the separate ten-body modular NPC library remains unchanged in this batch. New jogger/skater outfits inherit all16rider clips.

`check_people_lod_compat.py` passes all15current pairs with exact animation continuity and current full-resolution source hashes. `check_life_additions.py` passes24GLBs, including actual evaluated water/glide motion, valid skin weights, looping endpoints, paraglider brake deformation and span/seat checks. Nonlooping clips are explicitly declared in GLB extras. Static prop LODs preserve colliders, markers and material records; minimum three-view silhouetteIoU is0.96393for stroller and0.95422for the patio set.

## Reproduction and evidence

Textures: `build_life_additions_textures.py`. Mesh builders: `build_paraglider.py`, `build_road_bike.py`, `build_life_props.py`, `build_trail_outfits.py`. Append existing-character clips with `add_water_glide_clips.py`; it updates sources and reports without replacing geometry. Do not rerun this append step unnecessarily, because another run retains and appends to the prior buffers. New outfit LODs use `build_people_lod.py`; static prop LODs use `build_kit_lods.py`. `register_life_assets.py` appends catalog entries while preserving prior families.

Evidence in `.claude/mailbox/game-v2-unreal/evidence/`: `codex-life-additions-validation.json`, `codex-people-lod-compatibility.json`, per-character `codex-water-clips-*.json`, and the preserved `codex-life-addition-props-lod1-*` proofs. Actual-GLB previews at1.75m eye height are `codex-life-additions-paraglider.png`, `-water.png`, `-outfits.png`, and `codex-neighborhood-life_props.png`. The water proof uses a zero-height grid so underwater poses remain visible.

Outfit-b correction (fable0094): `outfit_hems.py` cuts exact garment borders into the shared skin mesh and adds opaque contrast trim through UV regions. Sleeve/armhole, shirt/short and sock edges are clean; interpolated skin weights remain normalized to four influences. Rig and all16clips retained; meshes and LODs regenerated within existing budgets. Maps unchanged.

Explicit bike/ebike LOD1 files added for crowd cycling: build_bicycle_lods.py preserves the five accepted joints and rest matrices. check_bicycle_lods.py imports all three bicycle LODs, turns each wheel by0.8radians, verifies weighted wheel geometry moves while frame vertices stay fixed. Existing road_bike_lod1 passed unchanged; runtime LOD swaps must rebind the skeleton.
