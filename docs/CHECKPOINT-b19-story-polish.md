# 2.3.1 / b19 — story guidance, reachable NPCs and concert restoration

## Changes

- New Story slots spawn about 10 metres from Mike, facing the meeting area. Story NPCs use validated ground-level standing anchors rather than a downward ray that could land on rooftops, or random nearby benches.
- Gold light columns and ground rings mark the actual mission destination. A camera-relative arrow, distance and direction guide the player. These are destination indicators, not obstacle-aware route paths.
- Mission text uses a dark panel, larger objective text and separate navigation line. Neighborhood welcome cards and place banners yield to Story guidance or an active quest. Modal menus and the concert hide the objective overlay.
- Steve meets the player on the ground near the Peace Center. Accepting his concert mission opens a separate stage with 18 audience members. Success, failure, keyboard/controller cancel and returning to title clean up the stage/audio and restore the outdoor position, camera and scenery. Saves made during the concert retain the outdoor position. Natural audio completion now reliably ends the performance; scoring reads the current audio clock.
- Rebuilt walk/run/sprint, falling and landing animation with proportion-aware two-bone limb poses, stance contact and cadence derived from actual displacement. Backward movement reverses playback; a blocked or parked player idles. Both player LODs use the same pose. Walking top speed is 4.8 m/s, sprint 8.64 m/s; vehicle speeds are unchanged.
- Corrected additional blocked story destinations near Shannon, the conference route and Peace Center. Liberty Bridge's story destination resolves the bridge deck transform instead of terrain roughly 17 metres below it.

## Adversarial review and evidence

The user requested an additional Astra review. `/root/astra_review` used `gpt-6-astra`, reviewed the relevant code, supplied destination corrections and wrote independent physical-site and locomotion regressions. Root integrated the findings and validated the concert and release. Evidence lives in `build/b19-qa/`.

- `story-sites-low.log`: all 16 story destinations and six chapter NPCs pass physical support, dry-ground, building exclusion and 1.8 m standing-capsule clearance checks. These checks do not prove all routes across the map are navigable.
- `locomotion.log`: six rigs, 3,870 poses; forward/reverse interior-stance foot drift at most 5.55 mm; preserved bone lengths and identical LOD poses. Real CharacterBody tests cover walk/run/sprint selection, reverse playback, parked idle and wall-blocked idle. Slope/turn planting is not covered by those numerical assertions.
- `concert-final.log`: 16 checks cover spawn separation, automatic stage transition, crowd, unchanged outdoor Steve, safe autosave, controller cancel, exact restoration, retry, natural song endings for failure/success, and guidance after return.
- `story-final.log`: all six chapters, gates, delivery state, rewards, friendships, repeat shifts, store ownership and parade mode pass.
- `gameplay-final.log`: slots, immutable modes, modal focus, pause layout, quit confirmation, actions, contextual restrictions, normal hammock time and unlimited BCycle rental pass.
- `render-final.log` and mission/concert PNGs: actual 3D world, beacon, stage and mobile portrait/landscape overlays reviewed under software OpenGL. `motion-poses.png` contains gait samples. These are visual checks, not Steam Deck/mobile GPU benchmarks.
- `geometry-final.log`: downtown regression passes 282 support samples, Eugenia bridge bounds/grade, trail subtraction and duplicate-building exclusions.
- `updater-regression.log`: isolated release-binary tests pass signatures, cancellation, download hash/ABI rejection, preloaded-code replacement, ZIP mounting, restart, rollback and restore.
- `cache-rekey.log`: all eight caches moved from 2.3.0 keys to 2.3.1 with unchanged bytes and verified geometry inputs.

The existing downtown architectural review remains in `REVIEW-downtown-geometry-20261002.md`. This release corrects mission access rather than claiming a complete architectural or whole-map terrain remodel. Existing headless teardown resource warnings are separate from functional assertion results.

## Release

Version 2.3.1, Android version code 12, native ABI 1. The immutable update loader and initial native settings are unchanged. Existing 2.3.0 installations can download the content through **Settings → Game updates** or **Pause → Game updates**, then close and reopen the game. Older installations need an updater-enabled installer once.

**Published at https://bmeares.com/greenville/update/.** Linux, Android and macOS installers plus signed platform content packs are stored in `/mnt/data_pool/greenville/update/releases/2.3.1/`. Current local packages and SHA256SUMS are in `build/b19-release/`.

All package checksums, resource dependency checks, archive integrity checks and Linux startup checks passed. Android v2/v3 signatures verify. `public-downloads.json` records HTTP 200 for all six downloads and matching content lengths. `public-updater.log` records the real HTTPS manifest and full 435,473,980-byte Linux download, hash verification and atomic activation. `installed-update.json` and `installed-title.png` show the **existing 2.3.0 executable** reaching the title screen at **2.3.1**, with its healthy-start marker cleared. Exported release binaries ignore the diagnostic `--script` flag; this final verification used the actual title UI.

After verification, superseded local b18 packages and isolated b19 staging/userdata were deleted, reclaiming **6,560,985,088 allocated bytes (6.11 GiB)**. Current b19 packages, all QA evidence and both hosted release directories were preserved; see `cleanup.json`. Steam Deck, physical Android and macOS runtime testing remain unavailable locally; macOS is ad-hoc signed, not notarized.
