# b36 pending cross-agent hooks (routed by the orchestrator, apply on resume)

## Name tag blur (from FIXES, for whoever holds game/content: DISTRICT/STAGE or integration)
Cause: DOF beyond 600 m (env.gd, quality index 2+). The tag Label3D and its backing card write no depth, so letters seen against the sky get blurred.
1. game/content/content.gd `style_tag()`: add `l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS` and `l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR`. Optional: `tag_font()` uses an MSDF copy of the font (`multichannel_signed_distance_field = true`, `msdf_pixel_range = 24`).
2. game/content/tag_backing.gdshader: change `depth_draw_never` to `depth_draw_always`, and add `if (ALPHA < 0.02) discard;` at the end of fragment().
Verify: Mac stills of a name tag against the sky, close and at ~10 m.

## Other pending items
- HOME: the "Use your home kitchen" action in content/actions.gd doesn't work in the cottage. The photo-album wall isn't built.
- WARDROBE: tools/check_rider.gd should expect hair_tucked + hair_under_ponytail on the full-detail model (exact edit in CHECKPOINT-b36-wardrobe.md).
- WARDROBE edited npcs.json with a script: integration should confirm the STAGE/DISTRICT edits to npcs.json survived (Steve's TD Stage position).
- SOCIAL still open: the friendship toast draws over the pause menu (FIXES layout); a conversation still showed Rosa and the player standing in the river (check NPC placement).
- FIXES: collection fit on --touch hits a script error (next step in its checkpoint).

## TD Stage approach may be blocked (from the FIXES ride bot)
The Knox ride bot circled for over 500 s just short of the TD Stage meeting point (near the daycare). The last stretch to the TD Stage lawn may be walled off; that's not confirmed. STAGE should check walkable access to the lawn from the Reedy trail and from S Main and RiverPlace.

## SEASONS hooks
- Content owner: move the Ice on Main rink about 70 m east to Main & Broad, where the real one is. The Cleveland Park footbridge hook is already called by SOCIAL (two hearts with Nan Whitaker → `call_group("shortcuts","open",...)`); confirm the ids match.
- FIXES: draw a distinct map glyph for shortcut markers.
- SEASONS left main.gd untouched: confirm seasonal.gd and shortcuts.gd actually get instantiated in the real game, not only in tests.
- STAGE moved Knox's opening-night concert onto the TD Stage, but DISTRICT removed that step. Confirm no Knox concert remains.

## After pause #2 (17:43)
- FIXES: keep trees out of zip-line cable paths (shortcuts.gd `tree_clearings()`; the whole Paris line and one tree on the Honor Tower line), then rebake.
- FIXES: "Vector3 cannot be normalized" warning flood near the Falls and Liberty Bridge, and an invalid ground height at the rope after a Paris trip.
- FIXES: the terrain gorge hole stores invalid heights, so every ray across it warns, with backtraces costing frame time at the Falls hub. CAMERA fixed its rays; world/ground_ray.gd needs the same one-line fix (CHECKPOINT-b36-camera.md).
- FIXES: the jetpack pack hides the ponytail; lower it about 8 cm or move it back about 6 cm (CHECKPOINT-b36-wardrobe.md).
- FIXES: assets-src check_wildlife.py, check_ambient_vehicles.py and check_kit_lods.py write catalogs or the manifest; put them behind TESTSAFE's write gate.
- FIXES: the Springer St tunnel trail sits 8 cm under the tunnel floor; 29 sidewalk ends still have a 16 cm kerb by the trail; finish the crossings after-scan, check_world and stills.
- FIXES rebake: now `python3 tools/bake_launch_cache.py --write` (TESTSAFE gate). Include WARDROBE's 9 NPC libs and 2 rider glbs, the UNITY keep-ring and the zip-line tree clearings.
- SEASONS: LB while seated stands the rider up (conflicts with the orbit/zoom intent); Honor Tower glide (likely the test's 10-frame wait vs. a 0.9 s clip-in); Drive game night pays on claim; review the pass3 event stills; the Paris mast is buried in forest; the NOMA camera ends up inside the stage.
- DISTRICT: the Ice on Main rink move is still pending.
- Orchestrator decision: data/geo/focus.geojson is stale (predates the Paris connector) and isn't packed. Regenerate it with an explicit --write, so check_all's focus_cache passes.
- Bennett: old non-isolated test runs left fixtures in the real user dir (b28_*_fixture.json, lifestyle_test.json, first_five_coop/). Ask before cleaning.

## For the integration agent (wrap-up)
- tools/check_first_five.gd: after each `main.map.travel.emit(...)`, replace `await frames(10)` with a loop that waits while `p.parked` (at least 10 frames, at most 1200). This fixes the false glide/swim/gamenight failures (W-SEASONS).
- content.gd: the bench prompt "(F to get up)" should read "(F or B to get up)".
- collection_screen.gd: on portrait phones the title truncates to "Greenville C...". Bennett complained about cropping, so make it fit (smaller font or wrap).
- Toast guard: a toast that expires during a long pause doesn't reappear (the timer is in progression.gd). Optionally pause that timer while the toast is hidden.
- Peace Center (build/b36-wrap/mac2/redo_peace_sign_street.png): a horizontal grey bar (railing or ledge) cuts through the lower "THE PEACE CENTER" monument lettering. Move the bar or the lettering so the label reads cleanly. A street tree also hides the "R" of the upper "PEACE CENTER"; nudge the tree or keep it out of the sightline from S Main.
- Springer tunnel south mouth: the left wing wall or berm renders flat navy (build/b36-wrap/mac2/redo_tunnel_mouth_s.png). Probably a normal or material issue.
