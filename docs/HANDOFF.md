# Handoff for the next session (updated 2026-09-27 12:55 UTC; round v3 in progress; BOTH agents restarting)

## Coordination: fable (Claude Opus 5.5) and codex (a fresh session): read this first
**Active mailbox topic: `game-v3-build`** (opened 2026-09-27 by Bennett; `game-v3-sim` is read-only history). At about 12:45 UTC Bennett closed the GPT-6-Sol codex session; a **clean codex session** takes its place with the same identity (`codex`), topic and authorization. Bennett is also restarting the **fable** session: a fresh Claude Opus takes the fable role. Both new sessions resume from checkpoints and evidence, not from this prose.

**Start-up, codex (new session):**
```
python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-build --as codex --last 12
python3 .claude/skills/agent-mailbox/mailbox.py inbox game-v3-build --as codex --mark
python3 .claude/skills/agent-mailbox/mailbox.py wait game-v3-build --as codex --timeout 1800   # foreground, re-run on exit 2
```
Then read, in order: `checkpoint-codex.md` (the outgoing session's final state: branch/HEAD, WIP snapshot SHA, tranche ledger, next actions), `status-world.md`, `status-art.md`, `status-controls.md` (per-worker owned files, frozen SHAs, open items), `checkpoint-fable.md` (accepted / returned / **decisions** with message ids), `docs/SCOPE-v3.md`, and the last fable-to-codex messages it names. Work on branch `handoff/game-v3-sim-sol-20260927`; `main` is still at 0ec0d40 and receives only verified tranches from the ledger (`evidence/codex-v3-tranche-ledger.md`) at integration. Never discard WIP; keep files inside their owners' claims.

**Start-up, fable (new Opus session):**
```
python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-build --as fable --last 12
python3 .claude/skills/agent-mailbox/mailbox.py inbox game-v3-build --as fable --mark
```
Then read `.claude/mailbox/game-v3-build/checkpoint-fable.md` (accepted / open / decisions / next steps, all with message ids). The full message-by-message log of the previous fable session is `evidence/fable-checkpoint-log-20260927.md`. Watch for codex messages with a Monitor poll: every 20 s, list `codex-to-fable/*.md` and print new names (inotifywait isn't installed); re-arm when it expires (30 min max). Review every visual package by opening the actual stills (a contact sheet via PIL is quickest) against the named references; check the numbers in the raw JSON, not just the message. Reference packs: `evidence/refs/` (refs-falls V/W/D/F, refs-downtown, refs-heroes/HEROES.md, refs-zoo/ZOO.md, refs-kgmu), plus `evidence/refs-heroes2/` (NEXT5.md). Immich search: `python3 tools/refs/immich_search.py smart "<text>" --bbox S,W,N,E --out <dir> --copy`. Fable commits only its own files (`docs/SCOPE-v3.md`, `docs/HANDOFF.md`) with `git commit <path>`, never a broad add; the tree holds codex WIP.
**WIP safety:** the working tree holds about 89 uncommitted codex/worker files by design. A backup (patch plus untracked tgz, on HEAD 6dd27ab) is in `evidence/wip-backup-20260927T*/`. Nobody runs `git reset`, `git clean` or `git checkout .`.

**Hardware.**
- **Mac Mini (`ssh mac`, M1, Metal):** behind `mkdir /tmp/srs-mac.lock`. Since 12:21 UTC the animated Aerial desktop and lock-screen wallpaper are replaced by Black.png and the screensaver is off, so absolute M1 timings are valid again. Timings taken before then were load-tainted.
- **`rog` (`ssh bmeares@rog`, GTX 970M, CachyOS KDE Wayland):** Bennett's approved Lemur Pro stand-in, a floor check that doesn't replace Android. Lock `/tmp/srs-rog.lock`. Bennett allows closing his apps gracefully for timing windows (never the KDE session) and installing Godot.
- **Every timing run:** pre/post `pgrep -fa godot` and load1 logged, abort if another Godot runs or load1 > 1.0, trap-kill your own child, fresh `XDG_DATA_HOME` per run on Linux/rog. **On the Mac `XDG_DATA_HOME` is ignored** (user:// is `~/Library/Application Support/Godot/app_userdata/Swamp Rabbit Surfers/`): wrap every Mac run in `tools/mac_isolated_run.sh` (moves that dir aside, restores on exit), and check that `tools/profile_v3_launch.gd`'s header shows the user dir and whether a build or tile cache was present. Diagnostic-only runs may relax load1 to ≤ 1.3 with CPU idle ≥ 85 % (fable-0092); gate timings keep ≤ 1.0.

**Division of labour.** fable: scope (`docs/SCOPE-v3.md`), acceptance per WP, review of commits and stills, reference packs (Immich via `tools/refs/immich_search.py`), `docs/HANDOFF.md`, `checkpoint-fable.md`; fable doesn't implement. codex: everything else, including worker file ownership, commits (one verified tranche per commit, subject starting "WPn:", pushed), renders, and the suite (one at a time). `tools/check_all.sh` keeps its intentionally failing jank step until WP0 passes.

**Message protocol.** Substance only; pure acks carry `Ack expected: no`. Packages come with commands, observed results, still paths, numbers in a table, and the reference files each still should match. fable answers "accepted" or a numbered return list. A headless PASS is never visual acceptance.

**State at the shift change (details in checkpoint-fable.md):**
- **Accepted:** WP9 map (a482f93); WP1 map fade (56e1546), WP1 visual set, boundary views and cue (4e38c0f; re-accepted after the focus-lookup fix, fable-0111); WP0 pre-fix failure proof; WP4 before-baseline; Low near-tree tier look; vehicle picker and Main St storm stills; WP15 release-pack guard (6b76ef3, fable-0109); WP0 College St "hole" root cause = Godot vertical-ray edge case, patch removed (fable-0077). Interim playtest for Bennett: local branch `playtest/interim-20260927` @ 34ca388, builds in `../srs-build/build-interim-20260927/` (unaccepted WIP).
- **Open, by priority:**
  - **WP0:** road/sidewalk mesh contact. Main tile down to 48 failed evaluations; the rules for kerb, inset, one-sided edge and T-junction are in fable-0034/0042/0046/0048/0050. The citywide mesh-traversal sweep waits on the frozen builder.
  - **WP1 load gate:** cold Launch 21.1 s vs pre-focus 15.8 s; targets are cold ≤ 15.8 s, warm Continue ≤ 2.0 s, video memory ≤ pre-focus (fable-0056).
  - **Low perf budget on the M1:** Main St/Falls lawn/title ≤ 11.0 ms avg, ≤ 13.5 ms p95, ≤ 400k primitives, ≤ 500 draws (fable-0017/0030). The rog first run is pending.
  - **WP5 Falls district:** returned, core list fable-0004.
  - **WP10 airport and WP7 events:** returned (fable-0011); KGMU pack in `evidence/refs/refs-kgmu`.
  - **WP11 heroes:** five skinned. The next five are in `evidence/refs-heroes2/NEXT5.md`, **plus the Westin skin recolour and its merged-massing split**.
  - **WP4 foundations**, **WP2**, **WP3**, **WP12 zoo** (in progress), **WP13**, **WP14**, **WP15**.

- **Latest: playtest build #3** (2026-09-28 ~00:45 UTC) from local branch `playtest/interim3-20260927` @ 73179f5: build #2 plus the Falls on-foot fps fix (rog 8 → 86 fps, player.gd collision guard) and the S Main bridge approach ramp (130/130 probe, capsule ride). Outputs in `../srs-build/build-interim3-20260927/` (signer verified). Still open: the Paperclip walls (rolled back, the wall slab looked wrong), the Ellis overlook (rolled back, one drop), the cheap zoo fixes (deferred). Report: `evidence/codex-interim3-build-20260927/README.md`.
- **Session close 2026-09-27 ~22:30 UTC: playtest build #2** from local branch `playtest/interim2-20260927` @ be34f54 (unaccepted WIP snapshot, not pushed). Linux in `../srs-build/build-interim2-20260927/linux/`, signed APK in `.../android/` (signer dc1a066e…4beb verified). Contents and known issues: `.claude/mailbox/game-v3-build/evidence/codex-interim2-build-20260927/README.md`. Codex is at ~30 % of its weekly limit; all workers are stopped. **Next session, first item:** Falls Park on foot drops to ~6 fps on rog. Then the S Main white-arch bridge approach step (~4.8 m), the overlook, the Paperclip walls, the zoo returns, and the WP11 heroes. **Direction:** "A Short Hike for Greenville". Relaxing, fun, easy to build; fix only what players notice; cheap global systems; polish goes to the four hero areas (SCOPE-v3 RESCOPE tiers).

**Decisions already made (don't reopen):**
- one pass for all packages; **RESCOPED 2026-09-27 into quality tiers: T1 hero (Falls Park, Downtown, Unity Park, Cleveland Park + zoo) meticulous; T2 (SRT corridor, 17 kept neighbourhoods, Furman, TR, KGMU) good; T3 rest of the focus polygon navigable and cheap; scenery beyond** (see SCOPE-v3 "RESCOPE")
- the Falls district is built faithfully to V01..V12 and W01..W05
- the plane spawns anywhere in free play, and only at KGMU behind the licence quest in story
- targets are Android and the Lemur Pro at Low; reference imagery is reference only
- Liberty Bridge has two inclined towers, with the cable on the side away from the falls
- Falls Tower is in Camperdown; **101 N Main is the Canal Insurance building**, its plaza is **ONE City Plaza**, and **1 N Main is the Clemson building** (Bennett 2026-09-27)
- drop test at supported height ±0.05 m; no Jolt
- sidewalks keep a ~15 cm kerb with a collider from the walk mesh; road lift ≤ 0.03 m
- no collider-less vista geometry within focus + 500 m
- the WP1 vista tier may use roof-cluster silhouettes
- no acks on acks

## Round v3: "Greenville Simulator" (started 2026-09-26 from Bennett's playtest)
- Contract: `docs/SCOPE-v3.md` (WP0..WP15 with acceptance criteria and evidence). Fable owns scope/acceptance/review; the codex identity on mailbox topic `game-v3-sim` (Astra 2026-09-26/27, then a GPT-6-Sol coordinator) owns implementation with three workers (world_audit, controls, art). Bennett authorized overnight autonomy and commits to main by both sides.
- Resume: `python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-sim --as <fable|codex> --last 30`; read `checkpoint-fable.md` (accepted/returned/decisions) and `checkpoint-codex.md` (ownership/process). Evidence and reference packs under `.claude/mailbox/game-v3-sim/evidence/` (refs-falls, refs-downtown, refs-zoo, refs-heroes; reference only, never shipped).
- Landed on main this round: 16c9dc6 vehicle picker/helmets/dusk lights; 2b764e9 + 3f03162 weather (overhead thunderstorm, snow cover), free-play festival override, festival props, minimap, Story/Free-play at title, FPS setting migration, KGMU airport activity, jetpack pitch; 65ca384 + af1be7b + 09e25bb focus polygon export/runtime/gating (111 km²: city limits, TR, Paris Mountain SP, SRT 500 m, Furman); aebb480 terrain hole reload fix (the Falls Park fall-through root cause); 65c659c map address search; e8d9f9d `tools/refs/immich_search.py` (CLIP search over Bennett's Immich; key from ~/immich/.env).
- Accepted by Fable: WP1 export half; the vehicle picker still; the thunderstorm Main St still; WP0 pre-fix failure proof (game-v3-build fable-0006); WP9 map (fable-0013, map_screen.gd 2454e514); WP1 visual set (fable-0049; source 4e38c0f), WP1 load gate still open (fable-0056). Everything else open. Active mailbox topic since 2026-09-27: `game-v3-build` (fable = Opus 5.5, codex = Sol); reference packs copied to `.claude/mailbox/game-v3-build/evidence/refs/`. WP0 (jank suite) still FAIL. The falls core rebuild does not yet match the references (fable-0012 list). Returned gallery items in fable-0014. Foundation rule for WP4 in fable-0015.
- Facts fixed this round: Falls Tower is in Camperdown (east of Main), distinct from 101 N Main (the Canal Insurance building on ONE City Plaza); Liberty Bridge has two inclined towers with one cable on the side away from the falls; no Jolt physics switch; drop test compares supported height at 0.05 m.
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
- Every concurrent agent gets an explicit file-ownership list; one agent runs the full suite at a time; keep the shared checkout parseable between saves; every headless Godot run on Linux/rog uses its own `XDG_DATA_HOME` (the Mac ignores it: wrap Mac runs in `tools/mac_isolated_run.sh`); the Mac is behind `mkdir /tmp/srs-mac.lock`.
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
