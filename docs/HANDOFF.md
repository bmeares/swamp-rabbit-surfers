# Handoff for the next Fable (written 2026-09-25 ~04:45 UTC)

Read in this order: `docs/DESIGN.md` (all decisions), this file, `docs/CHECKPOINT-core.md`, `docs/CHECKPOINT-interact.md`, `README.md` (controls, checks, known gaps). Memory dir has the standing rules (no Epic, no sparse acceptance, quality bar, neighborhoods, token pacing, resume-cost lesson).

## Where things stand
- Godot 4.7.2 project in `game/`, high-fidelity v2 (v1 low-poly preserved on tag/branch `godot-v1`). Nothing committed since the v1 commit; Bennett said "We will commit later; continue building". Working tree is ~1 GB (game 500 MB, data 110 MB, assets-src 190 MB+).
- No GPU on this box: everything is verified headless via `bash tools/check_all.sh` (about 10 minutes). Last run (04:40 UTC): osm..economy PASS, **flyball FAIL (exit 1)** and the suite stops there; map/activities/ui/first_five/crowd/interact/events/weather/net/audio/wildlife unverified. `godot --headless --path game --quit` had 0 script errors before the last aborted round; the core agent was killed at the start of "all hooks and placements in one pass", so check for partial edits in `game/main.gd`, `game/content/content.gd`, `game/world/env.gd`, `game/project.godot`, `game/world/world_builder.gd`.
- Bennett has never seen the game rendered. Handover needs a GPU desktop playtest (README "Playtest guide").

## Systems built (all headless-verified at least once)
Core world (terrain from county contours, 1:1 OSM + BWG data, tiles, LOD/impostors), day/night + seasons, Duke street lights, neighborhoods layer (91 polygons, profiles, Codex kits, signs, banners), Park Finder (85 parks), restaurants (609 real names), trail counters (7 real sites), title vista, falls water, wildlife (`game/world/wildlife.gd`); crowds + traffic + trolley + Bike Taxi (`game/crowd/`, 15/15 checks); interactivity: foliage disturbance, swimming, paraglider, Three Parks Loop, tree shake (`game/interact/`); events calendar + co-op Net + lore + weather (`game/events/`, `game/net/`, `game/weather/`); audio + generative music (`game/audio/`, `tools/audio/`); content data (`data/**`, validator `tools/check_content.py`).

## Next wave, in order (fresh Opus agents, NOT resumed ones)
1. Fresh "core" agent from `docs/CHECKPOINT-core.md`: fix flyball, apply crowd/weather/interact hooks (lists in the two checkpoints and in the crowds/weather/interact reports summarized there), place delivered trail features (springer_street_tunnel, srt_truss_bridge_30m/60m, trailhead_kiosk, trail_gate_bollards, adaptive_sports_pavilion), trishaw `seat` + bridge `deck_line` markers, bike LOD1 wheel rebind, add all new Codex files to check_assets, re-run the full suite green, README playtest paragraph (crowds, swimming, gliding, events, co-op).
2. Integrate any Codex deliveries that landed after 04:20 UTC (see mailbox `.claude/mailbox/game-v2-unreal/codex-to-fable/0116+`): expected heroes group 4 (statues, Sirrine, Hampton Station, Lanneau, Furman bell tower/lake, Paris Mountain ruin, Travelers Rest, Zoo gate, Hyatt), rider/NPC extras, then 0092 groups (trolley, pedicab, events kit with the 0097 naming contract, rail depot/ghost train, Wyche pavilion/ice cream stand, real-name sign atlas), crowd asks (NPC `pedal` clip, crowd impostor atlas, leash, hangar large done).
3. Final quality pass round: first-five-minutes on the new systems, menu polish, performance (High under 4M tris near the bridge; was 4.1M), export presets sanity, then Bennett's GPU playtest and a commit.

## Codex / Astra
Mailbox topic `game-v2-unreal` (agents `fable`, `codex`), 115 Codex messages, my last is fable-0103. Astra is CLOSED by Bennett (30% weekly limit left); do not expect replies. Its remaining queue is unbuilt (see item 2). If Bennett reopens it: `python3 .claude/skills/agent-mailbox/mailbox.py resume game-v2-unreal --as codex`. Asset contract: `docs/ASSET_SPEC.md`; catalogs in `game/assets/v2/**/*_catalog.json`; hashes in `assets-src/asset_manifest.json`.

## Rules that bit us
- Never resume a huge-context agent for a small task (the core agent at ~950k tokens burned 5% of a session per short round). Spawn fresh with a checkpoint.
- Don't run `tools/check_all.sh` while an agent edits `game/`; spurious timeouts.
- Acceptance bar: complete and convincing; send thin work back with a concrete list (Bennett: nothing is "sparse but acceptable").
- Reference beats my notes (Springer tunnel is flat-lintel; Paris Mountain fire tower is a ruin; Rusty is corten).

## Repo is source-only (Bennett, 2026-09-25)
GitHub holds code, docs, catalogs/content JSON and small data only. NOT in git and present only on this machine (back up elsewhere): `assets-src/` Blender sources and textures, `game/assets/v2/` (glb/png/ogg, ~200 Codex assets), `game/assets/models/` v1 glbs (in git history at tag godot-v1), `game/addons/terrain_3d` binaries (re-download release v1.0.2), large `data/geo/*.geojson` and `data/elevation/heightmap_4m.png` (regenerate: `python3 tools/bwg/export_layers.py && python3 tools/bwg/export_elevation.py`, needs the `sql:bwg` and `sql:sra` connectors), `game/data/world.json` and `*.bin` (regenerate: `python3 tools/osm/osm_to_world.py`), audio (`bash tools/audio/render_all.sh`). A desktop playtest needs the asset backup or these regenerations.
