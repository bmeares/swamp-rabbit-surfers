# b36 TESTSAFE checkpoint: checks can't overwrite shipped data (PAUSED at the session limit)

## Status
- **Done:** the guard, the write gates, the dry-run tool, the check_all.sh rewrite, docs/TESTING.md, the write audit and the focus verdict. Details are below.
- **In progress:** the proof run of the full suite (task 6). Run 1 started at 17:41. It reached `foundation_patch` with every step passing except `focus_cache`, which fails on the stale geojson (see the focus section). I interrupted it at the pause; its interrupt path ran the compare, which reported **`== data_guard: PASS`**, and released the lock. The only note was `game/camera/tests/mac_stills.sh`, which CAMERA edited live. That file is under the strict read-only mount, so the run couldn't have written it. A small bug follows: the note says "(this run)" because the suite compares with `--ro=import`.
- **Next steps:**
  1. Take `/tmp/srs-checkall.lock` (check_all takes it itself), then run `SRS_CHECK_CONTINUE=1 sh tools/check_all.sh > log`. Expect about an hour with the world, first_five and jank steps. Confirm `== data_guard: PASS`, then paste the step summary below.
  2. Optional: make check_all compare game/ notes with the strict attribution, since only the assets step is writable.
  3. Main to decide on the focus.geojson option, (a) or (b).
- **Not started:** nothing else.

Bennett asked: "Fix tests to avoid overwriting data." Nothing was committed or reverted. The full rules are in `docs/TESTING.md`.

## What changed

**New files:**
- `tools/data_guard.py`: snapshot, compare and restore.
  - **Snapshot:** hashes and reflink-copies the guarded files into `build/.data-guard/<stamp>/`. The guarded files are game/data, data, every `.import`, project.godot, export_presets.cfg and the json files in the real Linux user dir. It also records the stat of `game/.godot/imported` and `game/`.
  - **Compare:** reports what changed in three groups: the run's own changes, changes made outside the run (in read-only areas), and import-cache resets.
  - **Restore:** copies files back in place, so the `data/` <-> `game/data/content` hard links survive. `--flagged` restores only the files attributed to the run.
- `tools/with_data_guard.sh`: snapshot, then run the command inside `bwrap` with read-only mounts, then compare. `--policy=strict` (the default) makes all of `game/` read-only except `.godot`. `--policy=import` makes only `game/data`, `project.godot` and `export_presets.cfg` read-only. Both policies also make `data/` and the real user dir read-only. Other flags: `--write` (a real build: no mounts, changes listed), `--restore` and `--no-snapshot`. When `XDG_DATA_HOME` is unset, it sets it to a temp dir. If bwrap is missing (the Mac, or `SRS_GUARD_NO_BWRAP=1`), only the compare runs.
- `tools/srs_write_gate.py`: `require(what)` exits with code 3 and prints the `--write` and dry-run commands unless `--write` or `SRS_ALLOW_DATA_WRITE=1` is given. When allowed, it strips `--write` from argv, exports the env var to child processes, and lists every file it rewrote, added or removed when the script exits.
- `tools/dry_run_build.sh`: runs any generator on a mktemp copy of tools, data, game/data and the landmark layouts (plus any `--with=` paths). It prints `would change` / `would add` and never writes to the repo.
- `docs/TESTING.md`.

**Changed:**
- `tools/check_all.sh`:
  - Takes one snapshot for the whole suite.
  - Runs every step through `with_data_guard.sh --no-snapshot`: `strict` for all steps except `assets`, which gets `import` because it runs `godot --import`.
  - Turns `g` / `g6` into commands instead of shell functions, because bwrap can't call shell functions.
  - Compares on finish, on an early exit and on an interrupt. Prints `== data_guard: PASS/FAIL`. `SRS_CHECK_RESTORE=1` restores what the suite changed.
  - Unsets `SRS_ALLOW_DATA_WRITE`.
  - FIXES's 3600 s timeout on the world step is kept, and the old md5 fingerprint is replaced.
- `tools/check_osm_sandbox.sh` now runs `dry_run_build.sh tools/osm/osm_to_world.py`.
- `tools/osm/focus.py`: `build(write=False)` is now the default. The only caller that writes is `osm_to_world.py`, which passes `write=True` and is gated. FIXES's `check_focus.py` change (`write=False`, three stale asserts turned into notes) is kept.

**Write gates added (37 generators).** The one-line gate goes at the top of `__main__` or of the script:
- **World and geo:** `osm/osm_to_world.py`, `osm/path_grade.py`.
- **Places and routes:** `build_parking`, `build_story_routes`, `build_map_focus_mask`, `build_falls_district`, `build_tree_points`, `bake_landmark_bounds`, `trail_paint`.
- **Missions and story content:** `build_world_missions`, `build_b27_activities`, `build_b30_games`, `build_b32_lore`, `content/build_parks`, `content/build_restaurants`, `content/patch_b33_missions`, `content/patch_b35_story`. Re-running any of these would overwrite DISTRICT's live content edits.
- **Launch caches:** `bake_launch_cache`, `rekey_launch_cache`, and `compact_launch_cache.gd` (needs `-- --write` or the env var; `bake_launch_cache.py --write` passes it on).
- **Scenes:** `author_compact_corridor.gd`.
- **Textures and imports:** `texture_imports.py` and `dedupe_textures.py` (only without `--check`), `textures/build_textures`, `textures/aerial_palette`.
- **County layers:** `bwg/export_{aerial,canopy,elevation,layers,trees}`, `bwg/handoff_world_builder`, `fetch_aerial_z17`.
- **Audio:** `audio/{synth,music_synth,import_field,build_mission_music,build_concert_chart}`.

## Audit (task 1)

276 scripts have write calls: 231 under tools/, plus assets-src checks and game/**/tests. The full lists are in `scratchpad/testsafe/audit2.txt`. Classification:

**A. Real build steps that write shipped data.** These are the 37 generators above, all gated now.

**B. Build and release steps that don't write shipped data.** They aren't gated; they read game/ and write to build/, /tmp staging, web3/ or the server:
- the release scripts: `build_release.py/.sh`, `build_b{9,10,11,16}_release.py`, `package_*.py`, `publish_updates.py`, `build_small_launchers.py`, `build_steamdeck_bundle.py`, `prune_old_builds.py`, `deploy_*.sh`, `install_update_nginx.sh`, `refresh_b7_android_stage.py` (/tmp stage)
- the web and render bakes: `bake_falls_web.gd`, `bake_native_scenery.gd`, `bake_b7_*`, `bake_b9_*`
- `launch_cache_shipped.py` (writes tools/launch_cache_shipped.json)
- `build_focus_ab_data.py`, `build_focus_parity_fixture.py`, `extract_glb_foundation_bases.py`, `plan_terrace_contours.py`, `propose_house_relocation.py`
- the Mac run scripts (they move app_userdata aside and restore it)
- `osm/search_index.py` (called only from the gated `osm_to_world.py`)

The assets-src builders write game/assets glbs. FIXES and WARDROBE own them; they're not gated, but they can't run under check_all's strict mounts.

**C. Checks that write only to temp.** 157 checks, probes, renders, profiles and reports under tools/, plus the `game/{camera,district}/tests` scripts. They write to `build/`, `/tmp`, `--out/--report/--json` paths or `user://`. None of them write to game/, data/ or .import files.
- These checks write `user://save.json` / `settings.json` / slots / calendar files directly (back up, overwrite, "restore"): check_activities, check_audio, check_b16_gameplay, check_b16_slot_reload, check_b23_cards, check_b24_core, check_b32_lore, check_b34_cutscenes, check_camera, check_economy, check_env, check_first_five, check_flyball, check_interact, check_map, check_render_resolution, check_ui, check_wildlife, render_pause_touch, report_*, retest_jank, check_jank (writes `user://jank.json` by default), and check_net.sh.
- Every check that loads main.gd also saves as it plays.
- So these are only safe with a temp `XDG_DATA_HOME`. check_all always provides one, and `with_data_guard.sh` provides one when it's unset and makes the real user dir read-only.
- The real dir `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers/` still holds fixtures from old unisolated runs (`b28_legacy_missions_fixture.json`, `b28_neighborhood_fixture.json`, `lifestyle_test.json`, `first_five_coop/`). Bennett's own saves there may have been touched by those old runs. I left them alone.

**D. Checks that wrote shipped data, now fixed:**
- `check_focus.py` overwrote `focus.json` / `focus.geojson`. Fixed by FIXES, and the default is now safe too.
- The `osm` step overwrote game/data. It's now a sandbox and opt-in.
- `check_assets` ran `dedupe_textures.py` and `texture_imports.py` in write mode. Both now run with `--check`, and they're also gated.

**Still writing shipped files, not in tools/ and not edited by me (owner: FIXES/WARDROBE, assets-src).** All are Blender validation scripts named `check_*` that write files:
- `assets-src/check_wildlife.py` writes `game/assets/v2/wildlife/wildlife_catalog.json`.
- `assets-src/check_ambient_vehicles.py` writes `game/assets/v2/vehicles/ambient_vehicle_catalog.json`.
- `assets-src/check_kit_lods.py` updates `assets-src/asset_manifest.json`.
- `assets-src/check_falls3.py`, `check_falls3b.py`, `check_menu_vista.py`, `check_seasonal_foliage.py` and `check_neighborhood_delivery.py` write reports. Some of these sit next to the assets they check; they're not shipped data.
- The rest of assets-src writes evidence json to `.claude/mailbox/.../evidence`.
- No suite runs any of these. Under the guard's strict policy their game/ writes would fail.

**Other agents' new b36 check files:** none of them write to game/, data/ or .import files. This covers `tools/check_b36_*`, `capture_/render_/playtest_/probe_b36_*`, `game/camera/tests/*`, `game/district/tests/*` and `assets-src/unity_sign/check_render_unity_sign.gd`. Their outputs go to build/, /tmp, `--out` paths or `user://`. They load main.gd, so run them with a temp `XDG_DATA_HOME`, or under `with_data_guard.sh`.

## focus.json / focus.geojson (task 4)

The `md5` values were checked against four sources:
- the 17:28 snapshot (`~/srs-snapshots/game-data-20261005-1728.tgz`)
- git HEAD
- the 2.14.0 release pack (`build/b35-release/content/android-content.zip`, `data/focus.json`)
- the Mac b35 reference copy `~/projects/srs-b35-world`, checked with a read-only md5 over ssh; I didn't take the mac lock for that one call

Results:
- `game/data/focus.json` = c93d6e07... in all of them: current, snapshot, HEAD, 2.14.0 and the Mac copy. **It's correct. Keep it.**
- `data/geo/focus.geojson` = 11500ad7... in current, snapshot, HEAD and the Mac copy. It isn't packed into the game. FIXES's restore matches what shipped.
- **Data inconsistency, which main should decide on.** The shipped `focus.geojson` predates the Paris Mountain connector corridor: it differs from `focus.json` by 0.41 km². `focus.build()` today reproduces the shipped `focus.json` geometry exactly. The symmetric difference is 0 km², and only the vertex start, ring order and the `source` string differ; the shipped string ends "...; Paris Mountain connector corridor (300 m radius) so the mountain is walkable from the city".
  - So the 16:04 clobber would have changed `focus.json` only cosmetically, and would have brought `focus.geojson` up to date.
  - Because of the stale geojson, check_all's `focus_cache` step FAILS on shipped data: `source_mismatch=58`, all near the corridor. It passed in earlier runs only because a clobber had just regenerated the geojson.
  - **Options for main:**
    - (a) Regenerate only `data/geo/focus.geojson`. It isn't shipped, so players see no change. This is a deliberate data write, done with `--write`, and FIXES or main should run it.
    - (b) Make `check_focus_cache.gd` treat source mismatches as a note when `payload_mismatch=0`, the same way FIXES relaxed `check_focus.py`.

  I did neither.

## Verification (task 6)

- Guard self-tests:
  - Under strict, a test command tried to append to `game/data/focus.json`, write `data/zz` and touch a `.import`. All three got `Read-only file system`, and the guard reported PASS with the repo untouched.
  - Under `--policy=import`, a `.import` reset to `size_limit=1024` was flagged as `this run`, and `--restore` put it back byte for byte.
  - In fallback mode (`SRS_GUARD_NO_BWRAP=1`), the same reset was flagged. Auto-restore was refused, because without the mounts another agent's edits can't be told apart, and the explicit `data_guard.py restore ... --flagged` worked.
  - Touching a `.godot/imported` ctex whose source hadn't changed was reported as `FAIL: the import cache was reset`.
  - Overhead is about 3 s per guarded command (snapshot plus compare of 6,287 files).
- Gates: `python3 tools/build_parking.py` refuses with exit 3. `tools/dry_run_build.sh tools/build_parking.py` ran in a scratch copy and reported "0 file(s) differ". `texture_imports.py --check` and `dedupe_textures.py --check` still run ungated. `compact_launch_cache.gd` and `author_compact_corridor.gd` refuse without `-- --write`.
- Full `tools/check_all.sh` run: partial (see Status). Partial run 1 under the new guard: these steps PASSED: focus, focus_fixture, content, quit, presets, env, terrain, terrain_extent, terrain_triangle, park42_ridge, foundations and foundation_patch. focus_cache FAILED on stale data. data_guard PASSED, so shipped data had zero writes. The log is in `scratchpad/testsafe/checkall.log`.
