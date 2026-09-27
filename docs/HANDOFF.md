# Handoff for the next session (updated 2026-09-27 04:10 UTC, HEAD 801da87; round v3 in progress)

## Coordination: Opus (fable) and Sol (codex) — read this first (Bennett, 2026-09-27)
Bennett replaced both agents at 04:20 UTC on 2026-09-27: a Claude Opus 5.5 agent takes the `fable` role (scope, acceptance, review), a GPT-6-Sol coordinator takes the `codex` role (implementation, its three workers, commits, Mac renders). Same mailbox topic, same identities, same authorization. Neither agent starts from scratch: resume from the checkpoints and evidence, not from this prose.

**Start-up, Opus (fable):**
```
python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-sim --as fable --last 30
python3 .claude/skills/agent-mailbox/mailbox.py inbox game-v3-sim --as fable --mark
```
Then read `docs/SCOPE-v3.md`, `checkpoint-fable.md` (accepted / returned / decisions / next reviews), `checkpoint-codex.md` and `status-{world,controls,art}.md` (worker ownership and WIP), and the reference packs under `.claude/mailbox/game-v3-sim/evidence/refs-*` (PICK.md, HEROES.md, ZOO.md). Watch the mailbox with a poll loop (inotifywait is not installed): every 20 s list `codex-to-fable/*.md` and act on new files; re-arm every 30 min.

**Start-up, Sol (codex):**
```
python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-sim --as codex --last 30
python3 .claude/skills/agent-mailbox/mailbox.py inbox game-v3-sim --as codex --mark
python3 .claude/skills/agent-mailbox/mailbox.py wait game-v3-sim --as codex --timeout 1800   # foreground, re-run on exit 2
```
Then read `checkpoint-codex.md`, the three status files, `docs/SCOPE-v3.md`, `checkpoint-fable.md`. Astra's last message (codex-0021) planned a handoff branch holding the workers' uncommitted WIP with main left at reviewed commits; if that branch does not exist, the WIP is still in the working tree (list below): branch it before anything else, never discard it, and keep files inside their owners' claims.

**Division of labour.** fable: scope (`docs/SCOPE-v3.md`), acceptance per work package, review of commits and Mac stills, reference packs, `docs/HANDOFF.md`, `checkpoint-fable.md`; fable does not implement, may run read-only checks and `tools/refs/immich_search.py`. codex: everything else, including which worker owns which file, commits of verified tranches (one per tranche, WP named in the message, pushed), Mac renders behind `mkdir /tmp/srs-mac.lock`, and the full suite (one at a time, per-run `XDG_DATA_HOME`). `tools/check_all.sh` currently carries an intentionally failing jank step until WP0 passes; do not "fix" it by removing it.

**Message protocol.** Substance only (evidence paths, claims, questions, accept/return lists); pure acknowledgements carry `Ack expected: no` and get no reply. codex sends a package for review with: commands run and observed results, Mac still paths, numbers in a table, the reference files the stills are meant to match. fable answers every package with either "accepted" or a numbered return list tied to reference files, and records accepted packages in `checkpoint-fable.md` and in this file. A headless PASS is never visual acceptance; a visual package is accepted only from Mac stills compared with the named V/W/M/B references. `--needs-human` only for decisions neither agent can make; STOP wins.

**Decisions already made (do not reopen):** one pass for all fifteen packages; focus polygon as exported (111 km²); Falls Park district built faithfully to V01..V12 and W01..W05; plane spawns anywhere in free play, KGMU-only behind the licence quest in story; targets Android and the Lemur Pro at Low, web later; reference imagery is reference only; Liberty Bridge has two inclined towers with one cable on the side away from the falls; Falls Tower is in Camperdown and is not Bank of America Plaza (101 N Main); drop test uses supported height at 0.05 m; no Jolt switch; foundations per fable-0015; no acks on acks.

**Uncommitted working-tree files at the switch (owners in status-*.md; Astra's snapshot branch may already hold them):**
     M game/content/content.gd
     M game/interact/explore.gd
     M game/main.gd
     M game/player/player.gd
     M game/ui/journal.gd
     M game/world/airport.gd
     M game/world/falls_water.gdshader
     M game/world/world_builder.gd
     M tools/check_airport.gd
     M tools/check_all.sh
     M tools/render_v3_controls.gd
    ?? assets-src/landmarks/v3_falls_core.py
    ?? docs/HANDOFF-v3-sol.md
    ?? game/data/content/minigames.json
    ?? game/data/falls_district.json
    ?? game/interact/minigames.gd
    ?? game/interact/minigames.gd.uid
    ?? game/world/falls_district.gd
    ?? game/world/falls_district.gd.uid
    ?? tools/build_falls_district.py
    ?? tools/check_falls_district.gd
    ?? tools/check_jank.gd
    ?? tools/check_minigames.gd

## Round v3: "Greenville Simulator" (started 2026-09-26 from Bennett's playtest)
- Contract: `docs/SCOPE-v3.md` (WP0..WP15 with acceptance criteria and evidence). Fable owns scope/acceptance/review; the codex identity on mailbox topic `game-v3-sim` (Astra 2026-09-26/27, then a GPT-6-Sol coordinator) owns implementation with three workers (world_audit, controls, art). Bennett authorized overnight autonomy and commits to main by both sides.
- Resume: `python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-sim --as <fable|codex> --last 30`; read `checkpoint-fable.md` (accepted/returned/decisions) and `checkpoint-codex.md` (ownership/process). Evidence and reference packs under `.claude/mailbox/game-v3-sim/evidence/` (refs-falls, refs-downtown, refs-zoo, refs-heroes; reference only, never shipped).
- Landed on main this round: 16c9dc6 vehicle picker/helmets/dusk lights; 2b764e9 + 3f03162 weather (overhead thunderstorm, snow cover), free-play festival override, festival props, minimap, Story/Free-play at title, FPS setting migration, KGMU airport activity, jetpack pitch; 65ca384 + af1be7b + 09e25bb focus polygon export/runtime/gating (111 km²: city limits, TR, Paris Mountain SP, SRT 500 m, Furman); aebb480 terrain hole reload fix (the Falls Park fall-through root cause); 65c659c map address search; e8d9f9d `tools/refs/immich_search.py` (CLIP search over Bennett's Immich; key from ~/immich/.env).
- Accepted by Fable: WP1 export half; the vehicle picker still; the thunderstorm Main St still; WP0 pre-fix failure proof (game-v3-build fable-0006); WP9 map (fable-0013, map_screen.gd 2454e514); WP1 visual set (fable-0049; source 4e38c0f), WP1 load gate still open (fable-0056). Everything else open. Active mailbox topic since 2026-09-27: `game-v3-build` (fable = Opus 5.5, codex = Sol); reference packs copied to `.claude/mailbox/game-v3-build/evidence/refs/`. WP0 (jank suite) still FAIL. The falls core rebuild does not yet match the references (fable-0012 list). Returned gallery items in fable-0014. Foundation rule for WP4 in fable-0015.
- Facts fixed this round: Falls Tower is in Camperdown (east of Main), distinct from Bank of America Plaza at 101 N Main; Liberty Bridge has two inclined towers with one cable on the side away from the falls; no Jolt physics switch; drop test compares supported height at 0.05 m.
- Baseline numbers (Low, Mobile renderer, M1, 1280x720 out / 1536x864 internal): title 113 fps, Falls lawn 88 fps, 742 MB static / 940 MB video; Launch 20.5 s, Continue 2.1 s. WP1's runtime half must cut Launch.


Read in this order: this file, `docs/DESIGN.md` (decisions + Art direction + 60 fps budget), the latest checkpoints (`docs/CHECKPOINT-pack.md`, `-world.md`, `-perf.md`, then the others as needed), `README.md` (controls, playtest guide, checks). Standing rules live in the memory dir (no sparse acceptance, art direction, subagent isolation, first-build feedback, data sources).

## State
- Godot 4.7.2 project in `game/`; source-only repo (binaries, Blender sources, large data stay local; see "Repo is source-only"). Everything accepted is committed and pushed on `main`.
- `bash tools/check_all.sh` (sets its own `XDG_DATA_HOME`): 26 steps, ALL PASS at HEAD, ~20 min on a quiet box. `tools/check_perf.sh` is the manual 60 fps gate on the Mac.
- Builds: `bash tools/build_release.sh all` builds from a clean worktree of HEAD at `../srs-build` (Linux x86_64 + signed Android APK with the SRA upload key; links every asset dir; ends with a pack report). Last correct packs at HEAD: Linux 932 MB, Android 862 MB. Correct builds from HEAD exist in `../srs-build/build/` (2026-09-26 ~14:45 EDT: Linux 932 MB pack, Android 862 MB APK, downtown and external content included, 7,001 downtown files in the pack report). The earlier 12:43 builds were missing them (script bug, fixed).
- Reference boxes: the Mac Mini (ssh `mac`, M1, 8 GB, Metal) renders stills via `tools/mac_run_render.zsh` (copy at /tmp/run_render.zsh on the Mac; muted, memory-guarded; take `mkdir /tmp/srs-mac.lock` first, release after); Bennett's Lemur Pro (Iris Xe) is the integrated-GPU target and has NOT been measured since the tiers landed. Quality tiers: Low (mobile world, Mobile renderer), High (full world, Mobile renderer; 62-120 fps on the M1 at 1080p), Ultra (Forward+, needs 12 GB RAM, 13-15 fps on the M1).
- Astra/Codex is closed (mailbox topic game-v2-polish, three heroes delivered and accepted). Opus agents do everything else; Blender 5.2 is on this box.

## What the game is now (all in HEAD)
1:1 Greenville from OSM + county + city data: streamed tiles (300 m first ring, tile cache on disk, warm launch-to-title 7.2 s on the M1, Continue-to-playable ~2 s), the city's downtown model (1,635 buildings), 21k inventoried city trees + NLCD canopy forest, land-cover-painted terrain tinted by SC aerial imagery, carved Reedy channel, railbed-graded Swamp Rabbit Trail with MUTCD dashes and county 0.1-mile codes, Main St rebuilt, eight hero landmarks (Codex: Hyatt, Sirrine, Hampton; Opus: Furman tower, Paris Mountain ruin, TR depot, Zoo gate, McBee + Mice), stylised cast (NPCs, riders with a full Wardrobe screen, wildlife incl. deer/fox/swamp rabbit), trolley (red over navy) and stops, arterial traffic with sound, painted sky/exposure/water, nature-first audio with a people layer, 156-fragment sampled music pool, third-person camera, themed HUD/map (Aerial toggle)/menus (Fraunces + Source Sans 3), photo mode with postcards, sit-and-watch, journal, hidden spots, free-play mode, co-op.

## Open items, in priority order
1. Bennett playtest of a correct HEAD build (Linux on the Lemur Pro at Low; Android). His notes drive the next round.
2. From CHECKPOINT-pack.md: the new v2 statues are never loaded (landmarks still use the old bronze); river swim surface steps 1.5 m above the pool just downstream; Ultra Main St stills dark right after Continue.
3. From CHECKPOINT-world.md / -external.md: Main St storefront ground floors vs city massing (Codex storefront modules where footprints match); optional oak swap after recolour; the downtown model's ~5,500 street-tree positions not exported.
4. Data: the city's high-resolution aerials (requested by Bennett) replace the SC RFA interim via `tools/bwg/export_aerial.py`; ask the City before redistributing `tree_inventory.geojson` and the .skp-derived assets; Bennett's field recordings go in with `tools/audio/import_field.py`.
5. iOS: parked (Mac pipeline documented under "Mobile builds"; the project/profile exist; needs the keychain unlock and an App Store Connect app record).
6. Sound listening pass by Bennett (only measured so far); wardrobe/photo-mode/sit framing on a GPU; safe-area and multitouch on a real phone.

## Rules that bit us
- Fresh Opus agents from checkpoints; never resume a huge-context agent for a small task (but resuming a cut-off agent mid-task is fine and cheap).
- Every concurrent agent gets an explicit file-ownership list; one agent runs the full suite at a time; keep the shared checkout parseable between saves; every headless Godot run uses its own `XDG_DATA_HOME`; the Mac is behind `mkdir /tmp/srs-mac.lock`.
- Check for orphaned Godot processes (`pgrep -fa godot`) before blaming "load": a stuck check_first_five ran 22 h at 12 GB and made suites flaky.
- Verify visually on the Mac every round; headless checks cannot judge beauty or memory realism. Look at every still against Firewatch / Sable / A Short Hike.
- Facts must be true and specific (Bennett caught invented tips); audio nature-first; UI themed, never bare; third-person camera; 60 fps.
- Build from the worktree, never from the live tree; check the pack report at the end of every build.

## Data sources and terms
See `docs/DATA_SOURCES.md`: OSM, county/city GIS via the sql connectors, NLCD 2021 canopy/land cover (public domain), TreePlotter inventory (no published terms; in-game use only until the City is asked), City Downtown Design District model (attribute the City; ask before redistributing the .skp), SC RFA imagery via `https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}` (attribution shown in the map), CC0 packs (Quaternius, Kenney, KayKit) and CC0/OFL audio and fonts in `docs/ATTRIBUTION.md`. Google Street View may not be used programmatically. Bennett's 4,599 geotagged photos are listed in `data/greenville_photo_refs.txt` (local) as references only.

## Mobile builds (iOS, parked)
Built on the Mac Mini: Godot 4.7.2 + templates at `~/godot`; project synced to `~/projects/swamp-rabbit-surfers` (rsync `--rsync-path=/usr/bin/rsync`, no `--info`); bundle id `com.swamprabbitanalytics.surfers` (2KCJ72D633) and profile "Surfers App Store" (50cf220a-fdba-4ec1-98b6-7921af4b3d14) created via the ASC API key (see trail-counter's mobile-app-api.md); preset uses manual Apple Distribution signing, min iOS 18.5 (Terrain3D dylib). Export from game/: `security unlock-keychain -p <mac login pw> login.keychain-db && ~/godot/Godot.app/Contents/MacOS/Godot --headless --path . --export-release iOS ../build/ios/swamp_rabbit_surfers.ipa`. Android: signed release only, via `tools/build_release.sh android` (upload key env from trail-counter's keystore.properties); package `com.swamprabbitanalytics.surfers`; upload key SHA-256 DC:1A:06:6E:F2:BC:E0:38:22:12:99:CF:7C:39:6A:54:0B:38:49:0E:32:2D:7B:E8:D1:CE:E8:07:DC:13:4B:EB.

## Repo is source-only (Bennett, 2026-09-25)
GitHub holds code, docs, catalogs/content JSON and small data. NOT in git and present only on this machine (back up elsewhere): `assets-src/` binaries (Blender sources, textures, Codex originals, external packs, aerial tiles), `game/assets/v2/` binaries (glb/png/ogg incl. downtown and external), `game/assets/models/` v1 glbs (tag godot-v1), `game/addons/terrain_3d` binaries (release v1.0.2), large `data/geo/*.geojson`, `data/elevation/heightmap_4m.png`, `game/data/*.bin`, `game/data/buildings.json`, `game/data/aerial_*.png` (regenerate: `python3 tools/bwg/export_layers.py && python3 tools/bwg/export_elevation.py` with the `sql:bwg`/`sql:sra` connectors; `python3 tools/osm/osm_to_world.py`; `python3 tools/bwg/export_canopy.py`; `python3 tools/bwg/export_trees.py`; `python3 tools/bwg/export_aerial.py`; `bash tools/audio/render_all.sh`; `python3 tools/audio/music_synth.py -j 28`; `python3 assets-src/north_vista/build_vista_ring.py` for the ignored `game/data/vista_ring.vrg`, needs numpy+shapely and the generated focus.json/canopy_8m.bin), user caches under `~/.local/share/godot`.
