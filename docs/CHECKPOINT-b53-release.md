# b53 — Party cups, rides and presentation (2.26.0)

Requested October 11, 2026. Three Sol 6.1 agents implemented gameplay, vehicles and UI; the release owner integrated audio, reviewed native captures and validates publication. Android version code 45; ABI 3 retained. This builds on b52’s six-player Party Mode and city/material corrections.

## Shipped changes

- Party retains its four-second results and three-second countdown. Optional six-round Cups track cumulative scores, handle tied champions and offer replay/return at the final podium. Endless circuits remain available. Extra-hop and foam-only twists are optional, announced during countdown and applied consistently.
- Fair tied-round scoring, replicated countdowns, prompt last-rider bumper wins after disconnects, removed orphan projectiles and guarded guest teardown. Host pause now locks guest movement/actions while preserving the round clock and standings, then resumes without respawning riders. Results use a bounded, legible card with Cup controls.
- Procedural BMX and carving longboard: distinct handling, longboard coasting and braking, fitted pedal/push/coast animations, grounded wheels and mounted lights. Available in Free Play, Party loadouts/stations and Reedy Rides Story purchases (650/400 Rabbit Bucks). Existing ownership saves remain compatible.
- Trail kit wardrobe slot: Sunset scarf, Picnic pack and Firefly wings, with distinct mounted geometry for both builds and detail levels. Existing gear ownership is preserved; small-screen wardrobe navigation remains usable.
- Six-seat Friends layout, phone-friendly keypad, sanitized pasted codes, pinned Join/Retry and Back, visible progress/errors and predictable focus. Cancelling a pending join invalidates late relay/world callbacks without closing an unrelated live peer.
- Three original acoustic Party arrangements and nine cues: countdown, go, rings, pickups, tags, rounds, Cup, toy shots and bumps. Crossfades use the existing Music arbiter; SFX use bounded pools with duplicate/rate limits. Wheels, boards and scooters now receive appropriate movement sounds.
- Cache bake retains referenced compact chunks and requires four complete quality profiles. Compaction rejects malformed headers, missing/corrupt chunks and profile-count mismatches before writing. This fixes a rerun path that could silently discard one quality tier.

Generated audio binaries follow the repository’s source-only policy: generators and manifests are committed; the generated Ogg files ship in the exported packs.

## Focused validation

Party rules: 60 assertions; real three-process ENet: 53; Party UI: 92; wardrobe: 62; final Friends UI: 50; Party audio behavior: 38. New ride checks cover physical dimensions, push clearance/continuity, limb lengths, wheel contact and lighting. A native first-live-tick warning after rider rebuild was fixed by guarding animation timing until a current clip exists; regressions cover both builds, both rides and wardrobe rebuilds. Story checks cover purchases, no duplicate charge, previews, unlocks and ownership reload. Join cancellation uses an asynchronous relay fixture. ENet pause tests verify guest lock, rejected actions, held timers and resume without position/score resets. Final host/client/late-join logs are clean; sequential teardown avoids disconnect announcements targeting an already closing test peer. Cache regression: 13 assertions including failure-before-mutation and valid compact/reuse paths.

Audio asset checks verify final encoded files: music approximately -21 LUFS, peaks below -5.28 dBTP, cues below -11 dBTP, and loop seams within adjacent-sample bounds. These are objective checks, not a claim of listener preference testing.

Native Mac Metal captures cover both rider builds, drive/coast poses, all three wardrobe items, Cup/results cards and exact phone/short-landscape Friends viewports. Native fixture viewport mismatches were corrected before accepting evidence. Screenshot stalls are excluded from performance claims.

Final cache bake passes: all four quality tiers reconstruct successfully; 1,107 shared chunks, 51,583,057 compressed bytes. Three tiers reused their valid cache; Ultra rebuilt. Log: `build/b53-bake-verified.log`. Six-view performance, release gate, packages and publication evidence follow below. Evidence: `build/b53-audit/`, `build/checks/`, `build/b53-*.log`.

## Next priorities

1. Shared-camera compact arenas, with bounds/occlusion testing and split views retained, to improve readability and reduce six-view rendering cost.
2. Custom Cup playlists and course voting during the existing results window, without mandatory delays.
3. A ready check and reconnect grace period tested with physical controllers and real remote participants.

These are recommendations, not features claimed in this release. Windows and Android device gameplay validation and six simultaneous human players remain outside this Mac/Linux validation pass.

## Final native six-view evidence

Mac M1, Metal Mobile, Basic, 1920×1080 with existing split-view render scaling, BMX/longboard loadouts, Trail kit cosmetics and active audio: bumper 60.05 fps / p95 19.17 ms; race 59.98 fps / p95 19.16 ms. Both near rings ready. Ten-second live idle probes completed 1,824 finite-state checks per stage. No runtime errors before successful completion; known renderer-resource cleanup warnings occur at fixture exit. Evidence: `build/b53-audit/party-six-final/` and `mac-party-six-final.log`.

These are short stationary rendering samples plus live idle physics checks with synthetic controller assignments, not six-human sustained gameplay. The initial run exposed the new-ride first-animation accessor warning; its corrected rerun is the accepted evidence.

The first full gate caught enlarged-UI Wardrobe overflow and metric units in the new shop descriptions. The panel now uses available outer margin at scale 1.52, preserving picker readability and Start access; descriptions use mph. The unchanged 33-check title UI module and 62-check Wardrobe fixture pass, including native Mac validation. The full gate is rerun after these fixes. Mac user data is restored and the hardware lock released.

## Release gate

`SMOKE SUITE PASS: 21 modules in 262 s (logs build/smoke/20261011-170924)`

This is the full required gate after the final game/fixture edits; save reload, streaming, title UI and US locale all pass. Earlier failed gate: `build/smoke/20261011-170427` (only the documented Wardrobe/locale issues). Final summary: `build/b53-audit/smoke-release-final.log`. Exports and updater/publication checks also pass, as recorded below.

## Packages

`build_release.py --build b53` completed: Linux, macOS, Windows and signed Android 2.26.0 packages with checksums. Generated-asset presence, desktop/Android resource loading and Linux binary smoke pass. Android verifies 5,700 generated files, 344 texture aliases and 4,412 dependency resources. Logs: `build/b53-build.log` and `build/b53-qa/`. Platform export checks are not Windows/Android device gameplay tests.

Small launchers pass (Android 32,401,656 bytes; Linux bootstrap 4,524,024 bytes). ABI-3 updater fixture passes signed downloads, cancellation, cumulative/skipped-version patching, hash/signature rejection, fallback, repair, failed-boot recovery, legacy ABI-2 banner and nonblocking timeout. Logs: `build/b53-launchers.log`, `build/b53-updater.log`. Implementation commit: `0352be3`, pushed to `main` before publication.

## Published and verified

Published **2.26.0** on `stable-abi3.json`: https://bmeares.com/greenville/update/ . All three update platforms have patches from all 11 compatible prior versions (33 patches total). `check_updater.py --published` reconstructs every exact signed target successfully: `PUBLISHED PASS 2.26.0`. The ABI-2 channel remains 2.19.1 with its fresh-install banner pointing to current installers.

Public HTTP verification passes: bundled-key signature, version/ABI, three content pack lengths, all four installer lengths and the version on the landing page. Desktop content is 436,261,064 bytes; Android content is 263,430,532 bytes. Desktop patch from 2.25.0 is 38,822,937 bytes; Android is 45,107,116 bytes. Logs: `build/b53-publish.log`, `build/b53-published-check.log`, `build/b53-public-http.log`.

Existing unrelated untracked files were preserved. All requested release work is committed and published; future feature priorities and hardware-validation limits are stated above.
