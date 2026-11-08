# b89 performance evidence

The final measured candidate improves High Quick Party startup by about 5.3 seconds
and reduces several recurring costs. The requested targets remain unmet: native
Deck Quick Party takes 19.17–19.27 seconds at the default High quality, four local
High/Auto views average about 24 fps on Deck, and the same scene averages 55–57 fps
on Pop!_OS. This is a measured checkpoint, not a claim of reliable 10-second startup
or sustained 30/60 fps.

## Measurement identity and conditions

Candidate6 was frozen on 2026-11-08 at 22:43:42 UTC. Its full PCK is
`build/b89/performance/candidate6/candidate6.pck`, SHA-256
`c64182684785a320f8a6b2c8dd67154306fac5e9e5d0768b5d40d89b24df267f`.
`build/b89/performance/final-owned-source.json` verifies that all 11 performance
runtime/generated files match this snapshot. The separately exported release
artifacts have their own provenance; these timings belong to this candidate.

Frame-rate comparisons use the native Godot 4.8.beta1 inspector engine with each
frozen full pack: Unity Cup round 2, Autumn at 17:00, seed 8901, four moving local
players and two CPUs. Players receive ordinary mapped inputs. All four split
cameras render, all six physical riders remain active, and every sampled case
passes movement, view, playing-state and rig checks, including 66 unfrozen bodies
and 60 joints. Two successive 20-second windows are reported separately. Deck
runs at 1280×800 with 30 Hz physics; desktop runs at 1920×1080 with 60 Hz physics.
This frame-rate fixture uses the official engine, not the stripped retail binary.

Quick Party uses the actual installed retail executable and libraries copied
byte-for-byte beside the candidate pack. The external wall clock begins before
process launch. The fixture presses the focused Quick Party title button after
the first rendered-title marker and proves ordinary driving/jumping afterward.
It uses a remembered one-human/five-CPU setup and includes the normal three-second
countdown. Polling is bounded at 50 ms. Fresh private profiles receive copies of
the existing Deck world, shader and Vulkan caches plus the shipped pipeline seed;
OS caches are not flushed. These are repeatable isolated-profile measurements,
not fully cold-machine first launches.

Final High cases use normal motion, including physical replay-pose recording.
Earlier Deck Ultra comparisons retain the existing Reduced Motion preference;
desktop Ultra comparisons use normal motion. Quality and Auto resolution are
explicit in the records. Manually selected Native quality is respected. Existing
save/settings files, installed runtime, launchers and Steam configuration were
preserved and verified. Tests hold device locks and stop only their own processes.

## Results

| Native Deck Quick Party | First rendered title | Process to control | Click to control |
| --- | ---: | ---: | ---: |
| Candidate5 High, before High seed | 4.26 s | 24.50 s | 20.14 s |
| Candidate6 High, repeat 1 | 4.22 s | 19.17 s | 14.89 s |
| Candidate6 High, repeat 2 | 4.26 s | 19.27 s | 14.94 s |
| Candidate6 Ultra | 3.85 s | 14.91 s | 10.99 s |

The High improvement is 5.23–5.33 seconds, approximately 21–22%, without changing
the selected quality. Its first covered preparation interval falls from 16.68 to
11.38 seconds. Ground preparation falls from 4.47 to 2.02 seconds and nearby
scenery from 3.18 to 0.73 seconds. City creation remains the largest covered
stage, at 6.52–6.63 seconds; the first title also still needs roughly 4.2 seconds.
Candidate5 Ultra repeats were 14.71 and 14.69 seconds, so the High improvement
should not be generalized to Ultra.

| Four local views, first / steady 20 s | Average fps | p95 frame time |
| --- | ---: | ---: |
| Deck b88, Ultra/Auto, Reduced Motion | 23.87 / 22.06 | 59.59 / 58.10 ms |
| Deck candidate5, Ultra/Auto, Reduced Motion | 23.98 / 23.68 | 60.82 / 55.46 ms |
| **Deck candidate6, High/Auto, normal motion** | **24.07 / 24.10** | **60.88 / 55.01 ms** |
| Desktop b88, Ultra/Auto, normal motion | 40.22 / 41.27 | 31.18 / 33.07 ms |
| Desktop candidate5, Ultra/Auto, normal motion | 41.83 / 44.38 | 30.08 / 30.92 ms |
| **Desktop candidate6, High/Auto, normal motion** | **55.01 / 57.05** | **22.60 / 22.17 ms** |

High and Ultra rows are different quality settings, not an isolated before/after
comparison. The desktop b88 cap was 120 fps and the current cap is 60 fps; all
reported averages remain below 60. Candidate5 High Deck results were a faster
25.14/25.43 fps. They remain in the raw record, but the final claim uses the slower
candidate6 results. Short samples do not establish thermal-soak performance or
human controller feel.

Final High Deck sums measured GPU work across the four actual viewports at
8.36/9.23 ms, with physics at 13.94/14.47 ms and process at 10.16/9.29 ms per
rendered frame. Physics and nested spans cannot simply be added: slow rendering
can include more than one physics step. These results indicate substantial
non-GPU work remains; they do not identify an exact engine-internal bottleneck.
Physical pose capture averages 0.053/0.056 ms per rendered Deck frame and
0.010/0.011 ms on desktop. It is enabled in these final normal-motion cases.

## Changes retained

- Hidden split viewports start and remain disabled. Replay temporarily owns the
  visible 3D presentation, disabling original split/root views and restoring the
  current configuration afterward. Detached-tree teardown and overlapping loading
  covers are handled without restoring stale preferences. Racing riders also
  avoid a redundant ground query.
- Party with at least three separate local views, Auto resolution and High/Ultra
  quality uses earlier tree LOD handovers. The existing near/mid/card thresholds
  are reduced; combined distant cards overlap by 100 m and retain the 1290 m
  horizon. Streaming applies the policy to arriving geometry. Leaving the mode
  restores the original values. Shared views, two players, Story and Native
  resolution retain their existing policy.
- The 64×64 foliage interaction field decays/recenters only active texels while
  preserving its texture values exactly. Same-pack Deck A/B reduces the field
  span from 0.843/0.855 to 0.183/0.200 ms per frame; fps changes from 23.83/23.18 to
  24.59/23.67. A 2400-frame kernel comparison falls from 1.549 to 0.292 seconds.
- Party ambient scheduling uses a conservative padded rectangle around **all**
  human and CPU contestants. Nearby pedestrians and traffic retain normal work.
  Distant pedestrians update at 10 Hz and reuse existing animated-card LOD;
  distant traffic uses at most 10/5 Hz with accumulated elapsed time. It applies
  only to Auto with at least three local views. Same-pack Deck traffic spans fall
  from 1.208/1.342 to 0.853/0.960 ms; overall fps gains are modest. Crowd cost is
  not lower in every steady sample. Contestant rigid bodies are never culled.
- Native crowd script loading overlaps covered preparation, with readiness
  awaited before use. Direct Quick Party shares immutable resource preloads and
  CPU ground preparation after the loading frame. Pending resource reads drain
  before synchronous construction. High now receives a genuine portable Party
  tile seed; concurrent/preseed results are keyed by quality.

There is no speculative next-venue prefetch change. Whole-world hiding, tiny-prop
culling, hidden-LOD animation suppression, reduced terrain/shadow probes and a
separate rendering thread were diagnostic experiments and are not shipped. The
separate-thread probe emitted repeated native `self_list` errors and was stopped;
the rendering model and updater ABI remain unchanged. No world-builder geometry
source changed in this performance pass.

## Genuine High archive and validation

A fresh private native bake using candidate5's exact packed geometry sources,
High quality and density 1.0 built 26 near-venue tiles covering eight Party venue
rings. It took 100.021 seconds and produced 416 arrays / 442 archive entries with
2,011,308 vertices. It reused zero user tile arrays, reached full collision
coverage in every requested ring, and ended with no pending jobs. Provenance
records 70 exact geometry inputs. No global world regeneration was performed.

`tools/bake_b83_party_tiles.gd` accepts High/Ultra explicitly.
`tools/bake_party_tile_seed.py --quality High --bake-report <report> --write`
requires the completed native bake and validates quality, density, version,
source inputs, cache key and every inventoried payload before packaging. It
writes separate High files and preserves Ultra. Packaging reports zero geometry
rebuilt because the prior native bake already derived the arrays. The High
archive is 23,391,644 bytes, SHA-256
`912fe194a223afb3c4b6b438149468527fddf20a1e5567910ebbb41fe08fcba6`.
The manifest is tracked; the generated binary remains excluded by the repository's
source-only policy and is retained in release packs.

| Focused validation | Result |
| --- | ---: |
| Render/view/replay policy | 20 / 20 |
| Exact foliage field, including 480-frame dense reference | 4 / 4 |
| Ambient scheduling and accumulated elapsed time | 15 / 15 |
| High covered preload and cancellation | 6 / 6 |
| Quality-specific preseed coordination | 12 / 12 |
| Native tile-baker identity guards | 12 / 12 |
| Existing Ultra archive | 137 / 137 |
| New High archive | 458 / 458 |
| Generator read-only guards | 5 / 5 |

The original broad interaction fixture timed out after a movement/decay failure;
it is not claimed as passing. The unchanged field portion was then run in its
actual world against both the old dense implementation and the new sparse one;
both pass identical motion and full decay. A candidate5 Quick run that reached
control but then hit a partially read automation command was excluded from
successful-run summaries; command publication was fixed with an atomic rename.
Other aborted/interfered-with probes remain identified in the checkpoint.

## Evidence and tools

The machine-readable index is
`build/b89/performance/checkpoint.json`. Bounded raw reports, source/engine
identities, logs, screenshots, frame arrays and preservation guards are under
`build/b89/performance/deck/` and `build/b89/performance/pop/`.
Final cases are `candidate6-high-motion`, `candidate6-high-quick1`,
`candidate6-high-quick2` and `candidate6-ultra-quick1` on Deck, and
`pop/candidate6-high-motion` on desktop. High bake evidence is in
`build/b89/performance/high-seed/`. Focused logs are indexed under `build/checks/`.

Reusable fixtures are `tools/profile_b89_party.gd`, `tools/run_b89_deck.py`,
`tools/run_b89_desktop.py` and the corresponding `check_b89_*` performance checks.
The main [b89 checkpoint](CHECKPOINT-b89-party.md) records the separately owned
full smoke, gameplay, native UI and release-artifact gates.
