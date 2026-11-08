# b89 · Better together · 2.57.0

Published **2026-11-08** at [swamprabbitsurfers.com](https://swamprabbitsurfers.com/).
Android code 80; updater ABI 4 remains unchanged. The native downloads, signed
updates and corrected browser build are live. The user authorized publication,
commit and push. Performance targets and human playtesting remain outstanding
as detailed below; this release does not claim those targets were achieved.

## Playing together

Quick Party starts the last accepted setup with currently connected controllers,
remembered names/costumes/vehicles and a CPU opponent for solo play. It does not
restore old device identities or attach Story saves. The full crew editor and
optional warmup remain available. Warmup now tracks each local rider's actual
passes, shots, pumps, tags, clean hits and other relevant actions, and shows the
current input bindings. Starting the match resets training scores.

Soccer distinguishes a low pass from a lofted shot, adds open rebound lanes, and
recognizes completed passes/assists without creating extra scoring rules. Foam
Tag has screened return pockets with two exits and temporary protection that
ends when firing. Bounce brings the landing routes closer together, separates
forgiving trampoline surfaces from contested gold circles and previews the next
gold destination. Launch Off retains unlimited swings, encourages teammates to
trade hits and supports vertical launch aim; this is aiming skill, not a claim
that every angle has equal strategic value. Cup courses add named landmark turns
and optional inside lines while preserving continuous progress. Incoming Popper
warnings take precedence over celebration text.

Scooter riders hold the actual grips while coasting and use a distinct push
cycle. Cycle poses follow steered bars and pedals, with continuous crank phase
when coasting or resuming. The physical ragdolls and authoritative scoring
geometry remain active. Replay footage combines bounded local physical poses
with the authoritative ball position at the goal. Visual copies can be skipped without rewinding players or scores.
Goals preserve their crossing before kickoff resets; the replay camera follows
the ball. Controller and keyboard input stays modal until the highlight ends.
Results offer an immediate rematch or a clear change-event action.

The selected Party music briefly lowers under goals, launches and results. Shot
volleys and ordinary bouncing do not pump music loudness; existing bounded sound
pools protect useful feedback. Audio assets and the supplied Liebestraume remain
unchanged in this release.

Community Ride now lets teammates prepare the welcome site while others scout
or carry its two banners. Work appears in the world incrementally, with a
persistent completed gathering. Semantic acknowledgments and reconnection/save
handling preserve contributions. Helping someone else complete the activity does
not hide the objectives when playing one's own mission afterward.

## Review and evidence

GPT-6 Astra independently reviewed source and native captures. Its findings led
to corrections for backwards sign faces, false tag/protection messages, hidden
item warnings, goal replay attribution/endpoint and the assisted-completion Story
save case. See `docs/design-b89-astra-review.md`.

Focused evidence lives under `build/b89/`. Final source passed:
`SMOKE SUITE PASS: 21 modules in 314 s`
(`build/smoke/20261108-174535`). Linux, Windows, macOS and Android artifact gates pass. Standard ABI 4
launcher/content splitting and signed local publication also pass. Final native
source matches the reviewed candidate; the Web-only export hook and generated
script UID sidecars are recorded separately. Windows, macOS and Android received
artifact checks, not device play sessions. Native hardware review used Linux.
The integrated native event review passes 108 checks across
seven locations; native vehicle contact passes 96 checks; native menu/warmup/
highlight/results review passes 14 checks. The final candidate6 menu review also passes 14 checks; the focused Foam/Cup
review passes 35 checks and visibly confirms clear owner crosshairs and readable
approach signs. A close split-camera pose can still crop a roadside board at the
edge; the HUD retains its landmark name. Actual two-peer goal playback passes
71 host and 87 guest checks, including a final goal arriving with results.

The first full smoke found a real cross-mode regression: the new physical crank
solver treated Story's temporary tumble as the persistent Party rig. A type guard
fixes it, and the release smoke now exercises an actual Story bike impact. The
focused movement smoke passes 18 checks; the failed full run remains preserved
under `build/smoke/20261108-173629` rather than being discarded. Automated checks establish functioning rules, transport and
presentation, not human enjoyment or audio comfort. The opt-in local-only Party
playtest logger and `docs/PLAYTEST-party-night.md` support real group testing.

## Performance and remaining limits

Final candidate6 Deck Quick Party reaches control in 19.17 and 19.27 seconds on
the actual default High setting, versus 24.50 seconds before the quality-specific
cache was added. Timing includes the normal title action and three-second
countdown. Private profiles receive copies of existing world, shader and Vulkan
caches; OS caches are not flushed. These are not cold-machine first launches.
Ultra takes approximately 15 seconds. The sub-ten-second target
remains unmet. The new High archive contains genuinely derived portable arrays
for 26 tiles around eight Party venues, with exact quality/source/hash checks;
it does not relabel Ultra data or change the user's selected quality.

Four moving local views and six active physical riders on the final High/Auto
candidate run about 24 fps on Deck and 55–57 fps on Pop!_OS. The 30/60 fps targets
remain unmet. Matched Ultra desktop measurements improved from 40.22/41.27 fps
in b88 to 41.83/44.38 fps in candidate5. Distant ambient scheduling and earlier
small-view tree LOD handover preserve contestant physics and nearby detail.
Physical pose recording costs approximately 0.05 ms/frame on Deck. Precise
configurations, p95 timings and sampling limitations are recorded in
[the performance report](CHECKPOINT-b89-performance.md); no thermal-soak or human controller-feel claim is made.
Real player data and normal installations are preserved during tests.

Actual ENet and production WebSocket relay transport are tested with imposed
latency, jitter and loss/stalls. Early physical-wrist transmission keeps all host
ownership, timing, continuity, reach and contact validation. Matched 160 ms RTT relay repeats pass 3/3; ENet at 250 ms RTT produces
contacts in 2/3 early-send trials versus 0/3 acknowledgment-only trials. The
remaining trial physically missed beyond the unchanged contact radius. Earlier
failed trials remain in the evidence; this is not a reliable-WAN-play claim. Full delayed Cup runs preserve item ownership, standings and rematches.

## Distribution and storage

The first browser export exposed a native-only Terrain3D array annotation in a
branch that Web never executes but still parses. The reproducible export helper
now replaces that annotation only in the staged Web file, including incremental
exports. Ten helper regressions and six existing Web export regressions pass;
the real no-addon stage fails before the patch and compiles afterward. Native
terrain, geometry caches and measured runtime files remain unchanged. The first
browser failure is preserved under `build/b89/browser-final/failed-terrain-annotation`.

The corrected final Web export passes ordinary-input browser review on the
Pop!_OS RTX 5060: Quick Party, live Soccer movement/charge cues, a natural
eight-goal CPU round, recorded soccer-ball/rider highlight, results, automatic
Foam Tag transition, changed lobby and warmup-to-fresh-match restart. All 21
served asset hashes match. There are no script, page or resource errors. The
Compatibility renderer emits one retained unsupported-FXAA warning when the
highlight starts; the highlight renders correctly. The browser was muted, so
this is not a listening test. Native checks cover controller highlight skip and
results rematch; those were not separately exercised in the browser.

Public verification passes six signed primary/legacy channels, exact hashes for
all 81 referenced server artifacts, seven download/installer range responses,
all 15 published Web assets, browser cross-origin isolation and relay health.
The live browser export is `play-releases/20261108T232101Z`. Evidence:
`build/b89/final/public-verification.json` and `deploy.log`.

The full Linux/macOS content is 568,475,604 bytes, SHA-256
`a56ef3ca3dddb36faa0b2f2955f8aa562ff82b0d6a409a51e1dc06b2dc9144b7`.
The final Web PCK is 335,073,948 bytes, SHA-256
`4cce92db21df19b797fdc199472a22942f2541fe3a35f38582a7506d84586145`.
Updates from 2.56.0 are 24,610,098 bytes for Linux/macOS and 7,994,923 bytes
for Android; older compatible versions without a delta receive full content.

Pop!_OS has the exact published 2.57.0 full package installed. Its actual retail
executable reaches world-ready in an isolated headless installation check; this
is not a rendered Quick Party startup measurement. A private copy of the old
signed updater selection retires correctly, and version/Main resource checks
pass. Hashes of 46 player-data files, nine Steam files and 15 preserved install
files remain unchanged. Normal launchers and arguments are preserved; Steam was
not restarted. The check retains known Skeleton disconnect and dummy-renderer
shutdown diagnostics, with no unexpected runtime or script errors.
Evidence: `build/b89/release-install/pop-install-summary.json`.

The Deck became unreachable before final installation. Its earlier performance
evidence remains valid, and the verified 2.57.0 package is staged there, but the
installed Deck copy has **not** been updated in this final step. The user
explicitly requested finishing without the Deck for now. Deck staging, data and
cleanup candidates are retained untouched.

Verified version-only bootstrap header refresh preserves all geometry payloads. Prepared-city and
static-detail checks pass, as does portable Party tile validation for a new
application version; no whole-world regeneration was performed.

Server maintenance removed only redundant gzip derivatives of inactive browser
releases after verifying their decompressed hashes against original files. It
reclaimed 2,988,842,870 bytes while retaining all original history and both active
and previous ready-to-serve browser builds. Evidence: `build/b89/release-storage`.

After public and Pop installation verification, guarded cleanup removed
26,497,389,391 logical bytes of redundant test caches and distribution/installer
payloads from the workstation and Pop. Every final package copy matched a
retained public archive, installed file or verified Web derivative before
removal. Source snapshots, current measured candidate6, generated inputs,
manifests, screenshots, reports, real user data and all published originals
remain. The Deck is excluded at the user's request.

The separate-thread diagnostic log is preserved losslessly as `godot.log.gz`,
with decompressed SHA-256 verification and `godot.log.gzip-mapping.json` beside
it in `build/b89/performance/deck/b88-controlled-separate/logs/`. Its size fell
from 3,113,408,573 to 10,606,022 bytes. Combined logical-byte reduction from these
local/Pop operations is 29,600,191,942 bytes (27.57 GiB); this is metadata
accounting, not a measured filesystem free-space delta. Exact unlink journals,
hash proofs and host reports remain under `build/b89/cleanup-evidence/`.
