# v3 implementation checkpoint

Scope and acceptance: [SCOPE-v3.md](SCOPE-v3.md). This is work in progress, not a release acceptance report. Fable owns scope and independent visual review; Codex owns implementation review and integration. Bennett authorized overnight work, GPT-6-Sol implementation agents, and commits/pushes to main.

Verified source tranches:

| Commit | Change | Evidence |
|---|---|---|
| `16c9dc6` | Tap/hold vehicle selector, jetpack control, riding equipment | Focused player, movement, rider guards pass; final integrated visuals pending |
| `2b764e9` | Free-play calendar override with saved selection and cleanup; separate overhead storm and gradual snow cover | Focused events and weather guards pass; festival art separately underway |
| `65ca384` | Focus polygon export and offline real-address search index | Full converter completes; `python3 tools/check_focus.py` passes |

The exported focus covers 111.54 km² in five polygon components. Detailed buildings decrease from 107,880 to 36,252; roads from 8,784 to 4,305; sidewalks from 15,560 to 12,332; lamps from 24,503 to 15,530. All 21,342 living inventory trees remain in the source tree inventory. Runtime content gating, vista continuity, boundary rendering, and before/after resource evidence are still required for WP1 acceptance. Furman's campus footprint is an explicitly documented approximation in the focus source metadata.

The search index contains 19,909 explicit source addresses, 1,106 businesses, 3,644 streets, 48 landmarks, 591 neighborhood entries, and 65 parks. This does not imply address interpolation or universal address coverage.

The pre-fix Falls audit found a genuine render/collision discrepancy at four physical-drop positions: exact visual triangles were 0.51–0.67 m above the old GLB collider. The capsule settled 0.45–0.60 m below the visual surface. The replacement Falls core derives its visual and collision triangles from the same vertices. Its complete collision and photo-match acceptance are pending.

A terrain-streaming fix preserves authored holes after region reload; the focused unload/reload guard passes. A scratch Jolt experiment removes the Terrain3D normalization warnings, but worsens old Falls collision coverage (497 missing samples). The shared project has not switched physics engines. No claim is made that removing warnings alone fixes gameplay.

The baseline Mac Low/Mobile gallery is `build/v3-baseline/`, with cold launch-to-title 20,457 ms and Continue 3,377 ms. Output was 1280×720; Low's scale at the requested 1080 target produced internal 1536×864. New render reports record output and internal resolution separately. Final High/Low performance and memory gates remain open.

Three GPT-6-Sol agents own disjoint implementation queues: terrain/world audit and focus/search; UI, vehicles, weather, festivals and airport; Falls district, canopy and distance rendering. Codex reviews changes and runs Mac evidence. Detailed resumable process IDs and ownership are in the untracked `game-v3-sim` mailbox; enduring outcomes belong here and in the owning feature checkpoints.

Outstanding release gates include citywide zero-offender jank coverage; runtime focus enforcement; canopy and distance continuity; the full faithful Falls district; integrated UI/vehicle checks; authentic festival dressing and airport activity; downtown hero buildings and facades; zoo wildlife; journal minigames; population; full suite; Fable's exact-artifact visual acceptance; and release builds with verified packs. Existing passing focused tests do not satisfy those gates.
