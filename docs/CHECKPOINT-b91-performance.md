# b91 native Deck performance evidence

The final measured candidate averages 32.58 FPS in Shared Cup and 32.85 FPS in
Shared Fort Fight with four local players and six physical rigs. Their p95 frame
times remain above 33.33 ms, so these are not locked-30 results. Four-view Cup
and Fort improve to 24.82/25.30 FPS and remain below target. Bounce averages
29.75 FPS in the earlier complete candidate; its gameplay code is unchanged in
the later pack. These are bounded 20-second measurements, not a claim about
every course, camera, device, or the player's saved Ultra/Native profile.

## Method and artifact identity

The initial full 2.59.0 PCK is
`46f892cd584ea5a4a5c7120dec15f22f908846ac503d068726ba75674aee536d`
(568,536,896 bytes). The official 4.8.beta1 inspector executes an external
SceneTree fixture against that unmodified pack on the actual Deck display.
The retail template does not accept the external-fixture launch mechanism;
retail installed-world validation is a separate release step.

The fixture uses 1280×800, High/Auto, the Mobile renderer, normal motion, four
drawn local viewports, four ordinary Player movement/look/action maps and two
CPUs. Every sampled physical state retains six rigs, 66 unfrozen bodies and
60 joints. The existing Deck physics rate is 30 Hz; the fixture does not change
it. Windows use elapsed wall time and report simulation advancement separately.
No gameplay script, quality density, physical rig, or world collision is
overridden during these windows. All events use the actual city and terrain.

Item grants/course positioning and detail-camera captures occur outside every
timed window and are labeled as staged scenarios. They verify all five new Cup
items through owned gear input, Bounce contacts/fall/return presentation, and
the actual Fluor Field Fort Fight scene. They do not establish the frequency
of naturally acquired items or an item-specific frame-rate bound.

## Initial candidate results

| Case | FPS | p95 frame ms | Simulation seconds | Physics ms/frame | Process ms/frame |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cup, first complete run | 23.04 | 57.01 | 20.03 | 14.90 | 10.19 |
| Bounce, same process | 29.75 | 39.10 | 20.07 | 8.79 | 9.61 |
| Fort Fight, same process | 22.42 | 55.75 | 19.27 | 18.60 | 9.94 |
| Cup, same private cache repeated | 22.90 | 57.36 | 20.10 | 14.85 | 10.48 |
| Cup, streaming diagnostic repeat | 22.92 | 55.67 | 20.07 | 15.04 | 10.44 |

The first complete run passes 58 assertions. Fort Fight produces 16 actual
ball launches, 12 destroyed fort blocks and two tags during its timed window.
The warm Cup repeat reuses the same private XDG data/config/cache/state trees
without flushing, and produces no meaningful improvement. Its measured
`party_game` span is 2.98 ms/frame and world `pump` is 4.47 ms/frame. GPU time
summed over active views is 8.39 ms/frame. Nested spans such as `party_game`
inside `party_tick` are not independent costs and must not be added together.

The pipeline counter records all engine pipeline counters, including background
specialization work. Its 42/45 increments in the first/repeated Cup windows do
not establish synchronous shader stalls as the cause of low FPS. The repeated
run is evidence that reusing the private cache alone does not remove the cost.

## Streaming diagnosis

The actual saved Deck preference is Ultra/Native. Only those two fields were
read from real settings, and neither was changed. The High/Auto measurements
characterize that explicit profile instead of claiming to reproduce the saved
choice.

The production `party_auto_profile()` originally admitted only Ultra/Auto on
Deck. High/Auto therefore bypassed the existing safe one-millisecond background
budget. During the diagnostic repeat all 459 timed frames used the normal
budget, the recorded reason stayed `profile`, and spatial-check/limited-frame
counters stayed zero. At the start, all four human views and their velocity-ahead
points had complete 160 m scenery rings and no nearby sidewalk/downtown jobs.
At the end, moving racers reached rings at 0.846 completion with one nearby
downtown job each. Thus eligibility can save background work when scenery is
ready, but the existing spatial guard must keep restoring the normal budget
when racers approach incomplete scenery. No world geometry cache change is
needed to fix profile eligibility.

The read-only diagnostics add per-half-second policy snapshots. Their full
spatial queries run outside the timed window. The Env-only fix now admits
High/Auto as well as Ultra/Auto on Deck. Eighteen actual Env boundary checks
pass, including all explicit resolutions, Story and non-Deck exclusions. All
25 existing World safety checks also pass, including incomplete rings,
velocity-ahead scenery, collision jobs, teleports, loading and travel.
The rebuilt candidate below measures this eligibility change and the
independently tested Cup immutable-position cache together.

## Rebuilt candidate

The second full PCK is
`1f916cca44e64312772335e68eb048b2b0ebb944a65ebc4e84ae578bb138f3e6`
(568,537,600 bytes). It includes the Cup position cache, Env eligibility fix,
and removal of overlapping Fort billboard text. Both measurements reuse the
same private cache, settings, existing 30 Hz physics and ordinary-input fixture.
The paired run goes directly from Cup to Fort; the first run included Bounce
and staged captures between them. Results describe the combined candidate,
not isolated causal attribution for each edit.

| Second candidate, split | FPS | p95 frame ms | Simulation seconds | Physics ms/frame | Process ms/frame |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cup | 24.82 | 52.64 | 20.07 | 12.44 | 10.09 |
| Fort Fight | 25.30 | 53.03 | 20.03 | 16.51 | 9.98 |

The paired split run passes 26 assertions with no live engine/script errors.
Fort Fight produces 15 launches, ten destroyed blocks and two tags. Cup's
`party_game` span falls from 2.98 to 1.49 ms per drawn frame. Normalized by the
30 Hz simulation advancement, this is approximately 2.27 to 1.23 ms per step.
The safe streaming cap applies during only 22 of 497 Cup frames; nearby scenery
is incomplete for the remainder. Fort has complete terrain rings at the end
but five nearby sidewalk collision jobs pending for each local view, so the
cap correctly applies during none of its 506 frames. Neither split result
meets 30 FPS.

An ordinary Shared-camera comparison retains the same four local players and
all six physical rigs while drawing one world view. It changes no saved
preference. The final valid samples are:

| Second candidate, Shared | FPS | p95 frame ms | Simulation seconds | Physics ms/frame | Process ms/frame |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cup | 32.58 | 37.21 | 20.00 | 10.02 | 9.85 |
| Fort Fight | 32.85 | 35.79 | 20.03 | 13.26 | 9.50 |

All four Cup humans advance 345.5–349.1 m on the actual course through ordinary
bicycle throttle/steer input. The original and revised split samples also pass
this stricter retrospective progress audit, with every human advancing at least
345 m. Fort Shared produces 15 physical launches, 12 cover destructions and two
tags. Both Shared cases retain four owned input maps and all 66 physical bodies.
Cup's safe streaming cap applies during 32 of 652 frames. Drawing one world
view lowers render submission cost without removing physical players.

The first Shared Cup attempt is **excluded**: its fixture incorrectly applied
walk-only world-relative controls to bicycles. Although riders moved, they
failed to make course progress. Its 43.33 FPS figure is not racing-performance
evidence. The corrected fixture applies world-relative inputs only in walk
mode and requires every human racer to gain at least 40 m of real course
progress. This was a fixture correction; the production pack is unchanged.
Fort uses walking controls, and its independent launch/hit checks and sample
remain valid. The invalid Cup report is retained with explicit case-level
validity in `candidate1f-shared/workload-validity.json`; course progress for
every candidate is in `build/b91/performance/course-progress-audit.json`.

## Evidence and preservation

Reports, runtime logs, exact executed fixture copies, screenshots, hardware
samples, pack/engine hashes and before/after protection manifests are under:

- `build/b91/performance/deck/candidate46-all2/`
- `build/b91/performance/deck/candidate46-cup-warm/`
- `build/b91/performance/deck/candidate46-high-stream/`
- `build/b91/performance/deck/candidate1f-split/`
- `build/b91/performance/deck/candidate1f-shared/` (Fort valid; Cup excluded)
- `build/b91/performance/deck/candidate1f-shared-cup-valid/`

All valid cases complete without live script/engine errors and preserve all
554 protected player, Steam and launcher files. The Steam handoff restores the
original launcher before the fixture starts. Only owned test processes are
stopped; the user's desktop game is not touched. Real saves/settings are never
used as the fixture's writable XDG directory.

An initial attempt omitted the inspector-only Terrain library alias and was
stopped before measurement. It has no valid FPS result and is retained under
`candidate46-all-invalid-missing-inspector-library/`. The corrected alias points
to the exact exported release library and does not alter the PCK. Known renderer
teardown diagnostics after the completion marker remain separate from the
clean live-game logs; they are not hidden as gameplay passes.

The intact-fort actual-world capture is
`candidate46-all2/fort-fight-fluor-field-preview-ready.png`. Bounce detail shots
show the real physical fall and bounded plume, although one custom inspection
angle partly crosses a support post. No geometry was hidden to improve them.
Final split/Shared Cup and Fort screenshots were inspected: course, four-seat
dashboards, field, physical balls and cover are visible. Shared Fort participant
names can overlap when teammates cluster at a tee. The profiling-only FPS
overlay crosses P2's top HUD corner in some split captures.

## Published retail installation

After signed public verification, the guarded Deck installation of 2.59.0
completed with the exact `1f916cca44e6…138f3e6` full PCK. The actual retail
executable, launched headlessly against private updater data, reported
`okay=true` and a ready world at 19,693 ms. This is separate from the inspector
FPS windows and is not an interactive process-to-control measurement. It does
not establish the under-ten-second startup target.

The private updater clone had no retained active selection before launch, and
had neither an active selection nor a trial marker afterward. No retirement
of an old selection is claimed for this run. The exact installed pack reports
2.59.0, and all eight replaced runtime members match the published package.
All 273 protected player files, 279 Steam files and 16 preserved install files
remain unchanged. Steam was not restarted; the original launchers remain
byte-identical. The final process/lock/staging-sibling check is clean.

The first installation attempt reached the runtime smoke marker, but merging
stdout/stderr let known Skeleton teardown diagnostics interrupt its JSON in
the middle of the `position` key. The evidence parser rejected that malformed
line, and the installer rolled back. The complete prior install was verified
byte-for-byte afterward, along with protected data. That failed case and its
raw log are retained; its broken result was not repaired into a success claim.

The evidence helper now saves raw stdout and stderr separately, parses the
structured marker from stdout alone, and audits both streams for errors.
Six regression assertions replay the actual failed fragments through the new
logging function, including preservation of stderr and an unknown-error
negative control. A fresh retail retry then passed. Known Skeleton disconnect
and dummy-renderer teardown diagnostics remain in `runtime-stderr.log` and
the runtime report; unexpected errors and live script errors are absent.

Installed proof is under `build/b91/release-install/deck/`, including
`result.json`, `runtime-result.json`, `installed-after.json`, both protected
manifests and `post-install-state.json`. The failed original is retained under
`installation-2.59.0-failed-log-interleave/`; the logging regression and helper
revision hashes are recorded alongside the installation evidence.

After explicit root approval and exact public/installed/protection guards,
seven redundant remote test/staging payloads totaling 1,799,759,175 bytes were
removed. The installed game, player/Steam files, logs, screenshots, manifests,
source fixtures and local measured PCKs remain intact. The cleanup journal is
`build/b91/release-install/deck/cleanup-journal.json`; all device/install locks
are released and no test process or staging sibling remains.
