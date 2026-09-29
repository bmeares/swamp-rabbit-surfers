# Next build: a fast, connected Greenville playground

Design brief for Sol • 2026-09-28 • Documentation only; implementation is future work.

## Direction and authority

Bennett's latest priorities are fast loading, smooth play, coherent scenery, responsive movement, lower mobile look sensitivity, and chest-down jetpack flight. These priorities supersede conflicting ambitions in `SCOPE-v3.md` for the next build. The specific cuts and numbers below are recommended implementation defaults, not claims that Bennett chose each detail. Preserve the previous work as source material; do not continue its feature checklist by default.

**Keep downtown, parks, the Swamp Rabbit Trail and neighborhoods connected, with a bounded amount of detail active around the player.** Keep Godot for this build. Reduce scene complexity and active systems before undertaking an engine migration or another general-purpose streaming rewrite. Procedural tools should produce curated, baked assets before shipping; generating a city during play works against this goal.

This brief is grounded in a short repository inspection and Bennett's reported symptoms, not a profiler capture. Root causes of stutters, disappearing trees, and broken close-up people remain unconfirmed. The working tree contains extensive existing changes; preserve them and coordinate ownership before implementation.

## Scope: connected places, bounded detail

Bennett's follow-up asks to retain downtown, parks, the Swamp Rabbit Trail and neighborhoods. Preserve this geographic variety. The initial Falls Park loop is the implementation and performance proving ground, not the final map boundary.

Use the trail as the backbone, with parks as destinations, downtown streets as a dense hub and neighborhood loops branching off. Retain recognizable geography and connections. Author close-up detail along playable streets, paths and public spaces; use simpler buildings, yards and canopy away from those routes. No building interiors or city-wide simulation are required for geographic coverage.

| Area | Preserve | Simplify |
| --- | --- | --- |
| Downtown | Street layout, skyline, key facades, rideable connections | Repeated facade modules, closed interiors, sparse pedestrians |
| Parks | Terrain character, signature bridges, water, main paths | Shared planting kit, selective props, simple water effects |
| Swamp Rabbit Trail | Continuous riding, recognizable crossings and stops | Reused vegetation and path assets; distant scenery beyond the corridor |
| Neighborhoods | Connected streets, characteristic houses, yards and trees | Small modular house kit, baked placement, no resident simulation |

Build one modest resident background of coarse terrain, skyline and canopy; stream prebuilt local detail and collision around the player. Start by evaluating 128–256 m chunks and a 250–400 m detail radius, then tune to measured memory and maximum jetpack speed. These are trial values, not promises of performance. Short streets may need detailed facades farther away for good sightlines. Keep simulation within a smaller bubble and a fixed population budget, independent of total map size.

Keep the whole route navigable at a basic visual quality. Add rich detail at selected landmarks. Reuse one shared asset library across districts to control package size. More map still adds storage and authoring work: first measure a representative downtown, park and neighborhood chunk before extrapolating budgets. Avoid generating unique textures or meshes for every address.

Jetpack flight requires continuous coarse ground and rooftops between routes: do not leave empty scenery behind facades. Keep high-altitude scenery simple, bound flight altitude, and preload in the direction of travel. If seamless transitions cannot meet the frame-time gate, use explicit short district loading transitions as a fallback; do not hide repeated stalls inside gameplay.

| Keep for the next build | Defer and exclude from its runtime/export dependencies |
| --- | --- |
| Walking, one bike, jetpack; all immediately available | Additional wheel variants, aircraft, airport, gliding, swimming systems |
| Connected free-roam routes and one optional checkpoint time trial | Quests, economy, shops, licence gates, festivals, calendar activities |
| A few consistent pedestrians after performance passes | City crowds, traffic, buses, taxis, zoo, wildlife simulation |
| One fixed golden-hour lighting setup; simple ambience | Dynamic weather, seasons, day/night simulation, large music/sample libraries |
| Start, pause, sound, sensitivity, quality and restart | Multiplayer, chat, wardrobe, journals, elaborate menus and address-search systems |
| Downtown, parks, trail and neighborhood routes; a simple route map | Uniform close-up detail across every block; additional remote destinations until budgets pass |

First prove that steering and flying through an empty Falls Park test loop is enjoyable. Then add a short timed route, instant retry and local best time. No grind or movement stamina gate. Rings/checkpoints should teach turns, jumps and low flight, not introduce another progression system. Let players ignore the challenge and explore.

## Performance contract

Use an exported release build on the Lemur Pro/Iris Xe and one named Android device. Record device, resolution, renderer and settings. The following are initial acceptance targets, subject to measured feasibility, not current results:

| Measure | Initial gate |
| --- | --- |
| Process start to responsive menu | At most 2 seconds |
| Process start to controllable gameplay | At most 5 seconds cold, 3 seconds warm |
| Iris Xe, Low, 1280×720 | 60 fps target; p95 frame time ≤16.7 ms, p99 ≤25 ms |
| Named Android, Low, fixed documented internal resolution | Stable 30 fps floor; p95 ≤33.3 ms, p99 ≤40 ms; pursue 60 after this passes |
| Traversal hitches | No frames >50 ms attributable to loading/scene activation on the test loop |
| Packaged content | Aim ≤250 MB; inventory biggest files before setting a firm device-specific memory cap |

Test a fresh app cache as well as repeat launches. Installation/editor import time is a separate measurement. Include ten minutes of sustained mobile play to catch thermal slowdown. Report worst frame and hitch count as well as percentiles; averages hide the reported problem. Measure peak RAM/VRAM or available platform equivalents, and check that repeated laps do not grow memory indefinitely.

### Simplest loading strategy first

1. Replace the live-world title background with a static image. Defer world construction until Play; start loading the compact scene behind the responsive menu if inexpensive.
2. Bake terrain, road meshes, building placement, collision and repeated-object transforms offline. Ship the results. Remove city-wide JSON parsing, mesh generation and cache creation from the launch path. Existing README describes a roughly 150 MB build-state cache: inspect whether it remains needed at all for this district.
3. Keep the small Falls Park proving scene resident initially. For the connected map, keep a lightweight background resident and load only the starting neighborhood of detail chunks before control is handed to the player; never wait for the whole city.
4. Expand to the connected map using modest spatial chunks. Load resources asynchronously, but budget scene activation and GPU uploads separately: background I/O alone does not guarantee smooth frames. Start with a ≤1 ms main-thread activation budget per frame and tune from traces. Preload ahead based on maximum travel speed, measured load latency and a margin; retain recently passed chunks through turns.
5. Keep terrain and collision ahead of the player available first, then nearby landmarks and trees, then decoration. Keep a valid lower-detail representation until its replacement is ready. Never unload the ground beneath the player.
6. Share a small material library, mesh resources and texture atlases. Batch repeated static objects in spatially bounded MultiMeshes. Avoid one district-wide batch with poor culling. Limit transparent foliage layers, shadows, water effects and unique materials before indiscriminately reducing all resolution.
7. Remove deferred autoloads and their transitive dependencies from the compact entry scene/export. Hiding UI or making distant objects invisible does not remove their processing, memory or package cost. Use a deliberate export allowlist and inspect the resulting pack.

### Fix visibility before adding detail

Record a repeatable route through the disappearing trees and close-up people, including a fast approach, retreat, camera orbit and chunk-boundary reversal. Inspect bounds, transforms, visibility distances, detail swaps, resource readiness, pooling state and quality settings. These are diagnostic candidates, not established causes.

For trees, check that batch bounds contain every instance and wind deformation, and that near/far representations share position and scale. Use hysteresis so thresholds do not flicker; keep the previous representation until the next is valid. Avoid expensive transparency fades as the default mobile fix.

For people, initially use one clean rig and one mesh at all visible distances, with a small population (start with 8). Remove the faulty detail swap from the critical path. Check animation, scale, material and visibility when approaching within 1–2 m. The player's close camera view should always use the good model. Only restore extra NPC detail levels when a measured need justifies their complexity.

Acceptance: no disappearing nearby trees, missing bodies, placeholder people, or visible empty replacement frames on repeated laps and camera turns. Screenshots alone cannot establish this.

## Art: fewer assets, better composition

Choose a coherent stylized Greenville: recognizable silhouettes, believable proportions, warm masonry, green canopy, readable paths and restrained materials. Beauty comes from light, composition, scale and intentional detail. Spend detail where the player travels and stops.

Reuse the best existing licensed assets and procedural kits. Audit the player, bike, trees and hero landmarks at gameplay distance before reuse. Replace conspicuously malformed AI-generated models with simple, clean assets; do not spend this round repairing every existing model. One well-rigged person with a few clothing colors is sufficient. Start with three tree types, a small street-furniture kit and a few facade modules.

Use Bennett's DJI folder and other photos to establish camera viewpoints, terrain grades, bridge shape, paths, canopy massing and building proportions. The exact DJI location was not verified during this brief. Existing handoff references include `evidence/refs-video/`, `refs-falls/PICK.md`, `refs-downtown/PICK.md` and `refs-heroes/HEROES.md`; resolve these from the prior evidence workspace before requesting new material. Select only 6–8 useful references for this district. Maintain a tiny reference sheet with source, viewpoint and the feature it informs. Existing scope treats reference imagery as reference-only; do not automatically bake it into shipped textures.

Generate modular facades, road ribbons and planting **offline**, with fixed seeds and explicit authored exceptions. Review the resulting scene, then export. Do not use randomness to decide landmark placement or scatter detail onto arbitrary surfaces.

Use one authoritative ground/surface model for terrain, paths, placement and collision. Roads and sidewalks need continuous grades and intentional junctions; trim terrain under constructed surfaces instead of stacking overlapping patches. Preserve bridge clearance and banks. Place buildings on coherent foundations; check entrances meet walkable space. Apply exclusion masks for roads, water, buildings and route clearance before scattering plants or props. Keep enough lateral clearance for the chosen bike and jetpack speeds.

Acceptance views: bridge toward falls, riverbank toward bridge, street-to-park transition, one facade close-up, rider close-up and the full route from jetpack height. Also traverse them: no floating trees, buried doors, road seams, collision snags or intersecting plants on the route. Use a few rich focal areas and quieter connecting spaces.

## Movement and camera

Tune in the simple test scene before polishing art. Suggested starting values, to adjust by feel: run 7–9 m/s, bike cruise 12–16 m/s, jetpack lateral cruise 18–24 m/s. Reach useful speed within roughly half a second; braking should be strong and predictable. Smooth steering without delayed input, retain momentum through gentle turns, and use forgiving collision geometry. Provide immediate restart/reset when stuck. These speeds determine world clearance and any preload distance.

**Mobile look:** add a persistent sensitivity slider to accessible settings, range 0.25×–2×, initially 0.5× the current effective sensitivity, with Reset. Normalize drag by viewport dimensions so the same fraction-of-screen swipe gives the same rotation across resolutions. Do not multiply per-event drag displacement by delta time. Separate touch, mouse and controller settings. Track the look finger independently of the movement stick; gestures over buttons must not pan the camera. Test diagonal movement plus looking, orientation/resolution changes and touch release without a camera jump.

**Jetpack:** forward acceleration smoothly blends the visual rider from upright hover toward a chest-down Superman pose, approximately 70–85 degrees from upright at fast cruise. Arms reach forward, legs trail, jetpack stays attached, and modest banking communicates turns. Verify the model's local axes instead of assuming a rotation sign. Return upright while braking/hovering/landing. Current `player.gd` contains only a small pitch term around 0.25 radians; inspect the complete animation chain before changing it.

Keep physics and visual pose separate: do not rotate the movement/collision root merely to tilt the rider. Use a simple flight collider that covers the intended pose and permits safe landing, with ground clearance tested. Movement follows camera-relative horizontal input; ascent/descent have clear separate controls, including touch. Looking around must not unexpectedly change altitude. Keep the camera horizon stable, give forward look-ahead and a modest optional speed FOV change. Avoid strong shake or extreme FOV as substitutes for responsive movement.

Acceptance: launch, accelerate laterally, turn around a landmark, brake to hover and land comfortably on desktop and touch. Flight should feel fast without requiring a giant map.

## Godot decision

Stay with the existing Godot project and Mobile renderer initially. The repository already has batching, detail levels and custom world-building systems; piling on another framework is not the first move. Godot supports the basic techniques this compact game needs. Its official guidance describes batching and detail management, while warning that a MultiMesh is culled as a whole ([3D optimization](https://docs.godotengine.org/en/4.5/tutorials/performance/optimizing_3d_performance.html), [MultiMesh guidance](https://github.com/godotengine/godot-docs/blob/master/tutorials/performance/using_multimesh.rst)).

This is an engineering recommendation, not proof the engine is blameless. If the stripped scene still misses the device targets, profile that small reproduction. Compare Compatibility only if evidence points to renderer/device limitations, including visual and shader compatibility. Consider another engine only after isolating a blocker that cannot be reasonably fixed. An engine migration would consume the current budget without automatically improving assets, scope or movement.

## Implementation order and stop rules for Sol

1. **Baseline and cut:** preserve WIP; record launch and one fixed traversal; inventory large assets and active systems. Create a compact build entry point that excludes deferred systems. Deliver a playable greybox district and export-size report.
2. **Smooth and responsive:** bake/load the district, fix visibility, add sensitivity settings and tune bike/jetpack. Reuse focused checks where useful. Capture frame-time traces on both target devices; close-up people and tree transitions need video/manual inspection.
3. **Make the route beautiful:** replace only conspicuous bad assets, align terrain/roads, compose the six acceptance views from references. Recheck the same route after art lands.
4. **Connect the city:** extend the proven approach along the trail to parks, downtown and neighborhood loops. Verify fast traversal across multiple boundaries, a sudden reverse turn and rooftop flight. Hold local memory, simulation and activation budgets steady as coverage grows.
5. **Make the loop replayable:** add the single optional time trial, best time and instant retry. Export, run cold/warm launch checks and sustained mobile traversal, then hand off a small playable build with measured results and remaining defects.

Likely starting files: `game/main.gd`, `game/project.godot`, `game/world/world_builder.gd`, `game/world/focus.gd`, `game/world/terrain.gd`, `game/world/falls_district.gd`, `game/world/env.gd`, `game/crowd/crowd.gd`, `game/player/player.gd`, `game/ui/touch_controls.gd`, `game/ui/menus.gd`, and export presets. Existing `tools/check_perf.sh` and `tools/profile_v3_launch.gd` may provide a starting point; verify they target the compact scene.

Work sequentially in small reviewable changes; avoid broad agent fan-out or new infrastructure under the token constraint. Update obsolete tests that require deliberately deferred features; do not restore those systems to satisfy the old scope. Run relevant correctness checks, but do not claim rendering quality or frame pacing from headless passes. If a gate fails, reduce content or fix the measured bottleneck before expanding features. Prove the first loop before expanding coverage, then validate each added district against the same budgets. Geographic coverage is a goal; uniformly dense detail is optional.
