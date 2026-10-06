# Build 7 — mobile loading and downtown landmarks

Godot b7 release, 2026-09-30. Continues [build 6](CHECKPOINT-b6-quality.md).

Requested scope: Falls Tower materials; Unity/title/loading prerenders; persistent mobile Ultra; remove route HUD; clear Unity trail bridges and protect deck edges; looped Main Street signals; mature street trees and night lights; ONE City Plaza overhead lights; McHan two-story homes and rectangular gazebo; distant foliage LOD; measured Android loading optimization; reject map pins outside playable boundary; raise South Main bridge; concrete Falls walks and brick Court Square; Eugenia Duke bridge; Passerelle and Falls Cottage café; continuous grounded Falls stairs; busier downtown cars/people in Low.

ADB device: Pixel 8 Pro (`46061FDJG00187`). Baseline app launch and game-only logs/screenshots: `build/b7-qa/phone-launch-before.log`, `phone-godot-before.log`, `phone-before.png`. Baseline traces show both pipeline stalls and main-thread `_mm_build` stalls. Measurements and final coverage will be added after tests.

Reference sources (inspection only; source photographs are not packaged as game assets):

- [Greenville Main Street photograph](https://commons.wikimedia.org/wiki/File:Greenville_SC_downtown_(16584220864).jpg): rounded loop signal frames, black/gold street boards, mature tree canopy.
- [Eugenia Duke bridge photograph](https://commons.wikimedia.org/wiki/File:Eugenia_Duke_Bridge.jpg), [bridge marker location](https://www.hmdb.org/m.asp?m=135195).
- [Falls Cottage history and exterior photographs](https://cfgardenclub.org/falls-cottage-history/): compact two-story stucco cottage, shutters, two chimneys.
- [Passerelle](https://passerelleinthepark.com/greenville-passerelle-bistro-about): native restaurant catalog supplies the verified position.

## Godot implementation

- Manual Ultra now survives mobile and Godot web settings reloads; web no longer silently maps High/Ultra to Low. New phones receive the lighter default only when no valid quality setting exists. Mobile renderer limitations are handled separately from the selected geometry tier. Full young/medium/mature near-tree meshes and their texture dependencies are included in native and Godot web exports; nearby Ultra uses those meshes (with smaller texture atlases on web) while farther foliage retains the existing impostor/LOD coverage. Detailed shared-atlas tree sprays repeat leaf textures at a finer scale instead of stretching giant leaves across the canopy.
- Falls Tower retains its authored brick/glass/window vertex colors on both near and far meshes instead of receiving the generic building material.
- Title/loading screens use a persistent slideshow of three new 1920×1080 offline renders: Falls/Liberty/Tower, the actual Unity bridge, and McHan/gazebo. These are rendered from native assets and placements with full foliage meshes in Blender; they are menu artwork, not evidence of Godot GPU performance or exact Forward+ effect parity. Prerenders use linear filtering and remain visible throughout preparation. The web staging cap is 2048 for these images.
- Loading packages include snapshots for all four quality profiles. Cache read/decompression runs on workers; Android includes the landmark `.lm` sidecars and removes obsolete staged snapshots before export (six stale bins were removed, reducing the APK from about 474 MiB to 349 MiB); mobile signatures use immutable packaged data stamps. Far landmarks defer mesh loading, and batches of at least 48 multimesh instances can fill buffers on workers. Shader warm-up can draw behind the static loading screen before control returns to the player.
- The route/time-estimate HUD card is hidden. Clicking outside the playable map boundary hides the pin and travel card. Photo mode can hide the player and restores visibility when closed.
- Unity bridge decks have unobstructed centers and continuous side collision guards; Liberty and Eugenia Duke have side guards too. Liberty guards leave the authored side entrances open. Duplicate generic span creation near authored bridges is suppressed. South Main deck is raised one metre, with 5.2 m minimum headroom on the tested underpass route.
- Falls walks use concrete; the existing southern Furman College Way exception remains asphalt. Court Square receives a brick plaza surface. Path/corridor indexing keeps new trees off authored Falls walks. Stair flights register their ground profiles so grass carving and movement agree with the stairs.
- Main Street has rounded loop signal supports and black/gold street boards, mature willow oaks, and night bulbs. ONE City Plaza has overhead bulb strands along North Laurens.
- McHan/Seawright lot detection includes the northern row and 4 McHan, forcing two-story Craftsman variants even outside the neighborhood polygon. Fence generation is suppressed on these lots. The small footprint beside 4 McHan is one open rectangular gazebo with post collisions.
- Eugenia Duke is a green truss bridge with a timber deck. Passerelle has a dedicated café model with front red umbrellas. Falls Cottage has a compact stucco house, shutters/chimneys, rear patio umbrellas, and a café interaction that supports ordering coffee through the venue system.
- Low traffic budgets increase to 52 cars / 72 articulated vehicles; Low pedestrian budget is 80 before the mobile scale of 0.85. High budgets also increase. Actual visible counts depend on nearby routes and streaming. Performance of the increased population on the phone is still unmeasured.

## Evidence and coverage

Evidence lives in `build/b7-qa/`. Checks cover selected routes and features; they do not certify every world location or eliminate every visual defect.

- `native.log`: Tower material/color flags, 4 McHan two-story placement, exactly one nearby gazebo, Falls Cottage venue, Eugenia floor and plaza lights; 36 Unity deck capsule-clearance samples; 39 authored stair tread floor-height checks. Passed. The stair ray checks also emitted engine normalization warnings; this was not a complete GIS stair survey.
- `guardrails.log`: 20 Unity/Liberty center, side-edge and open-entrance collision samples. Passed.
- `routes.log`: 156 capsule samples across six road-underpass routes, zero blocked samples. Passed.
- `ui-final.log`: real launch, prerender presence, early Play waits for collision, map-boundary rejection/valid pin, and photo visibility restoration. Passed.
- `lifestyle.log`: purchase, room suspension, walking, design/refund, café ordering, reading, saved ownership and exit restoration. Passed.
- `low-cadence.log` and `env-final.log`: Low/High tick behavior, obstacle checks, environment state and quality. Passed.
- `trees.log`: 12 samples on a selected Unity travel route; coverage 1.00, no holes/unbuilt cells. This is a coverage check, not a GPU frame-rate benchmark or proof of every tier everywhere.
- `launch-cache-complete.log`: fresh desktop headless Low profile loaded the packaged cache; world-ready 11.643 s, title 2.359 s. Cache work on the main thread was 376 ms, including a 135 ms wait, 219 ms decoding and 22 ms replay. Worker read/unpack was 16/657 ms. This is not a phone speedup measurement.
- Bootstrap generation produced Basic/Low/High/Ultra snapshots (17.81/20.08/25.54/25.35 MiB). One earlier fresh Basic headless bake crashed inside Godot; the retry and final cache-read test passed. Headless shutdown still reports the existing resource/RID leaks.
- `web-low-actual.log` / `web-ultra-actual.log`: verified the requested Low/Ultra physics tier, title imagery, completed transition to visible gameplay, running audio/worklets, and no script/missing-resource errors. Screenshots and browser console logs are in the corresponding folders. This is software-rendered browser validation, not hardware performance testing. Earlier browser runs did not assert the selected tier; they are not used as tier evidence.
- `critical-assets-final.log`: all four packages contain 21 full near-tree meshes, Tower, gazebo, and the three new stills; native bootstrap inventories exactly match source, including `.lm` sidecars.
- Native export checks reported zero GDScript parse errors. Android APK v2.0.1/code 2 verifies with signatures v2/v3. Android/macOS archives pass integrity checks. Linux/macOS required pack checks include 4,648 generated files and 347 texture aliases; Android includes 4,485 generated files and 347 aliases. `git diff --check` passed.

## Remaining visual and platform coverage limits

The offline Falls art still exposes some simplified city massing and apparent floating foliage in the distant skyline. It is not a photoreal reconstruction or a claim that all asset placement is now correct. The collision checks and rendered gameplay cover selected locations; a comprehensive visual sweep of every neighborhood and quality tier remains outside the evidence recorded here.

## Phone and platform limits

Pixel 8 Pro baseline testing finished before the user disconnected the phone. The old installed build showed pipeline stalls up to about 12 seconds, recurring multimesh build stalls, approximately 26 seconds to world-ready, and approximately 28 FPS on its title view. The app was force-stopped; saves were retained.

**The updated b7 APK has not been installed or tested on the phone.** Ultra persistence, native GPU presentation and the loading improvement still need an updated-device run. macOS hardware was unavailable. Native package integrity and shared Godot checks are complete; no native hardware FPS claim is made.

Three.js implementation/build/deployment is paused at the user's request. The existing public Three.js release remains unchanged.

## Release artifacts

- Android: `build/b7-release/android/swamp_rabbit_surfers_b7.apk`
- Linux bundle: `build/b7-release/linux/swamp_rabbit_surfers_b7-linux-x86_64.tar.gz`; extract it and keep the executable, `.pck` and Terrain3D `.so` together.
- macOS: `build/b7-release/macos/swamp_rabbit_surfers.zip`
- Checksums: `build/b7-release/SHA256SUMS`
- Godot web: `build/b7-web-godot/`, published at https://bmeares.com/greenville/. Release directory: `/var/www/greenville/releases/b7-20260930T191837Z`. Final public check passed (`build/b7-qa/web-public.log`): verified Low, secure context/cross-origin isolation/threads, visible gameplay, running audio/worklets with nonzero output, and no script or missing-resource errors. Nearby collision preparation took 24.375 s in this software-rendered browser run.

## Quality-pass prompt and gameplay priorities

The reusable player-first QA prompt and suggested mechanics remain in [the b6 checkpoint](CHECKPOINT-b6-quality.md#reusable-quality-pass-prompt). Start with bike/skate trick chains and short courier errands; personal-ghost route trials and location/photo challenges are the next additions to consider. This release does not add those progression systems.
