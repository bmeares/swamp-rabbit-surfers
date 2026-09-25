# Handoff for the next Fable (updated 2026-09-25 ~12:50 UTC; rounds M and N done)

Read in this order: `docs/DESIGN.md` (all decisions), this file, `docs/CHECKPOINT-quality.md` (round N, latest), `docs/CHECKPOINT-core.md` (round M), `docs/CHECKPOINT-interact.md`, `README.md` (controls, checks, known gaps). Memory dir has the standing rules (no Epic, no sparse acceptance, quality bar, neighborhoods, token pacing, resume-cost lesson).

## Where things stand
- Godot 4.7.2 project in `game/`, high-fidelity v2 (v1 low-poly preserved on tag/branch `godot-v1`). Nothing committed since the v1 commit; Bennett said "We will commit later; continue building". Working tree is ~1 GB (game 500 MB, data 110 MB, assets-src 190 MB+).
- No GPU on this box: everything is verified headless via `bash tools/check_all.sh` (about 35 to 40 minutes, not 10). Last run (round N, ~12:40 UTC): **ALL PASS**, 0 script errors, `tools/check_content.py` ALL OK. check_world now fails above 4M combined tris; High is 3.92M near the Liberty Bridge (foliage impostor switch moved 220 m to 190 m).
- Bennett has never seen the game rendered. Handover needs a GPU desktop playtest (README "Playtest guide").

## Systems built (all headless-verified at least once)
Core world (terrain from county contours, 1:1 OSM + BWG data, tiles, LOD/impostors), day/night + seasons, Duke street lights, neighborhoods layer (91 polygons, profiles, Codex kits, signs, banners), Park Finder (85 parks), restaurants (609 real names), trail counters (7 real sites), title vista, falls water, wildlife (`game/world/wildlife.gd`); crowds + traffic + trolley + Bike Taxi (`game/crowd/`, 15/15 checks); interactivity: foliage disturbance, swimming, paraglider, Three Parks Loop, tree shake (`game/interact/`); events calendar + co-op Net + lore + weather (`game/events/`, `game/net/`, `game/weather/`); audio + generative music (`game/audio/`, `tools/audio/`); content data (`data/**`, validator `tools/check_content.py`).

## Done since 04:45 UTC (handoff items 1 and 3)
Round M (core): flyball check fixed (stale, not game logic), four stale checks tightened, trail features placed (Springer tunnel, 11 truss bridges, 88 bollard gates, 11 kiosks, adaptive sports pavilion, trishaw seat, Liberty deck lines), bike LOD1 animation. Round N (quality): Unity Park bridge deck heights, T = chat only and C = Bike Taxi, co-op ride passenger replicated, Springer embankment + tunnel cut + 409 m invented trail spur, gate split to a 1.6 m gap, tris under 4M, first-five check now covers glide/swim/cab/events/co-op, menu polish, iOS preset + static preset check. No Codex messages landed after 0115, so handoff item 2 is moot until Astra reopens.

## Next
1. Bennett's GPU desktop playtest (README "Playtest guide"); look especially at the Springer embankment, the 190 m tree switch, the split gates, snow tint, tunnel lighting.
2. Commit (Bennett's call; 22+ files uncommitted, repo is source-only, see below).
3. If Astra reopens: Codex queue in item 2 of the old list (heroes group 4, LOD1 houses for budget headroom, wider gate variant, seasonal foliage, emissive maps, lamp posts, sky panorama). iOS preset needs Bennett's App Store team id.

## Mobile builds (2026-09-25)
- Android: `cd game && godot --headless --export-debug Android ../build/android/swamp_rabbit_surfers.apk` on this box (templates in ~/.local/share/godot/export_templates/4.7.2.stable, editor settings point at ~/Android/Sdk, java-25-openjdk, ~/.android/debug.keystore). Release signing: reuse the SRA upload key via env vars `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD` from ~/projects/trail-counter/app-native/keystore.properties; never put the password in export_presets.cfg. Package `com.swamprabbitanalytics.surfers`.
- iOS: built on the Mac Mini (ssh host `mac`, login shell needed: `ssh mac 'zsh -l -s' < script`). Godot 4.7.2 + templates installed at ~/godot; project synced to ~/projects/swamp-rabbit-surfers with rsync (`--rsync-path=/usr/bin/rsync`, no `--info`). Bundle id registered (2KCJ72D633) and profile "Surfers App Store" (uuid 50cf220a-fdba-4ec1-98b6-7921af4b3d14) created via the ASC API key (see trail-counter mobile-app-api.md) and installed. Preset uses manual signing with Apple Distribution. Export: `security unlock-keychain -p <mac login pw> login.keychain-db && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --export-release iOS ../build/ios/swamp_rabbit_surfers.ipa` from game/; the unlock is required or CodeSign fails with errSecInternalComponent. The icon is a generated placeholder (game/icon.png).

## Builds (2026-09-25)
- `tools/build_release.sh [linux|android|all]` builds from a clean detached worktree of HEAD at `../srs-build` with the ignored binaries symlinked in, so agents editing the working tree never leak into a build. Outputs under `../srs-build/build/`. Android is the signed release APK only (SRA upload key via env vars from trail-counter's keystore.properties).

## Codex / Astra
Mailbox topic `game-v2-unreal` (agents `fable`, `codex`), 115 Codex messages, my last is fable-0103. Astra is CLOSED by Bennett (30% weekly limit left); do not expect replies. Its remaining queue is unbuilt (see item 2). If Bennett reopens it: `python3 .claude/skills/agent-mailbox/mailbox.py resume game-v2-unreal --as codex`. Asset contract: `docs/ASSET_SPEC.md`; catalogs in `game/assets/v2/**/*_catalog.json`; hashes in `assets-src/asset_manifest.json`.

## Rules that bit us
- Never resume a huge-context agent for a small task (the core agent at ~950k tokens burned 5% of a session per short round). Spawn fresh with a checkpoint.
- Don't run `tools/check_all.sh` while an agent edits `game/`; spurious timeouts.
- Every headless Godot run needs its own user data dir (`XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`), otherwise concurrent agents overwrite each other's `save.json` in the shared app_userdata folder. check_all.sh sets it for a suite run; agents running single checks must set it themselves. The orchestrator gives each concurrent agent an explicit file ownership list and a distinct data dir. Agents sharing the checkout must keep it parseable between saves (`godot --headless --path game --quit` with 0 script errors), because one broken file aborts every other agent's checks; long refactors happen in a copy and land whole. The Mac Mini is a shared render box behind `mkdir /tmp/srs-mac.lock`; only one Godot process fits in its 8 GB.
- Acceptance bar: complete and convincing; send thin work back with a concrete list (Bennett: nothing is "sparse but acceptable").
- Reference beats my notes (Springer tunnel is flat-lintel; Paris Mountain fire tower is a ruin; Rusty is corten).

## Repo is source-only (Bennett, 2026-09-25)
GitHub holds code, docs, catalogs/content JSON and small data only. NOT in git and present only on this machine (back up elsewhere): `assets-src/` Blender sources and textures, `game/assets/v2/` (glb/png/ogg, ~200 Codex assets), `game/assets/models/` v1 glbs (in git history at tag godot-v1), `game/addons/terrain_3d` binaries (re-download release v1.0.2), large `data/geo/*.geojson` and `data/elevation/heightmap_4m.png` (regenerate: `python3 tools/bwg/export_layers.py && python3 tools/bwg/export_elevation.py`, needs the `sql:bwg` and `sql:sra` connectors), `game/data/buildings.json` (26 MB, gitignored) and `game/data/*.bin` (regenerate: `python3 tools/osm/osm_to_world.py`; `world.json` itself is tracked, 4.5 MB since the buildings split), audio (`bash tools/audio/render_all.sh`). A desktop playtest needs the asset backup or these regenerations.
