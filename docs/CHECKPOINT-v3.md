# v3 implementation checkpoint

Scope and acceptance: [SCOPE-v3.md](SCOPE-v3.md). This is work in progress, not a release acceptance report. Fable owns scope and independent visual review; Codex owns implementation review and integration. Bennett authorized overnight work, GPT-6-Sol implementation agents, and commits/pushes to main.

Verified source tranches:

| Commit | Change | Evidence |
|---|---|---|
| `09e25bb` | Focus-gated NPC/quest destinations and cached reachability | Full activities check passes; legacy blocked quests remain inert |
| `3f03162` | Integrated mode chooser, minimap, controls, festivals, airport and render poses | Focused player, UI, events and airport checks pass; Mac gallery returned for framing and art corrections |
| `16c9dc6` | Tap/hold vehicle selector, jetpack control, riding equipment | Focused player, movement, rider guards pass; final integrated visuals pending |
| `2b764e9` | Free-play calendar override with saved selection and cleanup; separate overhead storm and gradual snow cover | Focused events and weather guards pass; festival art separately underway |
| `aebb480` | Preserve authored terrain holes after streaming reload | Focused terrain reload guard passes |
| `65c659c` | Real address and fuzzy map search; shrink drawing bounds on zoom | Address, invalid number, typo, focus exclusion and retained pan checks pass |
| `65ca384` | Focus polygon export and offline real-address search index | Full converter completes; `python3 tools/check_focus.py` passes |

The exported focus covers 111.54 km² in five polygon components. Detailed buildings decrease from 107,880 to 36,252; roads from 8,784 to 4,305; sidewalks from 15,560 to 12,332; lamps from 24,503 to 15,530. All 21,342 living inventory trees remain in the source tree inventory. Runtime content gating, vista continuity, boundary rendering, and before/after resource evidence are still required for WP1 acceptance. Furman's campus footprint is an explicitly documented approximation in the focus source metadata.

The search index contains 19,909 explicit source addresses, 1,106 businesses, 3,644 streets, 48 landmarks, 591 neighborhood entries, and 65 parks. This does not imply address interpolation or universal address coverage.

The pre-fix Falls audit found a genuine render/collision discrepancy at four physical-drop positions: exact visual triangles were 0.51–0.67 m above the old GLB collider. The capsule settled 0.45–0.60 m below the visual surface. The replacement Falls core derives its visual and collision triangles from the same vertices. The subsequent 10,022-sample core audit no longer flags the four original physical drops under its provisional 0.35 m threshold. Review found that this one-sided tolerance does not establish the required ±0.05 m agreement; tighter measured drop evidence is still required. Two Falls mesh misses remain; 123 other offenders are unsupported or incorrectly draped Main Street ribbon samples across the terrain hole. Fable subsequently clarified capsule acceptance as ±0.05 m against geometric supported height. A 2 cm lattice evaluation of the rendered triangles measured support gaps of −0.3, +1.3, −3.5, and +0.2 mm; the vertical ray grid remains a separate strict check. Complete collision and photo-match acceptance are pending.

A terrain-streaming fix preserves authored holes after region reload; the focused unload/reload guard passes. A scratch Jolt experiment removes the Terrain3D normalization warnings, but worsens old Falls collision coverage (497 missing samples). The shared project has not switched physics engines. No claim is made that removing warnings alone fixes gameplay.

The baseline Mac Low/Mobile gallery is `build/v3-baseline/`, with cold launch-to-title 20,457 ms and Continue 3,377 ms. Output was 1280×720; Low's scale at the requested 1080 target produced internal 1536×864. New render reports record output and internal resolution separately. Final High/Low performance and memory gates remain open.

Three GPT-6-Sol agents own disjoint implementation queues: terrain/world audit and focus/search; UI, vehicles, weather, festivals and airport; Falls district, canopy and distance rendering. Codex reviews changes and runs Mac evidence. Detailed resumable process IDs and ownership are in the untracked `game-v3-sim` mailbox; enduring outcomes belong here and in the owning feature checkpoints.

Outstanding release gates include citywide zero-offender jank coverage; runtime focus enforcement; canopy and distance continuity; the full faithful Falls district; integrated UI/vehicle checks; authentic festival dressing and airport activity; downtown hero buildings and facades; zoo wildlife; journal minigames; population; full suite; Fable's exact-artifact visual acceptance; and release builds with verified packs. Existing passing focused tests do not satisfy those gates.

Fable accepted `build/v3-controls-core3/v3_selector.png` for the vehicle picker and `v3_storm_main.png` for the Main Street thunderstorm. Helmet/light framing, snow visibility, event camera obstruction, airport dressing/markings, and Falls geometry were returned. The complete gallery is evidence of work in progress, not overall visual acceptance.
