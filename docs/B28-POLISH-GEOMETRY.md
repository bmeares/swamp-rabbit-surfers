# b28 geometry, animation and conversation polish

Evidence is in `build/b28-qa/`. These checks use isolated userdata and native Godot 4.7.2. Headless and software Compatibility rendering establish geometry and UI behavior; they do not establish Android or Steam Deck performance.

## Confirmed corner defect and repair

A physical capsule at world XZ **(-56, 46)** fell through the ground for 240 physics frames, reaching foot Y **-51.0589**, with no floor contact. Forcing Terrain3D's collision rebuild did not change the failure. Terrain3D's queried height was 6.6992 m and the nearest control point was not a hole, but adjoining control vertices at Z=50 were holes. Terrain3D removes the adjoining triangle when a vertex has its hole flag set.

The point lies just beyond both axes of the rotated Falls core: local X approximately +62.36 m and Z +41.32 m. The existing perimeter joined four side strips to the core, but omitted the outer corner squares. Neither the core mesh nor a side strip covered this point.

`game/world/falls_district.gd` now includes **four visible 6×6 m bank patches**, each divided into one-metre quads, with the same matching triangle collision as the existing perimeter. Their height interpolates between the actual two adjacent strip edges and the raw terrain outside. Shared strip edges agree exactly; this does not place a general floor beneath a bridge, river or park. The patches add 288 triangles.

After the repair, the same 240-frame physical test stands on `planted_bank_collision` at foot Y **6.66546 m**. Independent visible-triangle interpolation gives **6.65865 m**, a 6.8 mm capsule slope offset. Before/after evidence: `hole-contact-before.json`, `hole-contact.json`, `hole-contact.log`, `hole-contact-after.log`. The explicit collision rebuild in this diagnostic is a control for stale dynamic collision, not a new runtime requirement.

**Launch cache input changed:** `game/world/falls_district.gd`. Rebuild all four launch caches with `tools/bake_launch_cache.py` and compact them before packaging. Changing cache keys alone cannot include these bank patches.

## Broader residual classification

The completed current-surface recheck of the historical city report visits 1,005 original collision residuals: 815 clear, 25 have valid ground below another layer, 111 low rays, 11 high rays and 43 missed rays. Those numbers are screening results, not 165 independently established holes.

`city-contacts.json` records nine spatially separated physical contacts, selected from the largest residuals. `visible-contacts.json` records six targeted mesh/long-drop probes. Regular visible `MeshInstance3D` triangles are tested independently; absence from that list does not certify absence of a Terrain3D or instanced visual.

| Representative | Independent evidence | Classification |
| --- | --- | --- |
| Falls bank (-68,120), old high ray | Visible bank Y=-3.447369; capsule foot=-3.446194 | Authored bank supports the player; old expected terrain excludes the bank. |
| S Main trail (-51.133,-43.533), old low ray | Actual trail triangles Y=2.09846; capsule foot=1.89874 | Valid lower trail with its normal 20 cm visual ribbon lift. Historical expectation 6.81069 selects the upper street. Preserve both levels. |
| Sidewalk (-48,-44), old missed ray | Capsule foot=7.91331 on `walkable_sidewalk`; current ground=7.89621 | Vertical ray misses a physically supporting sidewalk; not a confirmed hole. |
| Unity historic trail (-1047.212,-640.345) | Capsule foot=4.78118 agrees with terrain=4.77798; no regular visible mesh at original point | Original point requires comparison with the subsequently aligned bridge/trail footprint; not independently cleared as a valid trail target. |
| Park sample (0,-46) | Capsule foot=6.27185 agrees with terrain=6.23438; old expectation=7.48933 | Old Falls height expectation differs from physical terrain; rendered terrain/instancing coverage remains a review limit. |
| Falls corner (-56,46) | Forced rebuild and 240-frame drop fail before repair; matching visible bank and capsule contact afterward | Confirmed physical hole fixed as described above. |

The raw heightmap classifier `city-terrain-classification.json` is partial: runtime conforming changes Terrain3D heights, so original raster agreement alone cannot clear all residuals. No whole-map zero-jank claim is made. The fresh district surface/capsule regression and all-corner traversal check cover the repair; broader city targets still need correctly selected drawn surfaces rather than blanket collider additions.

## Animation and dialogue behavior

- Bike wheel rotation and idle/coast selection now use measured translation, so pressing forward against a wall does not spin wheels on the spot. Remote riders retain replicated movement speed.
- Cancelling an activity restores its previous ride, parked state and held pose, resets the activity visual before rebuilding the ride, and releases the temporary animation through the rebuild.
- Conversations keep their existing direct-child APIs while a surrounding frame provides bounded drag scrolling, an overflow cue and a persistent **Leave** button. Controller focus stops residual drag inertia and scrolls the selected choice into view. The established menu cream/brown/gold theme supplies the frame and text colors.
- Ambient district event cards are suppressed while a quest is active, a batting game is present, a dedicated concert/parade is running, or the story director owns the screen. Event information remains available through its regular menus.
- Swimming and planted-foot walking use the existing animation implementations; their regressions pass without replacing those systems.

`check_b28_polish.gd` checks portrait (390×844), landscape (844×390) and desktop (1280×800) bounds, actual touch press/drag/release, visible leave controls, focus reveal, stopped ride wheels and activity start/cancellation. `check_b19_locomotion.gd` passes 3,870 pose samples with maximum planted-foot slip 5.55 mm. `check_b23_swim.gd` passes surface pose, LOD, sprint synchronization and water-exit restoration checks.

The portrait/landscape/desktop conversation captures use `render_b28_conversation.gd`, native Compatibility rendering and a neutral background. They are layout fixtures, not a captured in-world NPC conversation or physical-phone validation. The fixture adjusts the root window to the same size as its viewport so forced touch DPI does not inflate text in a smaller embedded viewport.

## Final regression evidence

- `corners-final.log`: PASS, 144 independently sampled visible bank contacts, four physical capsule traversals and exact strip seam continuity; maximum drawn/collider discrepancy 0.000000954 m.
- `downtown-geometry-after.log`: PASS, 282 support samples, both Eugenia capsule crossings, river clearance and exclusion of duplicate bridge geometry.
- `jank-falls-after.json`: complete, 2,577 surface samples, four physical drops, zero offenders; generated after the corner patch source changed.
- `polish.log`: PASS, conversation dimensions, touch drag, controller focus, visible leave control, blocked ride animation, activity cancellation and event-card presentation gates.
- `polish-touch.log`: PASS, forced-touch version of the portrait/landscape/desktop dialogue, ride and cancellation checks.

The first all-corner diagnostic compared the continuous height construction function to a discretized one-metre triangle surface. At one fractional sample its difference was 0.475 m. That is not an independently established collider error: the rendered surface is the final mesh, so the final diagnostic barycentrically samples the actual visible bank triangles before comparing their collision. Terrain3D is excluded from that narrow bank ray so an independently valid terrain surface above the bank does not replace the target. The shared strip seams are separately checked for exact height continuity, and physical capsule traversal tests preserve real layered contact.

Version metadata is **2.9.0**, Android version code **21**. The native updater ABI remains unchanged.
