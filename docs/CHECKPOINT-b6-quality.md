# Build 6 — geometry, traversal and shared-asset quality pass

Release checkpoint, 2026-09-30. Continues [build 5](CHECKPOINT-b5-parity.md).

## Changes

- Photo mode: **Hide player** control and **O** shortcut in Godot and Three.js; leaving photo mode restores previous visibility.
- Falls Park trail paving uses concrete throughout its park polygon. River Street support clearance is evaluated against dense trail samples; the obsolete survey wall crossing its underpass is omitted from both near and far city geometry.
- Trail bridge rail collision leaves openings at connecting paths. Falls retaining walls leave trail connections open.
- Falls Tower uses one shared GLB with a windowed brick base, stepped glass middle, and smaller glass top. Its original massing and duplicate facade are replaced.
- Three.js imports native building kit transforms and collision bounds, plus native city models. Generic footprints covered by these placements are removed. Native Unity landmarks replace overlapping procedural copies; shared walking triangles provide their stairs and decks.
- Home footprints account for full visual bounds including roofs and porches, and neighboring placements receive clearance adjustments. McHan and Seawright use two-story Craftsman homes, including the previously missed north lots; fences are omitted there.
- Main Street sidewalks are wider; parking leaves repeated two-bay access gaps. Traffic budgets increased.
- Tree instance buffers grow when full, overflowing near instances remain in farther tiers, and model replacement preserves the current population. Native far foliage extends beyond nearby visible trees; Ultra uses detailed native foliage meshes. Browser Ultra can reload detailed foliage when quality changes.
- Compact corner event/place announcements, smaller HUD and minimap; park cards omit asset counts. Updated shared title camera and loading images generated from native assets.

## QA and release status

Published web builds:

- Godot: https://bmeares.com/greenville/ — `build/b6-web-godot`, publication `b6-20260930T155240Z`.
- Three.js: https://bmeares.com/greenville/v2/ — `build/b6-web-three`, publication `b6-20260930T155325Z`.

Native artifacts:

- Android: `build/b6-release/android/swamp_rabbit_surfers_b6.apk` (signed).
- Linux: `build/b6-release/linux/swamp_rabbit_surfers.x86_64`, accompanying `.pck` and `libterrain.linux.release.x86_64.so` (keep the directory together).
- macOS: `build/b6-release/macos/swamp_rabbit_surfers.zip`.
- Checksums: `build/b6-release/SHA256SUMS`.

Evidence is under `build/b6-qa/`:

- Initial full native trail sweep: 15,367 capsule samples over 177 terrain tiles found 14 blocked samples. Focused rechecks (`routes-recheck.log`, `routes-clearance.log`, `routes-hole-final.log`) verified the fixes. The complete sweep was not repeated after the fixes.
- Final native bridge routes: 156 samples across six routes, zero blocked. South Main uses its authored curved trail, rather than the erroneous straight test line that crossed its abutments. Browser River Street and South Main: 66 samples, zero collision displacement.
- Building footprint audit: zero significant overlaps between separate kit placements (intersection greater than 3 m² and 10% of a placement). This is a footprint test, not an exhaustive intersection test of every world triangle. 3,034 kit placements and 1,374 native city records export to the browser.
- Native photo visibility test and browser hide/restore checks passed. Browser native scenery loaded with zero failed assets and zero page errors; title, Falls, McHan and hidden-player screenshots saved.
- Native tree coverage probe in Low: 30 samples with coverage 1.00, no holes or unbuilt nearby trees; final short repeat also passed. This does not establish every route/tier or real GPU performance. Ultra uses the more detailed native foliage library.
- Story 84/84 and mode checks 99/99 passed. Lifestyle checks passed funds, ownership, furnishing, persistence and concert scoring. Path-grade check passed its existing permitted-slope policy.
- Public Godot HTTPS: secure context, cross-origin isolation and threading passed; Story reached gameplay, no page/script errors, audio worklets ran with nonzero output. Nearby gameplay became ready in about 22 seconds in this software-rendered check.
- Public Three.js mobile: gardening, compact HUD, fullscreen, authored bike, controller movement and blocked-travel position checks passed; readiness about 4 seconds in this check.
- Android/macOS archive integrity and Android signature verified. Required-resource inventories passed: Android 4,461 files, Linux/macOS 4,624 files, all with 341 explicit texture aliases. Exported Linux launched successfully in an isolated headless smoke check. Android staging inherited 80 empty music files from a failed earlier compression step. These were restored from source and reimported; the compressor now checks exit status and output size and uses Vorbis quality 0 instead of the failing bitrate setting.

Limits: Three.js now shares more models, exact placements and collision data with Godot, but pixel-level parity is not established; lighting, vegetation tiers, some scenery and gameplay still differ. Neither Android nor macOS hardware was available to test performance, and the macOS export is not notarized. An older broad interaction probe stopped at obsolete pool coordinates; its replacement photo test passed, but that broad probe is not counted as passing. Headless shutdown logs contain resource/RID leak warnings. Screenshots and movement samples cover selected areas rather than proving the entire city has no visual defects.

## Reusable quality-pass prompt

> Run a player-first QA and geometry quality pass on the current build. Inspect representative routes and neighborhoods in the running game, across every supported engine and quality tier. Find and fix clipping, duplicate or misplaced assets, floating or buried geometry, poor scale, blocked paths and crossings, broken collisions, camera/UI obstruction, disappearing assets, strange movement, and interaction failures. Use shared authored assets wherever possible. Verify fixes with reproducible movement checks and before/after screenshots, rebuild the requested targets, and report the exact coverage, remaining issues, and evidence. Preserve the intended look and existing gameplay.

## Gameplay priorities to consider next

1. Bike/skate flow: bunny hops, manuals and small trick chains rewarded for smooth travel.
2. Optional named-route time trials with personal ghosts and adjustable difficulty.
3. Short courier and neighborhood errands with varied routes and meaningful unlocks.
4. Photo and wildlife challenges tied to locations, weather and time of day.
5. Cooperative group rides and recurring park activities that make revisiting places worthwhile.

These are recommendations; this pass does not silently add new progression systems.
