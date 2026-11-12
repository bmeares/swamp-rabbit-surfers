# b93 / 2.61.0 — Party fun pass: common brief for implementers

**Status (2026-11-11): this pass is complete.** The brief below is kept as the record of what implementers were asked to do;
parts of the architecture page are superseded by the hub refactor (per-kind descriptors in `game/party/game_kinds.gd` and
`game/party/kinds/`). For what shipped, the evidence and the limits, read [the Party checkpoint](CHECKPOINT-b93-party.md)
and [the Story checkpoint](CHECKPOINT-b93-story.md).

Owner's goal: "make Party Mode the most fun it can be. Nothing here is sacred." Several agents work in this
checkout at the same time. Read this whole file before touching code.

## Architecture in one page (verify in source before relying on it)

- Godot 4.8 beta 1, GDScript. Binary: `/home/bmeares/.local/bin/godot`. Party code: `game/party/`. Hub: `competition.gd`.
- Reachable kinds (`playlist.gd`): soccer (team_games.gd), shootout = Unity Park Foam Tag (ground_shootout.gd),
  platform_climb = Bounce Bump (arcade_games.gd + bounce_*), baseball = Fluor Field Fort Fight (arcade_games.gd ->
  bat_chaos.gd), manhunt = Downtown After Dark (playground_games.gd + downtown_*), greenville_race = Greenville Cup
  (greenville_racing.gd). `greenville_cup.gd` is only the Blue/Gold team ledger. Other game modules are unreachable legacy.
- Module contract (duck-typed RefCounted, `_init(party)`): `spawn`, `prepare_rider` (called every tick: idempotent),
  `build_world` (nodes under `party._world`), `action(id, which)`, `tick(dt, riders)`, `finished`, `ahead`, `status`,
  `team_score`; optional `bot_goal`, `bot_controls`, `camera_points`, `phase_info`, `sync_visuals`, `local_aim_solution`...
- Authority: host owns rules, score, props, clocks (`party._authority()`); each peer owns its own rider capsule
  (CharacterBody3D, MultiplayerSynchronizer). Guests also run `module.tick`, so gate rule code on `_authority()`.
- The whole `state` dict is snapshotted to guests every 0.2 s and on `_publish()`. Guests present events by diffing
  monotonically increasing `*_seq` counters in `state` (see `party/audio.gd observe()`, `fort_fight_visuals.gd`).
- Rider pushes/knockdowns go through `party._effect(id, kind, at, push, extra)` -> `apply_effect` RPC -> `bonks.apply`
  -> `physical_ragdoll.activate(...)` on every peer + `knock()` on the owner. Per-kind durations: `competition.gd` apply_effect.
- Guest input reaches the host only through validated up-RPCs (`round_action_up`, `batting_swing_up`, `batting_shaft_up`...).
- Bots: `party_bots.gd` (host) fills controls from `module.bot_goal` / `bot_controls`. Couch seats: `main.local_riders()`,
  ids `local2..6`; aim must be per-seat (rider facing / `cam_xf`), never one global camera.
- Riders are real 3D bodies: gravity, jump, step-up 0.35 m. Ramps/platforms work if real colliders exist.
- Audio: samples in `game/assets/v2/audio/*.ogg` + `manifest.json`, played by the `Audio` autoload (`game/audio/audio.gd`
  `EVENTS`, `play_event`). `party/audio.gd` maps state seq counters to cues.

## New shared pieces in this pass (names are a contract; do not rename)

Audio cues (the Audio agent generates them and registers them in `Audio.EVENTS`; everyone else only references names;
until they exist, guard with the same pattern existing code uses so a missing cue is silent, not an error):
`party_comic_bonk`, `party_comic_pow`, `party_comic_bop` (melee hits, cartoon), `party_explosion` (mortar impact),
`party_turret_fire` (rapid, short), `party_turret_overheat`, `party_knockdown` (body flop), `party_zap` (foam/laser tag hit),
`party_powerup`, `party_drift` (tyre/wheel slide, loopable-ish short), `party_drift_boost` (mini-turbo release),
`party_final_lap`, `party_fort_down` (fort fully levelled fanfare), `party_overtime`.

Comic effects: `game/party/comic_fx.gd` (owned and created by the Fort Fight agent, first thing). API:
`static func ensure(party) -> Node` (one pooled node under `party._world`), `pop(at: Vector3, word: String, color: Color, size := 1.0)`
(comic-book starburst + outlined word, billboard, ~0.6 s punch-scale then fade; pooled, no particles, no lights),
`explode(at: Vector3, radius: float, color: Color)` (flash sphere + shock ring + debris spokes, pooled). Other agents call it
guarded with `ResourceLoader.exists("res://party/comic_fx.gd")`.

Cup HUD contract (drift was cut): the rider exposes `race_power` ({speed, sprint, jump}, each 0..`racing_power.MAX_TIER`) and
`race_sprint` (0..1, owner's rider only); sprint/start-turbo state for any rider is `racing_kart.code_of(motion_hint.y)`. The UI also
reads `state.racing.laps`, `state.racing.drops` and `roster[id].race.power` (`racing_hud_model.gd` holds the field names).

## Rules for working in a shared tree

- Stay in the files your brief assigns. Shared hot files (`party/competition.gd`, `player/player.gd`, `party/audio.gd`,
  `party/party_bots.gd`, `party/arcade_games.gd`, `audio/audio.gd`): make small surgical Edit-tool replacements only,
  re-read the exact region right before editing, never reformat, reorder or rewrite these files wholesale, never `git checkout`/
  `git stash`/`git reset` anything. Someone else's unfamiliar change in a file is expected: leave it alone.
- Do not commit, push, bump versions, export, publish or deploy. Leave changes in the working tree.
- Maintainability is part of the job inside your own files: keep rules/state separate from presentation, put tuning numbers in
  named constants at the top of the module, split functions over ~60 lines, delete code you make dead. Put new logic in the
  game's own module rather than growing `competition.gd`; if you must hook the hub, add a thin call. A dedicated refactor of
  the hub happens after this phase; note anything you'd want from it in your report.
- Performance budget: Steam Deck runs six ragdoll riders at ~30 fps and the web build is WebGL. No GPU particles, no new
  lights, no per-frame allocations in ticks, pool everything, keep added RigidBody count small (state it in your report).
- Everything must work for: host, ENet/relay guests, bots, 2-6 couch seats in Shared and Split view, keyboard/gamepad/touch.
- Tests: `tools/run_check.sh <name>` (isolated user dir, logs in `build/checks/`). Never use real saves/settings. Update the
  existing checks for your game so they assert the new behaviour (do not just delete failing assertions without replacing the
  intent), add focused new checks, and run a CPU full-match check. Other agents run Godot too: if a check times out under load,
  rerun it once before diagnosing. Do not run the full smoke suite (`tools/smoke/run_smoke.sh`); the orchestrator runs it at the end.
- Look at your work: render at least a few frames with the software renderer the way earlier checkpoints did (see
  `docs/CHECKPOINT-b91-party.md`, `tools/render_*` / `build/b91/visual`), Read the PNGs, and fix what looks wrong. Put evidence
  under `build/b93/<your-area>/`.
- tmux: always `tmux -L <name>`; never kill the default server. Temp files:
  `/tmp/claude-1000/-mnt-data-pool-projects-swamp-rabbit-surfers/35226d23-5bda-4c7b-a855-c77f046040c5/scratchpad`.

## What "fun" means here (design bar)

Understood in five seconds without text; a meaningful choice or skill beat every few seconds; every hit lands with sound,
motion and a visible reaction; mistakes are funny and recovery is quick (no one sits out for more than ~2 s); trailing
players keep a real way back; several distinct viable roles/routes so teammates can each contribute; rounds end on a peak.
Prefer changing mechanics over adding explanatory text.

## Final report format (keep it under 60 lines)

Player-facing changes (bullets); tuning constants and where; files touched (mark shared-file hooks); new/changed checks with
exact commands and real pass/fail counts; evidence paths; anything not verified or known weak; requests for the hub refactor;
a 3-line release note.
