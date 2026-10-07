# CHECKPOINT: SUITE (b39, test-suite debloat)

Bennett asked to "debloat test suite to make publishing faster going forward". Nothing is committed. I didn't touch build/publish scripts, game/, project.godot or the export presets; the Android change below is a proposal only.

## Result

- **The new release gate is `tools/smoke/run_smoke.sh`.** It takes **191–193 s wall time** (five clean runs: 191, 192, 193, 191, 193 s), against a 5 min target and a 6 min hard cap. A sixth run under `tools/with_data_guard.sh` (bwrap read-only mounts) took 191 s and reported `data_guard: PASS`. The old gate was 45+ min and was cancelled.
- **Coverage:** 14 modules, about 160 assertions. There is one world boot, plus one fresh process for the save reload, which runs in parallel.
- **63 scripts archived** to `tools/archive/` with `git mv` (not committed): 55 checks, 7 render scripts and the old `check_all.sh` runner. Each has a one-line reason in docs/TEST-SUITE.md.
- **169 `tools/check_*` and `tools/render_*` scripts remain.** They are optional per-area deep checks, run through the new `tools/run_check.sh` (temp XDG, 180 s default timeout, log in `build/checks/`). None is required for a release.

## Files

New:
- `tools/smoke/run_smoke.sh`: the runner. It handles the temp user dirs, starts the reload process as soon as the fixtures exist, applies the cap, prints the summary and sets the exit code.
- `tools/smoke/smoke.gd`: the in-process runner (SceneTree). It has the module list with budgets, per-module PASS/FAIL, a Logger that counts SCRIPT ERRORs per module, an abort 3 s after a script error, and the one boot.
- `tools/smoke/mod_{scripts,content,charts,title_ui,save_write,district,rhythm,ui_layout,difficulty,story,zoo,stream,save_reload}.gd`: the modules. Coverage per module is in docs/TEST-SUITE.md.
- `tools/run_check.sh`: the deep-check wrapper. Options: `--timeout=S`, `--fps`, `--guard`, `SRS_DATA_HOME` for multi-process checks. It refuses archived names and points to the reason.
- `docs/TEST-SUITE.md`: the gate, modules and budgets, deep checks per area, and the full 232-row inventory (covers, status, reason or successor, runtime from build logs).

Edited:
- `docs/TESTING.md`: a new top section, "The release gate", with a note for release agents. The `check_all.sh` section now says archived. The single-check example uses `run_check.sh`.

Moved: `tools/<63 files>` → `tools/archive/`. The list and reasons are in docs/TEST-SUITE.md (rows marked ARCHIVED).

## What the smoke suite covers

- Every game script compiles; the entry scenes load.
- All 303 JSON files parse; the content cross-references hold.
- Quest givers, talk_to, photo requests and cutscene speakers are within the eight real people. The retired NPCs are gone, and no ambient conversation gives a quest.
- No invented names in mission text and no "Tima". No string states the hop maximum (`/up to 15|15 hops|15 jumps|15 in a row/`).
- Story chain order, the requires chain, and Knox as the final chapter. next_mission walks the chain with ears; gating after Mike's first shift.
- All World Missions and gigs start, complete with the real giver, and pay correctly at Easy, Medium and Hard.
- Concert charts for 2/3/4 lanes, with Easy identical to 2.17. Concert lanes, goal and pass boundary per tier. Parade goal per tier (relaxed passes, spam fails) and a real parade run.
- The difficulty.gd API. Tiered places resolve to dry, clear, level points in the map that are connected to the route graph, at every tier. Pay is 1.5x on Hard; a mid-mission switch keeps the place and the pay tier; SRT stops per tier.
- The title / New Game flow: slots, Story, difficulty, Wardrobe, Start, Back. The no-overlap layout assertion at 1280x800, 1920x1080, phone portrait and phone landscape with touch. The pause Difficulty row.
- Save → fresh-process Continue for 2 slots: file, bucks, owned, position, difficulty and appearance. Time of day is compared with a tolerance for the clock running during the load.
- District API basics, zoo lazy build/unload, and 30 s of live streaming over 4.7 km with no script errors.

## Verification

- **Stability:** five plain runs, all PASS, 191–193 s (logs `build/smoke/20261006-21{2616,3128,4330,4643,4954}`). One more run under `tools/with_data_guard.sh` passed in 191 s with `data_guard: PASS` (`build/smoke/20261006-215335`).
- **It fails when it should.**
  - **Scratch copy (as asked).** I made a reflink copy of game/ and tools/smoke under `build/.smoke-scratch/` (since deleted), edited its `quests.json` so one of Cameron's gigs had the giver `kit_morales`, and ran it with `SMOKE_GAME_DIR`. The suite FAILED with exit 1:
    - `content` caught "q_first_wheels giver kit_morales".
    - `story` caught the chained gigs not being available, at all three tiers.
    - The game's own SCRIPT ERROR was caught too.
    - The real tree was untouched.
  - **In-memory fault injection** (`SMOKE_BREAK=json,chart,dry,overlap,script`, no files touched) also FAILED with exit 1:
    - `scripts`: a missing script.
    - `content`: truncated quests.json.
    - `charts`: a 4-note song.
    - `ui_layout`: MissionPanel × FirstStepsCard overlapping.
    - `difficulty` (`--break=dry`, tested on its own): a tiered pizza stop outside the map.
    - An earlier injection, a point in the Reedy at (-12, 40), was *not* caught: `w._wet_at` says dry there. That may be worth a look by WORLD; it isn't a smoke bug.
- **`run_check.sh`:** check_b39_rhythm PASS in 75 s; an archived name is refused; check_b36_district_api has 1 known failure (below).

## Findings for other owners (not fixed; outside my files)

- **`check_b36_district_api.gd`:** its first assertion fails on today's tree. The district site has no parked cars ("parked cars within 200 m of the site centre: 0"), so "the site has parked cars" fails. Everything else passes. The smoke `district` module ports only the passing parts. Check whether parked cars near Webster/Calvin went away on purpose (b37/b38 street work).
- **`data/activities/quests.json` and `data/npc/npcs.json` (source data) were not re-synced after the b39 cast change**, so the archived `check_content.py` reports 62 problems. Other data drift: the zoo gate x is 1177.4 in zoo.gd and 1176.1 in the landmarks (`check_zoo_footprint.py`), and `check_business_names.py` has a food_truck hash mismatch.
- **The compile-time preload trap.** A check that preloads `ground_ray.gd`, `main.gd`, `content.gd` or `player.gd` at the top fails with "Identifier not found: ControllerUI": since b36 the chain reaches passive_cam.gd, which uses the autoload. That is why check_b28_neighborhood and a dozen others died. New checks should `load()` game scripts in `run()`.
- **`check_b24_world_missions.gd` stays in tools/**, even though its own run() is stale: check_b28_batting.gd extends it.
- **The b39 brief's line "Don't run tools/check_all.sh"** is now moot: it is archived.

## Files needing a rebake

None.

## New mechanics invented

None. These are test tools only.

## Proposed (not applied): parallel Android export in tools/build_release.py

From the b39-qa log times, the Android chain is about 2 min (stage 43 s, import 12 s, export 35 s, sign 25 s, checks 5 s). It now runs after the ~2 min of desktop exports. It stages into its own project dir (`/tmp/srs-<build>-android-stage`), so it can run beside them. This change starts it in a worker thread right after `release-import`:
- It gets its own `XDG_DATA_HOME`, with the export templates symlinked, so two Godot exports never share editor settings.
- The keystore variables go into the Android env copy only.
- It is joined before packaging, so an Android failure still aborts the build.

Expected saving: about 2 min per release. Risk: CPU and IO contention between two exports, which is fine on 40 cores, and interleaved step names in stdout (the logs stay separate). Try it on a dry `--build bNN-test` first.

```diff
--- a/tools/build_release.py
+++ b/tools/build_release.py
@@ -1,7 +1,7 @@
 #!/usr/bin/env python3
 """Export the reviewed working tree; isolate userdata and stage Android from a fresh copy."""
 from pathlib import Path
-import argparse, hashlib, json, os, re, shutil, subprocess, tarfile, tempfile, zipfile
+import argparse, concurrent.futures, hashlib, json, os, re, shutil, subprocess, tarfile, tempfile, zipfile
 ROOT = Path(__file__).resolve().parents[1]
 parser=argparse.ArgumentParser()
 parser.add_argument('--build',default='b17')
@@ -16,7 +16,7 @@
 env = dict(os.environ, XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{args.build}-export-'), JAVA_HOME='/usr/lib/jvm/java-25-openjdk')
 gd = Path(env['XDG_DATA_HOME'])/'godot';gd.mkdir()
 (gd/'export_templates').symlink_to(Path.home()/'.local/share/godot/export_templates',target_is_directory=True)
-def run(command, name, timeout=1800):
+def run(command, name, timeout=1800, env=env):
     print(name, flush=True)
     with (QA/name).open('w') as log: subprocess.run(command,cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=timeout)
 # Recheck manifest against source before any platform export.
@@ -27,6 +27,26 @@
     path=ROOT/'game'/name.removeprefix('res://')
     assert (hashlib.md5(path.read_bytes()).hexdigest() if path.exists() else '-') == digest, name
 run(['godot','--headless','--path','game','--import'],'release-import.log')
+# Android stages from a fresh copy into its own project dir (STAGE) with its own user dir, so it can export while the
+# desktop presets export from game/. Started after release-import so the copy sees a settled game/.godot.
+android_env=dict(env, XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{args.build}-android-'))
+(Path(android_env['XDG_DATA_HOME'])/'godot').mkdir()
+(Path(android_env['XDG_DATA_HOME'])/'godot/export_templates').symlink_to(Path.home()/'.local/share/godot/export_templates',target_is_directory=True)
+raw=OUT/'android/raw.apk';apk=OUT/f'android/swamp_rabbit_surfers-{VERSION}.apk'
+def android():
+    e=android_env
+    run(['python3','assets-src/shrink/android_variant.py','--stage',str(STAGE),'--src',str(ROOT/'game')],'android-stage.log',env=e)
+    run(['godot','--headless','--path',str(STAGE),'--import'],'android-import.log',env=e)
+    props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
+    values=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
+    e.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
+    run(['godot','--headless','--path',str(STAGE),'--export-release','Android',str(raw)],'android-export.log',env=e)
+    run(['python3','assets-src/shrink/repack_apk.py',str(raw),str(apk)],'android-signature.log',env=e)
+    run(['python3','tools/check_b9_assets.py',str(STAGE),str(apk)],'android-assets.log',env=e)
+    run(['python3','tools/check_pack_required.py','game',str(apk)],'android-required.log',env=e)
+    run(['python3','tools/check_pack_load.py',str(apk),'--android'],'android-pack-load.log',env=e)
+pool=concurrent.futures.ThreadPoolExecutor(max_workers=1)
+android_job=pool.submit(android)
 run(['godot','--headless','--path','game','--export-release','Linux',str(OUT/'linux/swamp_rabbit_surfers.x86_64')],'linux-export.log')
 run(['godot','--headless','--path','game','--export-release','macOS',str(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip')],'macos-export.log')
 run(['godot','--headless','--path','game','--export-release','Windows',str(OUT/'windows/swamp_rabbit_surfers.exe')],'windows-export.log')
@@ -42,19 +62,10 @@
     for f in sorted((OUT/'windows').iterdir()):
         if f.is_file():z.write(f,'SwampRabbitSurfers/'+f.name)
 with zipfile.ZipFile(win_zip) as z:assert z.testzip() is None and any(n.endswith('.exe') for n in z.namelist()) and any(n.endswith('.pck') for n in z.namelist())
-run(['python3','assets-src/shrink/android_variant.py','--stage',str(STAGE),'--src',str(ROOT/'game')],'android-stage.log')
-run(['godot','--headless','--path',str(STAGE),'--import'],'android-import.log')
-props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
-values=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
-env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
-raw=OUT/'android/raw.apk';apk=OUT/f'android/swamp_rabbit_surfers-{VERSION}.apk'
-run(['godot','--headless','--path',str(STAGE),'--export-release','Android',str(raw)],'android-export.log')
-run(['python3','assets-src/shrink/repack_apk.py',str(raw),str(apk)],'android-signature.log')
-run(['python3','tools/check_b9_assets.py',str(STAGE),str(apk)],'android-assets.log')
-run(['python3','tools/check_pack_required.py','game',str(apk)],'android-required.log')
-run(['python3','tools/check_pack_load.py',str(apk),'--android'],'android-pack-load.log')
 run(['python3','tools/check_pack_required.py','game',str(OUT/'linux/swamp_rabbit_surfers.pck')],'linux-required.log')
 run([str(OUT/'linux/swamp_rabbit_surfers.x86_64'),'--headless','--quit-after','3'],'linux-smoke.log',120)
+android_job.result()  # re-raises an Android failure (CalledProcessError) before packaging
+pool.shutdown()
 for file in [raw,raw.with_suffix('.apk.idsig')]:file.unlink(missing_ok=True)
 for name in ['launch.sh','launch-safe.sh']:shutil.copy2(ROOT/'tools/steamdeck'/name, OUT/'linux'/name)
 (OUT/'linux/README.txt').write_text(f'Swamp Rabbit Surfers {VERSION}\nRun ./launch.sh. Steam Deck: ./launch.sh --deck-basic\nSix independent Story / Free Play slots; legacy saves are preserved.\nStart: pause. X: use. LB: mission map. D-pad right / L3: Actions.\nmacOS and Android hardware validation is pending; see the accompanying checkpoint.\n')
```
