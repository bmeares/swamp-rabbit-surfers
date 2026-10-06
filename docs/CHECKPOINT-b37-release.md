# 2.16.0 (b37) release

Published 2026-10-06 at https://bmeares.com/greenville/update/ (stable.json serves 2.16.0, ABI 2). Android version code 29 (was 28), version/name also bumped to 2.16.0. Nothing committed. check_all.sh not run.

Pipeline: bake_launch_cache.py --write -> build_release.py --build b37 (run twice; second after fixing Android version/name) -> build_small_launchers.py (APK 31,655,403 B) -> check_updater PASS -> publish_updates.py. Logs: build/b37-{bake,build,launchers,updater,publish}.log, build/b37/chk-*.log.

Gate: check_b35_story 84/0, check_b36_district 130/0, check_b37_move 36/0, check_b37_audio PASS, check_b37_framing no FAIL.

Patches (from 2.15.0 only; the rest are full downloads): Linux/macOS 46.4 MB (full 440.7 MB), Android 52.5 MB (full 262.6 MB).

Not done: Mac stills (Peace Center monument band, bus orbit) skipped.
Also killed three stale until-pgrep shell loops from earlier agents.
