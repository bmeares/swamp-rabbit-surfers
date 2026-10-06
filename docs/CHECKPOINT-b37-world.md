# b37 WORLD checkpoint (2026-10-06)

Stills: build/b37-world/before/ and build/b37-world/after/ (Mac, tools/render_b37_world.gd). Headless probes: tools/probe_b37_eugenia.gd,
tools/playtest_b37_eugenia.gd (bike ride), tools/probe_b37_peace_trees.gd. **Rebake NOT done yet: waiting for main's go.**

## Changes
1. **Peace Center signs.** Cause of the flicker: a Label3D draws glyphs and outline as two coplanar surfaces with differently sized quads, both
   in the opaque prepass. game/world/landmark_signs.gd now builds each sign as two Label3Ds: a bronze plate (glyph + outline, one colour) and
   cream glyphs 3.5 cm in front with no outline surface, 10 cm off the wall. The monument lettering in assets-src/build_civic_v2.py
   (`append_text_centered`) is centred on the steel panel (it hung down over the planter coping); peace_center.glb re-exported
   (blender -b -P assets-src/build_civic_v2.py -- peace_center; only the text verts changed). Five scattered street trees in the hall's
   sight line are kept out (world_builder `PEACE_SIGN_CLEAR`). Open: from eye height on S Main a slanted grey band still crosses the
   monument; it is a sidewalk ribbon draped across the plaza (world.json sidewalks at landmark-local z -31..-41). Fixed in code
   (`_in_peace_plaza`, ribbon segments skipped), so it only shows after the rebake; not yet re-shot.
2. **S Main bridge.** The arch deck slab (falls_district.gd `_s_main_arch`, concrete) sat at the same height as the road and sidewalk ribbons
   and fought them. The visible slab now sits 6 cm under the ribbons (`ARCH_SINK`); collision is a separate body at the old height. Roadway is
   asphalt with its lane paint, sides concrete, parapet plain concrete (`mats.parapet`). Both ends line up because the ribbons are unchanged.
3. **Court Square.** road.gdshader: a world-space box on S Main's heading around the courthouse plaza (24 m of street, plaza to far kerb) draws
   brick pavers, no asphalt, lane paint or stalls. Traffic untouched. (Assumption: OSM "Court Plaza" at (97,-353) + the S Main frontage.)
4. **Eugenia Duke Bridge.** The 3 m landing slabs ended as stubs 1-2 m over the bank while the GIS walks veered away. Removed; the two walks
   (gis_272_0 at A, gis_19_0 at B) get a Hermite blend leaving the deck along its axis (`_eugenia_tie`) and are built by the bench machinery
   (skirt walls, terrain conformed); deck end level held (`_eugenia_end_level`). Probe: no collider step >4 cm on the walking line (only the
   far start artefact). Bike ride both ways: reached, 0 air, 0 curb, no stall, vy_spike 0.0, max y jump 2.8 cm.
5. **Trail under the arch.** trail.gdshader: concrete between the abutments and across the deck (S Main axis box). Still: srt_under_a/b/c.
6. **Springer tunnel wing walls.** Cause: berm walls used the street shader without vertex colour (mode 255 = navy). Plain concrete material now.
7. **Unity sign.** Live build: ring clears the front lawn (stills unity_sign*). One tree stands ~5 m behind N-I, outside the ring (left).
   The shipped cache still has to be checked after the rebake.
8. **DISTRICT ask.** district_site.json `site_ring` added to lm_keep (no scatter inside the lot; perimeter trees stay; overhang not trimmed).
   Note: my first edit had a duplicate `q` variable (parse error in world_builder for a few minutes); fixed.

## Rebake needed (python3 tools/bake_launch_cache.py --write)
game/world/world_builder.gd (keep rings, sidewalk skip, berm wall material), game/world/falls_district.gd (arch deck, Eugenia walks),
glb peace_center.glb (+ import). Live (no cache): road.gdshader, trail.gdshader, landmark_signs.gd.

## Open
- Re-shoot Peace street/monument after the rebake; verify Unity keep ring against the shipped cache; check_world not re-run.
