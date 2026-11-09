# b90 shootout performance

The shootout slowdown has a specific cause: every physics tick assigns each
rider's mode to `walk`, even when it already has that value. The Player setter
rebuilds the visual on every assignment. Its physical pose and held-tool
attachments then have to be reconstructed. The released build repeats this work
for every rider, every tick; its first local rider also lacks a persistent rig
between ticks.

`game/party/ground_shootout.gd` now assigns the mode only when it must change.
The fix preserves the existing visual, skeleton, tool, rigid bodies and momentum.
Movement rules, scenery, cover, actors and physics fidelity are unchanged. Other
foot-event preparation paths already guard this assignment, so the Player setter
and unrelated event code were not changed for this fix.

## Isolated Deck comparison

The baseline is the published full 2.57.0 pack, SHA-256
`a56ef3ca3dddb36faa0b2f2955f8aa562ff82b0d6a409a51e1dc06b2dc9144b7`.
The fixed comparison uses that same pack and engine, substituting only the new
shootout module **before** any round preparation. The substituted source hash is
`67a5696f1752ee0997546eaa10a1988de4b1de397c9b8fed322ae85a18202006`.
Final combined-source verification is recorded separately below.

All cases use High/Auto at 1280×800, 30 Hz physics, normal motion, the same Unity
Park round, seed 8901 and Autumn 17:00 lighting. Four local players receive ordinary
mapped movement and firing inputs; two CPUs use their existing AI. The split case
renders four views; the shared case renders one view for the same six riders.
Each row contains two consecutive **20-second wall-time** windows.

| Case | Average fps, first / steady | p95 frame time, first / steady |
| --- | ---: | ---: |
| Released split baseline | 2.63 / 2.59 | 422.65 / 391.30 ms |
| Fixed split | 31.88 / 31.20 | 35.84 / 35.86 ms |
| Fixed split repeat | 31.46 / 30.45 | 35.52 / 37.58 ms |
| Released shared baseline | 2.68 / 2.62 | 403.52 / 389.65 ms |
| Fixed shared | 38.06 / 37.75 | 32.40 / 32.93 ms |

The released baseline advances only 5.3–5.4 seconds of game simulation during
each 20-second wall window. The fixed cases advance at real time while handling
119–128 actual shots per window. The same navigation and firing policy is used;
the baseline's simulation cannot keep up, so it naturally travels and fires less
over the same wall duration. This is a defect reproduction, not a healthy baseline
with artificially reduced physics work.

All fixed windows retain six rigs, 66 unfrozen bodies and 60 joints, with **zero
rig identity changes** at sampled intervals. Every local player moves, every
intended view renders, and every sampled frame remains in active play. The
baseline repeatedly replaces its five sampled rigs and loses player one's rig
between ticks. The fixture explicitly records that known failure rather than
claiming the baseline passed physical continuity.

The four-view averages clear 30 fps in this workload, but p95 frame times still
exceed 33.3 ms. This is not a locked-30-fps or thermal-soak claim. No broader GPU,
LOD, physics or actor-count reduction is part of this fix. Native screenshots of
both fixed view modes were reviewed. Existing shared-camera labels can still
overlap when several riders cluster together.

## Regression and isolation

`tools/check_b90_shootout_prepare.gd` passes 11 checks using actual six-rider event
preparation. Sixty repeated preparation ticks retain visual, skeleton, tool, rig
and body identities and pre-existing body momentum. A genuine bike-to-walk
transition still occurs, then remains stable, with unchanged shootout movement
rules. A negative control using the original released module fails exactly the
two identity-preservation assertions, with exit 1 and no script error. The final
positive run passes again. The main smoke also gains a separately owned fast
shootout visual-identity assertion.

The reusable workload is `tools/profile_b90_shootout.gd`, run through
`tools/run_b90_deck.py`. The driver uses an exclusive device lock and private XDG
directories, copied Deck world/shader/Vulkan caches and the shipped pipeline seed.
OS caches are not flushed. The official native Godot 4.8.beta1 inspector engine
runs the exact full pack; this is a real GPU workload, distinct from a retail
startup benchmark. Runtime, pack, fixture and override identities are recorded.
No real save/settings change occurred. The temporary Steam launch handoff restores
the exact normal launcher before the fixture starts. Final checks find no test
game process, a free device lock and the original launcher hash.

The first discovery run, `baseline-split1`, inherited a simulation-time timer and
failed physical-rig validation. It is preserved as diagnostic evidence; the table
uses the corrected wall-time run, `baseline-split2`. Its fixture bytes exactly
match both fixed split runs and the shared pair.

Raw reports, screenshots, executed scripts, driver guards and logs are in
`build/b90/performance/deck/`. The compact index is
`build/b90/performance/checkpoint.json`. Positive and negative-control logs are
`build/checks/check_b90_shootout_prepare-20261109-003619.log` and
`build/checks/check_b90_shootout_prepare-20261109-003551.log`.

## Combined-source candidate

The full exported 2.58.0 candidate, including the camera, on-foot animation and
other agents' changes, is 568,492,400 bytes, SHA-256
`8ea3681730347e27d6da804d54e591379ce8e0cf264153b8daa33131d278ac2a`.
It passed one 20-second window per mode with no script substitution:

| Exact combined candidate | Average fps | p95 frame time | Actual shots |
| --- | ---: | ---: | ---: |
| Four split views | 31.94 | 36.88 ms | 120 |
| Shared camera, same six riders | 37.18 | 32.77 ms | 123 |

Both runs retain all six complete, unfrozen, identity-stable rigs. Every local
player moves, every intended view renders and simulation keeps real time. Both
drivers exit successfully without runtime errors and preserve the real player
files. Final screenshots were reviewed. The raw cases are `final-split` and
`final-shared` under the same evidence directory.

These numerical checks use the official native inspector engine with the exact
exported pack. The retail template rejects `--main-pack` and does not execute the
external fixture through `--script`, so no extra retail-fixture result is claimed.
The separately guarded installation exercises the actual retail executable and
its normal adjacent-pack/updater path. Its world-ready smoke is installation
evidence, not a substitute frame-rate measurement.

A later visual review found a shared Cup HUD overlap. The replacement changes
only the racing dashboard layout and shared-race pill visibility; shootout,
world, physics and animation behavior remain unchanged. The earlier results
above remain evidence for the prior candidate, not the final artifact.

## Revised release pack

The revised full 2.58.0 pack is 568,499,184 bytes, SHA-256
`ebef72ee9373ad934281945e74d93755cf2db4b95fffecf7f9537de105ae1da6`.
Its one final four-view window averaged **31.57 fps**, with **36.86 ms p95**,
over 20.017 seconds of wall time. Simulation advanced 19.967 seconds and the
riders fired 121 actual shots. The unchanged High/Auto workload retained all
six rigs, 66 unfrozen bodies and 60 joints with zero sampled identity changes.
All local players moved, all four views rendered and every sampled frame
remained in active play. No runtime or script errors occurred.

The final case is `build/b90/performance/deck/release-split-ebef72/`; its fixture
hash matches the prior combined-source checks. The screenshot was reviewed,
the driver exited successfully, and before/after player files match. The
normal launcher is restored, the device lock is free and no test process
remains. The same inspector-engine and short-window limitations above apply.
Shared mode was not rerun for this race-UI-only replacement.

After signed public verification, the guarded installer installed this exact
full pack on both Deck and Pop. Both actual retail executables reached a ready
world, and private copies of older update selections were correctly retired.
Real player data, Steam configuration, normal launchers and preserved extras
matched their before-install hashes. All device and install locks were released.
`build/b90/release-install/installation-summary.json` indexes that independent
installation evidence, including retained known engine diagnostics. It is not
an additional frame-rate or startup benchmark.
