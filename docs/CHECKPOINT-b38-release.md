# 2.17.0 (b38) release

Published 2026-10-06 at https://bmeares.com/greenville/update/ (stable.json serves 2.17.0). Android version code 30 (was 29); project.godot and export_presets version/name = 2.17.0. Nothing committed. check_all.sh not run. Launch caches not rebaked (no game/world file newer than WORLD's 11:11 bake).

Gate: check_b35_story 84/0, check_b36_district 130/0, check_b37_move --cam 52/0, check_b38_finale_timing PASS, check_b38_bridges PASS. Logs build/b38/chk-*.log.
Save check: headless new game -> save_time -> fresh process reload with temp XDG_DATA_HOME restored bucks/owned/position/time (PASS). No store_string errors in this run's logs.

Pipeline: build_release.py --build b38 -> build_small_launchers.py --build b38 (APK 31,655,402 B) -> check_updater PASS -> publish_updates.py. Logs build/b38-*.log.
Patches: from 2.16.0 Linux/macOS 44.4 MB (full 440.5 MB), Android 50.7 MB (full 262.4 MB); from 2.15.0 Linux/macOS 50.5 MB, Android 56.7 MB.
