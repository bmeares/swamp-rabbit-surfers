# b90 · Curves, contact and control · 2.58.0

Published **2026-11-09** at [swamprabbitsurfers.com](https://swamprabbitsurfers.com/).
Android code 81; updater ABI 4 remains unchanged. Both Pop!_OS and Steam Deck
have the exact verified full 2.58.0 package installed.

## Changes

Greenville Cup keeps three recognizable city routes and continuous progress.
Nine linked bend sequences, entry signs, matching road/fence geometry and painted
kerbs replace long featureless stretches. The longest flat-out sections fall
from 328 to 132 m in Unity, 176 to 88 m Downtown and 130 to 32 m at the ballpark. Drivers
can use the full 12 m road: gentle Downtown bends allow a skilled straighter line;
there is no compulsory centerline or checkpoint teleport. Speed-dependent grip,
more responsive small stick inputs, braking grip and calmer airborne steering
retain each vehicle's handling differences. Corner weight shift, counter-lean,
takeoff tuck and touchdown settling keep hands and feet on the controls. Quiet
brake, scrub, lift and landing cues use at most two local SFX voices across the
whole couch; their nonpositional playback remains audible in Shared View.

Foam Tag's performance bug was an unconditional walking-mode assignment on every
physics tick. That setter rebuilds the visual even when the mode is unchanged,
continually replacing skeletons and physical rigs. Preparation now changes mode
only when necessary. Tools, bodies and existing momentum remain alive.

Shared View stays selected when riders spread out, rays hit scenery or everyone
is temporarily returning. It remains available in Cup and carries the explicit
local choice through stale-config restarts, the lobby and remembered Quick Party
settings. Split View remains an available choice, and is the default for racing
when no camera choice is supplied. Wide Shared framing can make distant riders
small; it does not silently change the number of views.

Bounce players wear transparent contact spheres with a 1.65 m radius. Authoritative swept
sphere contact uses the same dimensions. Teammates, protected returns, teleports
and repeated rubbing retain their scoring guards. Actual CPU matches produce
25–26 air bumps in 40 seconds while continuing to reach successive gold pads.

Party jumps now distinguish a quick tap, medium press and held jump. Actual
capsule tests measure approximately 0.43/1.52/1.85 m, preserving the full held jump's
roof-clearing reach. Local controller actions use the same path. Trampolines,
dives, recovery hops, bumps and vehicle knockdowns clear the old manual hold
when they take impulse ownership. Story jump physics remains unchanged.

On foot, new takeoff, tuck, descent and impact-sensitive landing clips follow
real vertical velocity. Animation crossfades advance before phase seeking, so
short landings do not remain hidden under the previous idle pose. The existing
physical solver receives these source poses; body transforms are not animated.

Every Party round and lobby now selects the supplied Ben Lord recordings,
Gymnopedie and the replacement Liebestraume, at their existing normalized gain
and original tempo. The earlier generated Party songs are no longer selected.

## Validation and performance

Focused checks cover actual tap/hold trajectories, second-seat action mappings,
external impulse ownership, saved camera selection, all-angle obstruction,
scoring contact boundaries and preservation of real shootout bodies. Failed
transition regressions are retained before the fixes. Audio checks pass 141
checks; prior locomotion passes 3,870 poses. Jump animation passes 92 checks,
including 2,328 samples over six imported rigs, zero source-capture error and
actual solver/rendered tuck without joint resets.

Cup checks pass 36 geometry, 27 mixed-vehicle CPU, 6 city CPU and 4 owned-input steering
checks. Fifteen controlled CPU riders complete two laps without rescue; genuine
city laps also finish without rescue. Collider checks distinguish vertex-only
ray misses from supported capsule contacts. Native integrated imagery remains a
separate gate; centerline mathematics does not prove human enjoyment.

The isolated Deck shootout comparison uses identical released content except
for the guarded mode assignment. Four-view High/Auto improves from 2.59–2.63 fps
to 30.45–31.88 fps; Shared View improves from 2.62–2.68 to 37.75–38.06 fps. These are
20-second windows with actual movement and shots, not sustained locked-rate
claims. The broken baseline continually churns rigs and advances simulation
slowly; fixed samples preserve all six full rigs. The revised complete release
pack averages 31.57 fps in its final four-view window (p95 36.86 ms), with 121
shots, normal simulation time and all six physical rigs stable. The prior combined
candidate also passes Shared View at 37.18 fps. These GPU fixtures use the official
inspector engine; separate installation checks exercise the retail executable. See [the performance report](CHECKPOINT-b90-performance.md).

## Release and storage

The reviewed movement/gameplay source passes the full 21-module smoke suite in
309 seconds. Native images then exposed overlapping Shared Cup dashboards and
legacy status labels. The two-file HUD correction passes 45 state/layout checks,
37 recap checks, four actual co-op visibility checks and the focused UI/feel
smoke (75 checks plus locale). Revised-pack native review passes 53 checks with
eight captures covering two/six local players at 1280×800 and 1280×720. Each seat
retains its own item, rank, lap, hops and warning; the scene has one map and clock.
All native platform artifact gates pass; Windows/macOS/Android validation is
artifact-level, with native GPU review on Linux. Browser checks pass eight
ordinary-input cases with 25 captures, all 21 served artifact hashes matching
and no live script, engine, page or request errors. They cover Quick Soccer,
movement/shooting/jump, pause/lobby Shared choice, Cup warmup/hop/reset and
ordinary acceleration/steering through a bend and into the fence. Browser
scope is one human plus a CPU and muted audio, not a listening or full-Cup test.

One editor import CowData destruction diagnostic is retained. All 4,073 changed
decompressed scene resources match byte-for-byte after masking only validated
import-generated node IDs and 78 autogenerated body-name suffixes. Geometry,
material, collision, animation and hierarchy bytes do not change. All other
imported payloads and asset/data files match; only the two approved compiled UI
scripts differ. An independent bell-tower sample confirms the comparison.

Public verification passes six exact signed channels, 84 server artifact hashes,
seven HTTP range responses, all 15 deployed Web assets, isolation headers and
relay health. Full content is 568,499,184 bytes, SHA-256
`ebef72ee9373ad934281945e74d93755cf2db4b95fffecf7f9537de105ae1da6`.
Web content is 335,161,000 bytes, SHA-256
`673e8c01a48707c74ee601c30947f8d718e16d20fe03af6679fe07b60839bc75`.

Both guarded device installations pass actual retail world-ready, version,
full-pack and private retained-updater-selection checks. This headless startup
check is not a Party loading benchmark. Deck preserves 274 userdata, 279 Steam
and 16 existing install files; Pop preserves 46, nine and 15 respectively. Steam
was not restarted, normal launchers/arguments remain unchanged, and all test
processes/locks are released. Known Skeleton/dummy-renderer diagnostics remain
in the logs; unexpected runtime/script errors are empty. Evidence is under
`build/b90/release-install/{deck,pop}/` and `build/b90/final/`.

No human group balance/listening test or thermal-soak claim is made. This pass
fixes shootout performance; the earlier sub-ten-second startup goal and broader
four-view Cup performance targets are not claimed achieved.

The distribution server lacked room for another release. Six obsolete browser
exports were copied to `/mnt/data_pool/greenville/update/web-history/hsna-play-releases`,
verified file-for-file by size and SHA-256, then removed from their old server
archive paths. All 54 original files (2,196,584,536 bytes) remain locally archived;
active and previous browser builds and all native releases remain served.
Evidence: `build/b90/release-storage/archived-web-proof.json`.

After public verification and both guarded installations, exact-file cleanup
removed 85 entries across the workstation, Pop and Deck. Ordinary redundant
payloads total 9,763,917,995 logical bytes; another 24 staging hardlink names
represent 2,627,628,928 bytes without reclaiming their published payloads.
Both measured Linux packs, the raw first Web pack used in the scene comparison,
137 retained files and 24 published payload references pass retained checks.
Source, logs, screenshots, manifests, real player data and active installations
remain. These byte totals describe files, not measured physical free-space gain.
Reports and unlink journals: `build/b90/cleanup-evidence/final-summary.json`.
