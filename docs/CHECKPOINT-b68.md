# b68 / 2.39.0 — first ride and first-person camera

Requested fixes: opening placement, first-mission freezes on Steam Deck, a slower
clock, beacon fanfares, and an accessible first-person camera with visible bike
controls. Content/native ABI remains 4; Android version code is 59.

The opening now starts on the west sidewalk of South Main Street, south of
Washington, at (173, -552). Cameron and Mike use stand-ins on the same sidewalk.
After collision loads, the whole group is checked against building footprints,
carriageways, capsule obstructions, MultiMesh street trees and lamp posts before
the backdrop opens. Nearby alternate positions retain the group spacing. The
checked stage is (167.4, -537.012); the camera also avoids trunk sight lines. The pizza shop and delivery destination stay
at their existing places.

A game day now takes 5,130 seconds (85.5 real minutes), three times the former
duration: day 54 minutes, dusk 18, dawn 6, and night 7.5. Saved hours, manual time
presets, and the sit-and-watch multiplier remain compatible.

Objectives play the existing quest-complete jingle immediately: pickup, delivery
waypoints, intermediate steps, route stops and the final objective. Remaining
inside a marker does not replay it. The legacy save-poll fallback suppresses a
duplicate fanfare after direct completion.

D-pad left, V, and the touch View chip toggle first/third person during play.
The action is registered at runtime for existing ABI-4 installers and appears
in Controls rebinding. Photo mode and modal screens retain their controls.
The first-person lens widens from 65 to 76 degrees. Mounted riders get a slightly
lower/back eye anchor and a 16-degree downward gaze, keeping the grips in the
ordinary riding frame. Walking/interior views retain a level gaze. Activities
such as drinking coffee use an outside body view with the existing orbit controls;
ending the activity restores the selected first-person view. Central-body triangles
are separated from limbs without changing their vertices, skin weights or materials.
Only the owning first-person camera excludes that central body, face and headwear;
shadows, third-person and other local cameras retain the complete rider. Stopped
cyclists use the seated coast pose so their hands remain on the controls.

## Steam Deck investigation

Hardware: Valve Deck, AMD Custom GPU 0405 / RADV VANGOGH, Godot 4.8 beta 1,
1280x800 output, Ultra / Forward+, VSync, default Auto render resolution (0.75).
The driver requests a 60 FPS cap; the game reports its own limit as 120, and
the panel/VSync limits presentation to 60 Hz.
The baseline uses the matching editor runtime and exported content pack with
an external deterministic driver. Native candidate checks use the official release
executable and the new built-in `--bench=first_mission` route, since release templates
prohibit path/script overrides. The release engine hash matches the installed
Deck executable. The benchmark ends itself with SIGKILL after writing its report;
that expected termination is not classified as a crash. Each cold case has separate XDG userdata and Mesa cache.
The two route laps measure immediately after control is released, with no
post-loading grace period, at 12 m/s. They cover the pizza shop, Main Street and
Falls Park, then return. Player JSON files are fingerprinted before/after.

The player's previous log records a 21,695.9 ms frame with 255 synchronous
pipeline compilations, followed by 13,793.4 ms and 8,112.4 ms compilation stalls.
The isolated 2.38.0 baseline reproduces a 13,868.4 ms gameplay stall. Its first lap
has 27 frames over 100 ms; the repeat has one (939.2 ms).

The old warm-up stopped after three seconds and rendered detached samples while
the actual world stayed hidden. b68 waits for nearby scenery, warms every
collected combination, and draws actual actors, shadows and scenery behind the
loading art. The first Story ride additionally prepares Main Street toward
Falls Park through the normal asynchronous loader, without moving the rider or
advancing their mission. All directions render before the rider camera returns.

The remaining reproducible 2.8-second hitch was TD Stage's lazy build, triggered
when the rider entered its 450-meter radius. The camera flythrough left the rider
outside that threshold. A material/geometry trace identified the stage's lamps,
deck, sign, membrane and lawn appearing at the hitch. Stage construction now
happens under the loading still, before material collection and rendering. Its
ordinary mission and visibility rules remain in place.

The collector now covers the whole tree (crowd, weather and events are autoloads
beside Main), and includes 3D labels, sprites and particle emitters. Emitters are
prepared as copies so their actual vertex formats and billboard passes render,
without changing live precipitation/effects. Shadow, GI and transparency flags
participate in mesh signatures and carry into the prepared samples.

A seeded diagnostic removed the two late shader-cache files and the Vulkan
pipeline cache, then repeated the first 240 meters. Both files were regenerated
during loading (one at 19.51 seconds), before gameplay at about 39 seconds; the
15-pipeline burst at the stage boundary disappeared. This was a coverage probe,
not a cold-GPU performance measurement. The final fresh-cache route is below.

Evidence lives in ignored `build/b68-review/`, including the original player
logs, baseline/candidate frame samples and build/test logs. Profiling fingerprints
all real player JSON files before and after each isolated run; they are unchanged.

## Validation and release

Opening clearance, real beacon audio and repeat suppression, coffee framing,
restored first-person ownership, clock duration, and controller action checks
pass. The male/female rider fixture checks default handlebar framing, head layers,
shadows, third-person restoration, skating and split-camera ownership. Pointer,
startup loading, controller ownership and solar/environment checks pass.

A first smoke pass caught the indoor gaze being tilted; walking/interior views
now retain their previous level gaze. A temporary-storage inode failure during
Android staging prompted an optional `SRS_ANDROID_STAGE` location for exports and
a fail-closed temporary-userdata guard in `run_check.sh`. Release staging uses the
data-pool disk. Generated world data and the shipped bootstrap cache are unchanged.

Deck visual review confirms clear opening actors, visible handlebars and an outside
coffee camera. V and D-pad-left event injection switch perspective and restore it
after coffee; these checks simulate input rather than claiming physical hand presses.
The stopped cycling fixture additionally shows both forearms and hands on the grips.

A smoke test previously ignored whether its 20-second wait for a car-hit retry
had completed. On the cold destination, it forced expiry while the earlier retry
was still waiting for collision, then mistook the interrupted test for a timer
failure. The fixture now allows 30 seconds and requires retry completion before
continuing. Overall gate and stream stress deadlines are unchanged.

Final smoke: **21 modules PASS in 301 seconds**, including save reload, retry/expiry,
Story, cottage, geometry and the 4.7-km streaming stress. Log:
`build/smoke/20261018-023112/summary.txt`. The final CPU/GPU emitter preparation
fixture also passes, preserving the live effects' state.

### Native Deck results

| Run | Route | Average FPS | p99 frame | Worst frame | Frames >=100 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 2.38 baseline, editor runtime, cold first lap | 1,402 m, 14:30 | 28.45 | 43.12 ms | 13,868.36 ms | 27 |
| 2.39 release runtime, fresh caches | 1,402 m, 14:30 | 41.5 | 35.24 ms | 113.66 ms | 1 |
| 2.39 release runtime, cached, first person | 1,402 m, 18:30 | 38.7 | 35.77 ms | 98.27 ms | 0 |

Both native runs use Ultra / Forward+, 1280x800 / Auto 0.75 render scale and 12 m/s.
They measure immediately on release of control (`--bench-warmup=0`), without a
post-loading grace period. The first-person case sets `first_person=true` only
in its isolated settings and appends `--hour=18.5`; it does not change player settings.
Cold loading takes **251.3 seconds** while graphics and street caches prepare;
the cached first-person sunset load takes **36.5 seconds**. Loading art covers
preparation. These figures describe these routes and settings, not a universal
frame-time guarantee. The initial residual CPU frame is 113.7 ms, rather than
claiming completely stutter-free play.

The full exported Linux PCK is byte-identical to the native cold-tested pack and
the preserved updater content pack:
`25a8fa51e00d35bc23689d02eb47d336771ae8fa3b1fa6d4717b7f3f8df394c5`.
The release engine matches the installed engine SHA-256
`93cdaedf75fb5b5fd244fb8c3348b0fefde893eff85e0de382e1b9970d58ddf3`.
Native logs contain no GDScript errors or unexpected exits. A Skeleton3D disconnect
warning during mode changes is recorded in the logs; related engine warnings
also occurred in earlier native diagnostic candidates.

All Linux, macOS, Windows and Android export checks pass, as do the small-launcher,
macOS engine and final SHA256SUMS checks. ABI-4 project/updater boundaries and the
prepared-city manifest remain unchanged. Windows, macOS and Android GPU behavior
was not physically tested in this session.

Final review of the exact content on the Deck confirms clear opening placement,
forearms and hands on the handlebars in the ordinary mounted view, and the full
rider outside the coffee camera. All four input/activity checks pass; captures
and `review.json` are under `build/b68-review/visual-release/`.

Published **2.39.0** on the signed ABI-4 stable channel at
<https://bmeares.com/greenville/> on 2026-10-18. HTTPS verification passes for
every platform content pack, delta patch and all four installers, including
signature, byte count and SHA-256 checks. Legacy ABI-2/ABI-3 channels retain
their compatible content versions. Log: `build/b68-review/public-verification-final.log`.

The Deck now has the published installer and verified active 2.39.0 content.
The actual installed executable passes the isolated headless native launch check
(`NATIVE_LAUNCH_SMOKE okay=true`, exit 0), without GDScript errors. Skeleton3D
disconnect and exit resource-leak diagnostics remain in that check's log;
it is a startup check, not a graphics-performance measurement.
All 14 real save/settings JSON files match their pre-install SHA-256 fingerprints.
Steam is running again in Gaming Mode; shortcut ID 3952275896, controller identity
and artwork are preserved. Logs: `build/b68-review/deck-install-final.log` and
`build/b68-review/deck-installed-smoke-final.log`.
