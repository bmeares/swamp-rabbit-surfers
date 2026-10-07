# 2.18.0 (b39) release

Published 2026-10-06 at https://bmeares.com/greenville/update/. stable.json serves 2.18.0 for linux, macos and android. Android version code 31 (was 30). project.godot and export_presets version/name = 2.18.0. Nothing committed. check_all.sh not run. Launch caches were not rebaked (WORLD did the final bake).

Gate: **skipped by Bennett** partway through to ship sooner. What did run (headless, temp XDG_DATA_HOME, sequential; logs in build/b39/release/chk-*.log):
- check_b39_difficulty 53/0, check_b39_rhythm 120 PASS / 0 FAIL, check_b39_ui 92/0, check_b39_cast 40/0, check_b35_story 84/0.
- check_b36_district was killed mid-run (exit 143). Not run: b36_social, b37_move --cam, b38_bridges, b38_finale_timing, b39_world, zoo, b25_concert, b33_deck_ui. The implementation agents ran most of these in their own checkpoints.
- Also run during triage: check_b28_neighborhood 30/0 (updated), check_b32_progression 105/0 (fixed), check_b35_explore 57/0 (fixed).

Save check (new tools/check_b39_save.gd; logs chk-save-*.log): uses the real title flow, `menus.start_new_game`, for slot 1 (Story, Medium, female/cycling/bob look) and slot 2 (Story, Hard, male/furman look). It sets bucks, owned and position, calls save_time, then reloads each slot in a fresh process. PASS for bucks, owned, position (0.00 m off), difficulty, appearance and day.
- **Hour (non-blocking):** the clock keeps running under the loading still after main.begin applies the saved time (ring wait, shader warm-up, map.warm), so the restored hour is 0.4–1.3 game hours later on this box.
- **Season** is not a save value: events.gd sets it from the calendar month on every load, by design.

Pipeline: build_release.py --build b39 (now with Windows) -> build_small_launchers.py --build b39 (APK 31,655,409 B) -> check_updater PASS -> publish_updates.py. Logs: build/b39-build.log, b39-launchers.log, b39-updater.log, b39-publish.log, build/b39-qa/.
Patches:
- From 2.17.0: Linux/macOS 43.4 MB (full 440.8 MB), Android 49.4 MB (full 262.7 MB).
- From 2.16.0: Linux/macOS 50.5 MB, Android 56.6 MB.
- From 2.15.0: Linux/macOS 54.1 MB, Android 60.2 MB.
Notes (181 chars): "2.18: Easy/Medium/Hard story, parade trick show, new-game wardrobe + tutorial, save-slot pictures, real Greenville cast, Unity Park & trail fixes, smoother streaming, Windows build."

## Windows: built, untested on hardware
- **Package:** `build/b39-release/swamp_rabbit_surfers-2.18.0-windows.zip` (370.5 MB) contains SwampRabbitSurfers/ with the exe (PE32+ x86-64 GUI), the pck (440.8 MB), libterrain.windows.release.x86_64.dll and README.txt. It was built from the existing "Windows" preset with no preset changes.
- **Icon:** Godot 4.7's built-in PE resource editing handled it. No rcedit was needed and there was no error.
- **Checks:** `file` PE header OK. check_pack_required PASS (5,739 files). check_pack_load PASS (4,035 scene roots, 171 instantiated). The zip testzip is clean. Included in SHA256SUMS.
- **Updates:** published as a **plain download only**, in releases/2.18.0/ and on the index page, with a note that it is unsigned and does not update in-game. It is not in stable.json, because updater.gd's `platform_id()` has no windows entry. Adding one changes updater.gd, which is the signed bootstrap/ABI boundary, so every client would need an ABI bump and a new installer. A Windows build reports "This edition updates through its download page."
- **Tool changes:**
  - tools/build_release.py: Windows export, PE/pack checks, README, zip.
  - tools/publish_updates.py: copies the Windows zip into the release folder (and its SHA256SUMS) and links it on the index page. The stable.json schema is unchanged.

## Stale-check triage
Only check_b27_missions and check_b28_neighborhood were compared against the 97107f7 baseline before main cut triage short. The scratch worktree has been removed.
- **check_b28_neighborhood:** updated. It failed because Cleanville (Tina) and the Relay (Mary) are now gated on the giver's chapter; the baseline passed 30/0. The fixture now completes the chapters through q_tima_daycare, and the final talks use each quest's last talk_to npc. Now 30/0.
- **Retired with a header note** ("stale after b39 CAST: invented givers removed; superseded by check_b39_cast"): check_b27_missions, check_b30_games, check_b34_cutscenes, render_b27_activities.
  - check_b27_missions also fails identically on the baseline: its tabletop-layout section has been stale since b30.
- **check_b32_progression:** the check was wrong, not the game. The rule story_complete gates the jetpack through `requires` (b37), not `unlock`; the check now accepts store items that require the rule. Now 105/0. lifestyle.json is unchanged.
- **check_b35_explore:** the jump apex bounds were stale after b38 raised JUMP_H to 1.9 m. The run measured 2.00 m and 18.84 m against b35's fixed 1.0–1.45 and 10–12.5 m. The bounds now follow `PLAYER.reach_height(n)` ±20%. Now 57/0. The earlier "under load" failures were this, not load.
- **check_b31_map_pad (13 failures) and check_b35_ui (1 failure):** skipped per main. UI showed they fail identically on the old code.
- **Game code changed:** none.

## Open issues
- The gate was incomplete (see above). The b36_district, b37_move, b38_* and b39_world, zoo, b25_concert and b33_deck_ui results are the agents' own runs, not this release's.
- The clock runs during the loading still (about 1 game hour on a slow load). A fix would re-apply the saved hour and day (not the season) just before begin_pending = false in main.begin.
- Windows has had no hardware run. Not done: SmartScreen/signing, a Vulkan/D3D12 driver check, and the location of the Terrain3D dll on real Windows.
- Disk: / has 28 GB free. build/b37-release was not moved. Old /tmp/srs-b3[3-8]-* export dirs from earlier rounds are still in /tmp.
