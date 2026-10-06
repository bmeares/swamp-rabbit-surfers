# b8: Godot crowds, Main Street, McHan and performance

September 30, 2026. Godot 2.0.2, Android version code 3. Three.js remains paused. This checkpoint supersedes the Godot status in b5/b7; their original build directories may have been removed with the user's authorization. The deployed b7 release remains available for rollback.

## Changes

- Fall for Greenville and other street festivals use the existing approximately 190-triangle walking mesh in a MultiMesh. Legs and arms animate in a shader; path positions update four times per second with shader extrapolation between updates. People reverse at the ends of the closed street rather than teleporting. Walking crowds no longer swap to dozens of expensive dressed scene models near the camera. Basic caps street festival figures at 180; mobile caps them at 450. Listening/seated audiences retain their appropriate stationary behavior, with nearby dressed-model budgets of 0/8/24/48 for Basic/Low/High/Ultra.
- Basic ambient crowd budget is 20, maximum 28 agents and four detailed nearby nodes. Basic traffic now has its own budgets: 16 local cars and an arterial cap of 20. Previously the traffic dictionaries lacked Basic entirely.
- The Main Street movement probe found hidden Saturday Market tent collision, not a pavement wall. Hidden tents now start with collision disabled. Open-market tents sit in the parking bands instead of the moving lanes. Intersection patches now have 1.5 cm clearance above carriageways, replacing an approximately 1 mm overlap on Main Street.
- Tree LOD0 is excluded from the optional detail-bubble eviction system so an approaching camera cannot switch to a missing near tier. Near/mid species and age tiers in a cell use the same survey-derived vertical range center; bounds cover terrain changes and tall crowns. Mobile/Compatibility keep overlapping ranges without hysteresis margins that can create a gap during a reversed approach. Distant impostors remain available.
- Countryside decoding of 462,938 records runs on WorkerThreadPool; the main thread publishes the completed dictionaries. Existing native bootstrap caches were regenerated for all four quality levels. Packaged native startup reads and unpacks those caches off the main thread.
- The Craftsman generator's side-gabled variants previously generated only one full floor despite their two-story catalog description. All six McHan/Seawright variants now have two full floors and upstairs windows. The footprint reclamation also includes Craftsman lots outside the neighborhood polygon, preventing leftover city massing there.
- The existing McHan community garden has **six interactive beds**, preserving the original four plot IDs and adding plot_5/plot_6. Planting, watering, growth, harvesting and saved progress continue through the existing rules. The temporary extra decorative bed set was removed before release.
- 4 McHan has a named house-tour/purchase entry. Other kit houses and downtown city buildings receive spatially indexed door entries. Interiors are constructed lazily and suspend the exterior world. These are simple tour rooms, not surveyed floor plans or complete multi-floor interiors.
- Poinsett has rooftop red lettering and a masonry shader for its brick and pale stone details. New authored Chamber of Commerce brick and M. Judson pale neoclassical facade skins attach to their city massings. Architectural sources: [National Park Service Chamber nomination](https://npgallery.nps.gov/GetAsset/0c3c9f56-4371-40b5-b0e0-3008382b78c6/), [M. Judson's location and history](https://mjudsonbooks.com/about-us/). Facades remain approximations over the source massings.
- Three new 1920×1080 offline loading/title images include masonry, windows and current McHan models. Blender now supplies a counterpart for the native city building material. Old b5/b6/b7 menu artwork is excluded from native release packs. Source artwork remains available. Offline renders are not exact Forward+ captures; some source massing and background tree placement still needs visual cleanup.

## Validation

Evidence lives in `build/b8-qa/`.

- `main-st2.log` / original probe: two blocked samples at hidden market_tent_7, with collision normals and body paths recorded.
- `main-st3.log`: 4,200 movement steps using the player's curb-step method and authored capsule, both directions and both lanes, no blocked samples. This covers selected downtown Main Street segments, not every road, parked-car gap or festival route.
- `events-shipping.log`: Basic festival movement, fewer than 300 triangles per person, 180 pooled figures, zero detailed near replacements, calendar/closure/activity checks. Default quality checks also passed earlier.
- `community.log`: six plots, proximity and walking requirements, planting/watering/harvest, persistence, litter/rewards and visual construction.
- `lifestyle-final.log`: purchase, tour-room suspension, furniture/refund, cafe, reading, persistence and exit restoration.
- `native2.log`: two-story model bounds, hidden tent collision, garden configuration, 4 McHan entry, Tower materials, 36 Unity bridge center samples and existing Falls stair/landmark checks. The final garden change is additionally validated through `check_community.gd`.
- `trees.log`: sixteen downtown route samples, worst coverage 1.00, zero unbuilt-tree or coverage-hole fractions. This is a selected route and range-model check, not proof that every GPU transition in the entire map is perfect.
- `lod-cells.log`: near 64 m / far 128 m foliage batching check passed.
- Browser Basic and Ultra checks reached gameplay, loaded the requested tier, rendered title/gameplay screenshots and had running audio worklets with no GDScript/resource errors. Software Chromium is not a phone FPS benchmark.
- Native package inventory checks verify detailed tree age assets, all critical landmark/house artwork assets, texture aliases and exact bootstrap inventory. Android signing and archive checks are recorded separately.

A fresh native Basic profile using packaged bootstrap data reached the title in 2.46 seconds and world-ready in 11.13 seconds on this workstation. Main-thread cache work was 436 ms (202 ms reader wait, 212 ms decode, 22 ms replay); worker read/unpack took 22/669 ms. Compare carefully: these are desktop headless timings, not Android measurements. Two earlier forced cold/headless builds crashed in the engine; the subsequent complete four-tier bake and packaged-cache launch passed. Existing headless shutdown RID/resource leak messages remain.

## Hardware and limits

The phone was disconnected before b8. The new APK has not been installed, played or profiled on it. The old phone baseline from b7 is not evidence of b8 performance. macOS was exported and its archive/assets checked, without Mac hardware execution or notarization. This pass fixes measured causes and lowers population costs; a stable mobile FPS claim still requires actual device evidence.

## Deliverables

- Godot web: https://bmeares.com/greenville/
- Android: `build/b8-release/android/swamp_rabbit_surfers_b8.apk`
- Linux: `build/b8-release/linux/swamp_rabbit_surfers_b8-linux-x86_64.tar.gz`
- macOS: `build/b8-release/macos/swamp_rabbit_surfers.zip`
- Checksums: `build/b8-release/SHA256SUMS`

Keep the Linux executable, PCK and Terrain3D shared library together. Three.js publication was not changed.

Published Godot release: `/var/www/greenville/releases/b8-20260930T220039Z`, switched atomically on September 30, 2026. Final package inventory and APK six-plot JSON checks passed.

The final deployed-site browser check reached gameplay with working audio and no JavaScript, GDScript or resource errors. All three release archive checksums passed verification.

## Reusable QA prompt and next gameplay

“Run a quality pass on representative routes at every quality tier. Reproduce and fix geometry clipping, misplaced assets, blocked paths, broken interactions, tree/asset pop-in and performance stalls. Preserve saves. Measure loading and frame times on available target devices, verify the fixes, build the requested platforms, and document remaining defects and untested hardware. Do not call a build verified from static inspection alone.”

For more fun, start with linked trick combos and landing bonuses, short cafe/courier deliveries using real routes, and personal-best route ghosts. These reuse the existing movement and city rather than adding another expensive population system. These are recommendations; b8 does not add these mechanics.
