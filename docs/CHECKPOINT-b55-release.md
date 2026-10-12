# b55 — Controller ownership, Party lobby and smoother startup (2.28.0)

## Changes

All controllers can navigate shared menus. The first deliberately used controller claims Player 1, independent of Bluetooth device order; additional players explicitly press Start to join. Gameplay actions remain bound to each rider. Disconnects release stale seats, and a replacement controller can claim the host seat. Party voting follows the actual host controller. Device-owned guest wardrobes are the intentional exception to shared menu navigation.

Party Mode starts directly from the title without selecting a game slot. Joining Party players are guests, with an optional wardrobe for each player. Standalone Party progress stays in memory: game slots, active-slot index, legacy save and thumbnails remain untouched. Returning to title restores the prior normal-game context. Party launched from an existing exploration game retains that game's normal save behavior.

The Party lobby has a game preview captured from the actual game, a game/format choice and a persistent Start button. Advanced tuning, custom playlists and rules live under More options. Solo practice remains supported; the lobby explains that Party is designed for 2–6 players. Three preview images were rendered on the Mac Mini with two actual riders and High detail; imported textures are limited to 768 pixels.

The held-Y vehicle chooser uses measured, bounded scrolling rather than an estimated height. Wardrobe preview framing accounts for model bounds, rotation and viewport aspect ratio, keeping the entire head and body in view. Joining players choose their own appearance; further joins queue, B keeps the current look, and guest changes cannot overwrite the host's look or save.

K / right-stick click controls riding tricks. Hold for bicycle/scooter wheelies or a longboard manual; tap while airborne for tabletop/superman poses, or tap on skates to twirl. Tricks are visual, preserve speed/collisions/hop budgets, remain isolated per controller and replicate to remote riders. Menus, swimming, flight, knockdowns and scripted activities retain their input ownership.

## Responsiveness and loading

The title prepares rider GLBs and startup scripts in the background. Initial slot selection reuses the existing Main scene when safe. Responsive startup yields between systems and seeds streaming from the actual saved/default spawn. Shader warm-up inherits the player's camera instead of temporarily moving streaming focus back downtown. These startup changes preserve detail settings. The later Peace Center geometry correction is described below and receives freshly rebuilt caches.

An isolated native High-detail Mac Mini run measured Start-to-ready at 17.31 s before versus 14.89 s after (~14% shorter). Wardrobe opening fell from 140.58 ms to 110.65 ms; its worst measured frame fell from 156.17 ms to 125.66 ms. These are individual controlled runs, not a statistical hardware benchmark. Loading still includes a roughly 3.5 s synchronous landmark-setup frame; this work does not claim to eliminate all cold-loading stalls. Evidence: `build/newgame-mac-before.log`, `build/newgame-mac-final.log`.

A real 26-control wardrobe exposed repeated spatial focus calculation on every stick event. Exact-layout caching preserves focus restoration and invalidates on layout changes. The isolated probe measured a typical axis event at 6.12 ms before versus 0.39 ms after. Evidence: `tools/probe_controller_focus.gd`, logs in `build/checks/`.

## NPC paths and pedestrian closures

NPCs keep their normal route and pace around the player. Player prediction, stepping aside and bell-triggered yielding are removed; NPC following/overtaking and furniture avoidance remain. Existing physical contact moves the player rather than relocating an NPC. Twelve focused assertions cover those cases.

Ambient cars no longer receive a visible-car exception inside pedestrian/festival closures. Newly closed streets remove cars already inside immediately, and a movement guard samples curved lanes with bumper clearance before each step, including larger far-traffic updates. Normal driving resumes when closures reopen. Seven focused checks and a fast smoke assertion cover closure activation, opposite directions, long steps and reopening.

Buses and trolleys also hold visibly outside closed streets, including occupied service. Passengers can alight, boarding pauses, and service resumes when the street reopens. Twenty-four focused checks cover full-route closures, route wrapping, large steps and stop tracking after relocation; the existing bus check also passes.

## Passenger cameras and fast travel

Local trishaw and jetpack passengers now use the passive follow camera in their own viewport, including guest split-screen cameras and independent look controls. Camera state follows the traveling pair and returns to normal on dismount or carrier removal. Online trishaw follow and disconnect cleanup are also covered; this does not introduce network jetpack carrying.

Fast travel previously retained local ride attachments before recording the parked state, so a passenger could arrive with movement still disabled or snap back to the carrier. Travel now releases both sides of local rides before recording state. Cancellation tickets guard suspended streaming/cover awaits, and interrupted trips clear the parked/pending/cover state without affecting a later trip. Passenger tests pass 17 assertions, travel tests pass 13, and the existing full-world travel test passes. Evidence: focused logs in `build/checks/`.

## Peace Center road surfaces

Mapped cycleway surfaces overlapped Broad Street and Main Street asphalt at the same height. A bounded clipping pass gives the carriageway priority, then resolves overlapping cycleway bodies and caps in stable source order. It preserves off-road cycleway coverage and raised crossings, respects suppressed caps, and uses the existing UV-preserving polygon subtraction. The native before/after views in `build/peace-road-review/` visibly remove the jagged road-edge artifacts. The built-triangle audit found 450 m² of carriageway/cycleway overlap before the fix; the final check reports zero overlaps, including cycleway self-overlap. One sample on a shared triangle edge was confirmed to have zero intersection area; the audit now distinguishes shared edges from actual duplicate surfaces, with a regression for both cases.

## Poinsett rooftop

The simplified distant massing invented a rooftop block that disappeared when switching to the original geometry. Poinsett now retains its original detailed massing across near, detail-bubble and far routes, without a duplicate detail copy. This adds roughly 621 triangles for one building. Thirteen focused assertions pass, and native captures at seven distances (20–220 m) match pixel-for-pixel across all three routes. Evidence: `build/poinsett-after/`, `build/poinsett-after.log`. Natural street-level occlusion of setback rooftop structures remains.

## Audio follow-up

Volume controls show a selected-row gold outline and live percentage. Settings positioning uses its measured width so Large/Larger text stays on screen. Controller tests exercise the real Music/Master buses and isolated settings persistence, not only slider values. Native screenshots are under `build/audio-settings-review/`. Holding D-pad or left stick repeats slider adjustments after 350 ms, then every 100 ms; native handling provides the initial step. Release, neutral input, changing focus, disconnects and OS focus loss cancel the repeat. Native volume validation passes for all six rows at Standard/Large/Larger UI sizes, including viewport changes; the original Mac profile was restored. Twenty-two focused assertions cover multiple controllers, keyboard, mouse, touch and repeat cancellation; ownership and focus-cache regressions also pass.


Ground tire, chain and freehub loops now stop immediately on takeoff and resume on landing; parked and carried bikes remain silent. Ambient crowd loops and random human chatter are removed from markets, festivals, parades and batting. Music, dialogue, bells and intentional cutscene audio remain. Twenty-two contact/playback assertions and the existing audio check pass.

Ben Lord's Gymnopédie receives a +6 dB playback trim, retaining its original recording, dynamics, Music/Master controls, dialogue ducking and story handoff. FFmpeg loudness measurements found the file at -26.83 LUFS / -12.58 dBTP. The existing -9 dB mission gain put it at approximately -35.83 LUFS; the new trim brings it to -29.83 LUFS before user bus settings, close to Main St Keys daytime music at -29.61 LUFS after its playback gain. Its resulting true peak is approximately -15.58 dBTP, so the trim does not require limiting or re-encoding the recording.

## Validation and publication

Focused checks cover controller ownership and GUI events, disconnect/replacement, guest wardrobes and per-player persistence, Party save isolation, startup focus and slot selection, trick state/physics/input isolation, focus-cache invalidation, and responsive chooser/lobby layout. Native Mac captures validate complete framebuffer containment and character framing at Deck and phone sizes. All Mac runs use isolated player data and restore the original profile. Physical Steam Deck, Windows and Android execution are not established by these tests.

Native evidence: `build/controller-mac-final.log`, `build/guest-wardrobe-mac-final.log`, `build/vehicle-selector-mac.log`, `build/party-lobby-previews-mac.log`; screenshots under `build/party-lobby-review/with-previews`, `build/guest-wardrobe-review`, and `build/vehicle-selector-review`.

All four launch-cache quality levels are rebuilt after the Peace Center and Poinsett corrections. Final cache evidence: `build/b55-cache-bake-final.log` and read-only validation in `build/b55-cache-final-preflight.log`.

An initial release gate exposed a pre-existing streaming-test sampling error: it compared the current rider height with ground at the next route point. At the stress route's speed, a slope could falsely count a fall-through. The fixture now samples at the rider's actual XZ and seeds its own supported starting pose. Four deterministic checks reproduce the old false positive and prove a rider more than 3 m below its current ground still fails; the threshold and production geometry are unchanged. Evidence: `build/smoke/20261011-193615/main.log`, `tools/check_stream_sampling.gd`.

The first gate after the late reports found an inferred-type parse error in the new geometry assertion; the declaration now explicitly uses Array and an isolated module compile passes. The other 20 modules passed that run. `SMOKE SUITE PASS: 21 modules in 264 s` on the final tree (`build/smoke/20261011-203628`, `build/b55-smoke-release-gate-final.log`). Read-only cache verification reports `COMPACT_CACHE verified=4 check_only=true`. Linux, macOS, Windows and Android packages passed export verification; required resources, pack loads, Android signing/assets, checksums and Linux launch checks passed. Small launchers passed. The ABI-3 updater suite passed signed downloads, cumulative patches, cancellation, repair, rollback, failed-boot recovery and legacy-channel compatibility. Evidence: `build/b55-build.log`, `build/b55-launchers.log`, `build/b55-updater.log`. Publication results follow after completion.


Publication initially refused the new project-level trick action because existing ABI-3 installers cannot replace initial ProjectSettings through content packs. Trick controls now register idempotently at runtime before controller ownership narrowing and guest cloning. The new fixture starts without that action and checks K/R3, nonzero host ordering, remap preservation, teardown and guest isolation. Trick and ownership checks pass; project, launcher, bootstrap, public key, native options and native extension hashes match the established ABI-3 boundary. No public release was switched by the rejected attempt. The final corrected tree passes `SMOKE SUITE PASS: 21 modules in 266 s` (`build/smoke/20261011-205019`, `build/b55-smoke-runtime-binding.log`). Fresh exports and small launchers passed (`build/b55-build-final.log`, `build/b55-launchers-final.log`), followed by a fresh ABI-3 updater suite PASS (`build/b55-updater-final.log`).


## Published release

2.28.0 (b55, Android code 47, ABI 3) is live at https://bmeares.com/greenville/update/. Source commits `c997100` and `b58b7a4` were pushed to main. All 39 cumulative patches (13 compatible releases across three platforms) reconstruct the exact signed target packs. The public manifest signature, pack/installer HTTP sizes and landing page all pass. The ABI-2 channel remains on 2.19.1 with the existing fresh-install notice. Evidence: `build/b55-publish-final.log`, `build/b55-published-check.log` (`PUBLISHED PASS 2.28.0`), `build/b55-public-check.log`. Native Mac profile restored and hardware lock released.
