# 2.61.0 / b93 — Party fun pass, integration checkpoint

Release status: **not exported, not committed**. This records the Party Mode side of the b93 working tree after the
integration pass of 2026-11-11 (hub refactor, cross-game verification, Cup driving review fixes, legacy removal).
Version, exports, publication and hardware numbers are the release owner's and are not claimed here.

## Player-facing changes

- **Party Games night is five events**: Unity Park Soccer, Unity Park Foam Tag, Bounce Bump, Fluor Field Fort Fight and
  the new Reedy River Duck Derby, which is always last and counts double (win 6, tie 2 each). The results card names up
  to three MVP callouts per event, holds for 6 s, and later events count down for 2.5 s instead of 3.
- **Reedy River Duck Derby (new)**: toss a rubber duck from the RiverPlace bank on a timing meter, then steer it down
  the current, hop rocks, paddle-burst, bump rivals and pick a chute over the falls. Every place scores for the team.
- **Fort Fight** has three roles: mortar balls from the tee, charging with the bat (BONK riders and blocks), and a
  rapid-fire pitching-machine turret that overheats. Levelling a fort gives a FORT DOWN bonus and a rebuild.
- **Foam Tag** is a two-storey arena with stairs, decks and a bridge power-up; a hit is a full knockdown, chained tags
  score double and a trailing team reloads faster.
- **Soccer**: tap pass / hold shot, slide tackles, diving saves, a kickoff rush and golden-goal overtime on a tie.
- **Bounce Bump**: a landing Dive is a STOMP on everyone on the pad; the final stretch scores double.
- **Downtown After Dark**: lanterns and lit refuges score for runners, the last heat counts double.
- **Greenville Cup**: power orbs stack Speed, Sprint and Jump through the race, rooftop lines, a sprint meter, Poppers
  that knock a stack loose, a ghosted victory lap for finishers and a new results board and lobby.
- **Touch** (fixed in this pass, not played on a device): Duck Derby keeps the move stick and Jump (before, the duck
  could not be steered or hopped on touch); a Fort Fight turret seat keeps Use to hop off; the Cup has an Item button;
  Foam Tag has its Return button.

## Architecture after b93 (for the next person)

- `game/party/game_kinds.gd` is the one registry of Party kinds. Each game owns a plain-data descriptor in
  `game/party/kinds/<kind>.gd` (`const MODULE`, `static func descriptor()`): lobby copy, results name, goal line,
  clock, score unit, control hints, touch layout, who resolves Dive and Use, course picker, streaming, the state key,
  rider helper nodes and MVP award rows. These files have no preloads, so the lobby and touch controls read them
  without loading gameplay code. The header of `game_kinds.gd` documents every field, the module contract and the whole
  `party.state` schema (hub keys, roster fields, each kind's own key). Adding a kind = one descriptor file, one module,
  one line in `game_kinds.KINDS` and `playlist.KINDS`.
- The hub (`competition.gd`) no longer branches on kind. It resolves the module through the registry
  (`_game_module()`), and calls optional module hooks instead of reaching into games: `teardown()`,
  `release_rider(rider)` (stage end, every peer), `reset_rider(rider,row)` (once per rider per stage on the owner),
  `spawn_yaw`, `overtime()` (clock reached zero: return seconds to keep playing), `rider_locked`, `rider_ghost`
  ("finished but still playing": the Cup's victory lap), `apply_effect` (module-owned effect kinds),
  `knock_response(kind,extra)` (module-owned knockdown / stagger durations), `action_aim`, `remote_action`,
  `stage_goal`, `rider_status`, `hud_entries`, `hud_notice`, `hud_gauge`, `series_awards`, `result_place`,
  `arena_transform` (Shared-view framing) and a static `launch_xz`.
- Effects: `"bonk"` (knockdown), `"hit"` (shove) and the new `"stagger"` (brief stumble) go through `bonks.gd`; how
  long they hold is the module's `knock_response`. `"rescue"` takes an optional heading and carried speed for any game.
- Clock: modules call `party.cap_clock(s)` / `party.set_clock(s)`; they never write `state.remaining`.
- Riders: `party.riders()` (and the old `party._riders()`) return one read-only dictionary per physics tick; outside a
  tick each call is fresh. `party.riders_built` counts builds; `tools/profile_b93_party_tick.gd` asserts at most two
  per tick for every kind (measured: one).
- Still per-kind outside the registry, on purpose or left for later: `venues.gd` (venue centre per kind), the two
  batting endpoints on the hub (`batting_swing_up`, `batting_shaft_up`, gated by the descriptor's `swing_rpc`), the
  generic helper-node cleanup list in `_clear_stage`, per-game presentation in `participant_labels.gd`,
  `race_guidance.gd`, `party/audio.gd`, and the per-kind control help text in `ui/menus.gd`.

## Evidence (all headless, software or no renderer, 2026-11-11; logs under `build/checks/` unless noted)

| Check | Result | What it establishes |
| --- | --- | --- |
| `check_b93_party_night` (`--fps`, all scenarios) | 479 PASS, 0 FAIL, 1185 s (`check_b93_party_night-20261111-121801.log`, `build/b93/party-night/night*.json`) | Real countdown → play → results → next event on fixed physics frames with real CPUs and rigid props: a full-length five-event night (1 seat + 5 CPUs), the same night with 2 seats Shared and 4 seats Split (play clocks cut to 14 s), a full three-course Cup series incl. victory lap → board → next race, one Practice round + Play again for each of the seven kinds, Party Games → Cup → Practice in one session, Return and re-entry. Between events no rider carries another game's nodes, metas, `party_stats` flags, collision layers, hidden visuals, knock/ghost state; one course and at most one comic_fx pool exist; cards, MVP lines, the finale rule and the 6 s / 2.5 s timings hold. |
| `check_b93_party_night_net.py` | 238 PASS, 0 FAIL, 173 s (`check_b93_party_night_net-20261111-123757.log`) | Host + guest over real ENet: five events then a three-race Cup; the guest's stages, ledger, awards, headline and cards equal the host's; Return restores the guest's rider. |
| `check_b93_touch_kinds` | 184 PASS | Touch layout per descriptor at three sizes (see Player-facing changes). |
| Cup review Scope A: `check_b93_cup_rules` 34, `check_b93_cup_lifecycle` 108, `check_b93_cup_net.py` 26, `check_b93_cup_cpu` 364 (full matrix, clamp never fired, no honest rider rejected) | all PASS; failing-first logs in `build/b93/party-night/cup-scope-a/` | A1 late sample no longer strands a guest (credit sized by time since the last accepted sample, re-acquire on the road, automatic return after 3 s), A2 no platform carry, A3 pickups need tracking, A4 per-rider pace bound, A5 pause does not arm the start, A6 CPU memory per race, A7 nothing of the Cup survives into Story, A8 toggled sprint. |
| Other Cup checks | `check_b93_cup_kart` 46, `_lines` 54, `_jump` 27, `_digital` 39, `_hud` 56, `check_b87_racing_progress` 28, `_flow` 99, `_net.py` 149, `_items` 23, `check_b88_racing_recovery` 9, `check_b91_finish` 14, `check_b90_cup_controls` 4, `check_cup_items` 19, `check_cup_position_cache` 43, `check_b90/b91_cup_geometry` 36 / 39: all PASS | |
| Whole Party check list on the final tree | 153 checks run: 109 PASS (4,588 assertions), 44 not passing (`build/b93/party-night/truth-final.tsv`) | Every one of the 44 was compared with a pristine pre-refactor copy of the tree (`truth-snapshot-rerun.tsv`): 38 fail identically there (older stale checks and peer scripts, listed below), 2 are now fixture-only files, 4 are environment / flaky (below). No failure was introduced by the refactor, the legacy removal or the Cup fixes. |
| Smoke `--only=scripts,feel,playtest,stream,title_ui,ui_layout,ux` | scripts 23, feel 19, title_ui 56, ui_layout 7, ux 16, playtest 71 PASS; **stream FAIL** 1 of 8 ("the place round the rider finishes loading after the ride (60 %, 20.0 s)") (`build/smoke/20261111-131338`) | The stream failure is world streaming under a loaded machine while world bakes were running; not Party code. The release owner must rerun the full smoke on the final tree. |

Not passing on the final tree, with cause:
- **Environment / flaky (pass and fail on identical code):** `check_b93_cup_lobby` (37/37 at 07:03, 32/5 "lobby scrolls" at
  1920×1080 with 3–6 seats at 13:10, in the real tree *and* in the untouched pre-refactor copy: something outside the tree
  changes the lobby height; for the Cup UI owner); `check_fort_fight_matches` (one statistical band: role shares, e.g.
  slugger 0.32–0.45 across runs against a 33–44 % band, also in the pre-refactor copy); `check_b93_duck_derby_net.py`
  (all assertions pass; the runner rejects the engine's "2 resources still in use at exit" line on some runs);
  `check_b83_party_tile_seed` (party tile data was being re-baked by the world agent).
- **Pre-existing, stale assertions about older behaviour (identical before this pass):** `check_b80_cup_sports`,
  `check_b80_soccer_cpu`, `check_b81_sports_audio` (10), `check_b88_audio` (1), `check_b82_party_hud_cache`,
  `check_b82_party_loading`, `check_b83_party_loading`, `check_b83_party_content`, `check_b82_sports_pose`,
  `check_b84_couch_ui`, `check_b85_couch_ui`, `check_b84_couch_view_lifecycle`, `check_b85_greenville_racing` (49/53),
  `check_b85_party_flow`, `check_b85_party_net.py`, `check_b85_racing_world`, `check_b87_bounce_yard`,
  `check_b87_bounce_net.py`, `check_b87_racing_visual_idle`, `check_b88_bounce_aim`, `check_b88_party_ground`,
  `check_b88_racing_skills` (101/2 roller lanes), `check_b88_ragdoll_bounce`, `check_b89_racing_depth` (21/23),
  `check_downtown_geometry`, `check_ground_crowd_audio`, `check_party_camera_geometry`, `check_party_feedback`,
  `check_party_motion`, `check_party_no_slots` (25/1), `check_party_toys`, `check_b83_party_tile_generator.py`.
  These were not triaged one by one in this pass; they should be updated or archived by their areas' owners.
- **Peer scripts, not standalone checks:** `check_b88_physical_bat_net`, `check_b89_physical_bat_net`,
  `check_b88_shootout_net`, `check_b88_soccer_net`, `check_b89_racing_conditions`. **Fixture-only since b93:**
  `check_b81_party_ui.gd`, `check_b81_party_net.gd` (their stale assertions moved to `tools/archive/*_legacy.gd`).
- 66 checks of unreachable legacy kinds were archived with a header and a `docs/TEST-SUITE.md` row
  (`build/b93/party-night/archived-checks.tsv`).

## Tick cost (headless CPU, six riders, 20 s of play per kind, back-to-back runs; relative numbers only)

`tools/profile_b93_party_tick.gd`; hub tick = `competition._physics_process` (prepare, HUD text, module tick, toybox,
moments). Before = the tree as the game agents left it; after = final tree.

| Kind | Hub tick before, median / p95 ms | After | Whole frame after, median / p95 ms | Nodes | Live rigid bodies | Joints |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Soccer | 0.70 / 1.31 | 0.67 / 1.33 | 9.9 / 15.0 | 2122 | 67 | 60 |
| Foam Tag | 0.56 / 1.11 | 0.51 / 1.02 | 6.2 / 10.5 | 1578 | 66 | 60 |
| Bounce Bump | 0.70 / 1.57 | 0.66 / 1.55 | 6.4 / 11.1 | 1698 | 66 | 60 |
| Fort Fight | 2.83 / 5.08 | 2.29 / 4.38 | 8.8 / 14.7 | 1753 | 82 | 60 |
| Duck Derby | 1.10 / 2.56 | 1.06 / 2.06 | 4.2 / 7.1 | 796 | 0 | 0 |
| Downtown After Dark | 0.68 / 1.35 | 0.61 / 1.19 | 5.3 / 7.9 | 1585 | 66 | 60 |
| Greenville Cup | 2.95 / 5.59 | 2.10 / 3.83 | 14.9 / 23.4 | 2074 | 66 | 60 |

The riders dictionary is built once per tick in every kind (it was rebuilt dozens of times a tick by modules). Fixed in
this pass: Fort Fight refilled every roster row from `prepare_rider` six times a tick; the Cup re-evaluated its position
cache per lookup and rescanned riders in several loops. b91's Deck figure for the Cup's `party_game` span was about
1.2 ms per 30 Hz step; the Cup module is still the heaviest tick and Fort Fight second. These numbers are from a flat
fixture world with no renderer: they say nothing about GPU cost or the real city.

Fixtures for real hardware (not run here):
- GPU desktop, from the source tree, real renderer, frame time per kind:
  `cd game && godot --path . --fixed-fps 60 --resolution 1280x800 -s res://../tools/profile_b93_party_tick.gd -- --label=gpu`
  (writes `build/b93/party-night/tick-profile-gpu.json`; `frame` is whole-frame wall time).
- Steam Deck, exact exported pack, comparable with `docs/CHECKPOINT-b91-performance.md`:
  `python3 tools/run_b91_deck.py b93-split <pack.pck> --kind=performance_pair --camera=split --views=4` and
  `python3 tools/run_b91_deck.py b93-shared <pack.pck> --kind=performance_pair --camera=shared --views=4`
  (Cup + Fort Fight, 20 s windows, High/Auto). `tools/profile_b91_party.gd` predates Duck Derby and the b93 Fort roles:
  check that its pilots still score in Fort Fight before trusting its workload assertions, and add a Duck Derby case.
- The whole path on a device build with the source tree:
  `tools/run_check.sh --fps --timeout=2700 check_b93_party_night` and `tools/run_check.sh --timeout=700 check_b93_party_night_net.py`.

## Preservation and limits

No check touches real saves or settings (temporary `XDG_DATA_HOME`); nothing was committed, exported or published.
At 02:35 for about one minute and at 07:24 for a few seconds the working tree did not compile Party scripts (an
integrator slip that removed three static functions from `greenville_racing.gd`, restored byte-identical to HEAD; and a
delegate's two-file edit in the wrong order). A world bake that booted the game in those windows should be rerun.

Not verified in this pass: any human play or "is it fun"; frame rate on a Steam Deck, a GPU desktop or WebGL; audio by
ear (cue stacking flagged by the reviews was not listened to); play at real latency or packet loss (the two-peer checks
are loopback; the Cup has one 250 ms stall case); touch on a real device; guest couch seats online (`local2..6` ids);
the lobby driven by real pads beyond the existing `check_b91_lobby` / `check_b93_cup_lobby`; a session started from
Story's real `main.tscn` (the night checks use the fixture world; seat suspend/restore and reward isolation rest on
`check_party_seat_lifecycle` 26 and `check_party_currency_isolation` 28, which pass).

Left for owners: `ui/menus.gd` still carries per-kind control help text; `coop/coop.gd:1420` still names
`trail_sprint`; `game/assets/v2/audio/party/manifest.json` still lists music for bumper, crown_chase, bulldog and
rabbit_rally (assets kept); `venue_gravity()` and the "moon" theme are dead but still referenced from `player.gd`.

## Review and follow-up

Three independent read-only code reviews were made after the builders finished; their reports are in `build/b93/review/`.

- **Fort Fight, Foam Tag and the shared hub** (`fable-review-fort-foam-hub.md`): a knocked-down guest could still swing, mount the turret or stand up at the tee because the host could not see the knockdown; Use away from a free turret teleported the rider home; a guest's turret mount was revoked on the next tick unless they stood within 2.6 m. All three were reproduced in the two-peer check before being fixed. Also fixed: no range cap on guest melee, Return while knocked down in Foam Tag, a flattened camera left behind under a deck, per-ball terrain queries (87 to 10 per tick with both turrets firing), and comic pops rebuilding their text mesh each frame of the fade.
- **Duck Derby, Soccer / Bounce Bump / Downtown and the Cup display** (`fable-review-duck-soccer-cupui.md`): the Cup results board could stay blank after a replay and its countdown froze with reduced motion; Duck Derby steering was mirrored on screen through the falls. Also fixed: a sustained-speed bound and packet-gap handling in the Derby, the 2v2 placement tie, soccer goal credit leaking across kickoffs, the doubled hunter tags in Downtown's last heat, CPU runners ignoring refuges, stale finish-board rows and the portrait Shared layout.
- **Cup driving and the Story missions** (`fable-review-cup-story.md`): one late position sample permanently stopped an honest guest's progress; pickups were granted to untracked riders; a host pause re-armed the start logic for guests; CPU driver memory carried into the next race of a series; the sprint effect leaked onto the Story rider. All of Scope A is fixed (see "Cup review Scope A" evidence above).

Two-peer findings were established by reading both sides of the code and by loopback checks, not by play at real latency.

The Greenville Cup went through three course passes. The first delivered a raised lane beside the road inside the old fence netting; the second replaced it with rows of the city's own storefront buildings and removed the netting; the third widened roof lanes to 8.4 m, fixed a CPU driver bug that made every bot hop a minimum tap (73 of 81 races finishing became 81 of 81) and brought keyboard-style input within 7% of a stick on all three courses. Drift was built and cut. No rooftop run cuts a corner; every run stays inside the widened road band.

Open for the designer: soccer lead changes are still rare in CPU matches (0, 0, 1, 0 over four six-player matches after the kickoff rush was added); Split-view Foam Tag bots use the decks less than Shared-view bots (21% against 39%); Fort Fight role shares vary widely match to match around the 35/33/32 average; whether the Derby's hidden half-point tiebreak should be explained on the results card; the Cup lobby at 1920×1080 with three or more seats sits on the edge of scrolling. The older failing checks listed above were being triaged one by one when this section was written; see `build/b93/party-night/truth-after-cleanup.tsv` if present.

## Release state (November 11, 2026)

Published as 2.61.0. This supersedes the check counts above: on the final tree the Party list is 150 rows, 142 PASS, 8 SKIP, 0 FAIL (`build/b93/final/party-truth.tsv`), after the stale checks were archived or updated and the Bounce Bump ragdoll joint separation was fixed in `physical_ragdoll.gd`. Full smoke passes 21 modules. Party Mode was not run on the Steam Deck or pop-os for this release; hardware numbers in [the Story checkpoint](CHECKPOINT-b93-story.md) are the Story city route only.
