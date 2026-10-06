# 2.15.0 (b36) release

Published 2026-10-05 at https://bmeares.com/greenville/update/ (stable.json serves 2.15.0, ABI 2). Android version code 28 (was 27). Nothing committed. No release notes written (in-game update string only).

Pipeline: bake_launch_cache.py --write (new finer-grained .bsc parts, 50.2 MB compacted) -> build_release.py --build b36 -> build_small_launchers.py (APK 31,655,402 B) -> check_updater (PASS) -> publish_updates.py. Logs: build/b36-{bake,build,launchers,updater,publish}.log.

## Patch sizes (client limit 64 MiB = 67.1 MB)
- Linux / macOS from 2.14.0: 61.8 MB (full 434.5 MB)
- Android from 2.14.0: 60.2 MB; from 2.13.0: 63.8 MB; from 2.12.0: 63.8 MB (full 256.7 MB)
- Everything older: full download. Desktop only patches from 2.14.0 (2.13.0 and older over budget).

## Quick fixes
- Done: collection_screen title wraps (24 pt in portrait) instead of truncating; bench prompt now "(F or B to get up)".
- Skipped: check_first_five.gd p.parked wait (test only); Peace Center grey bar through the lower monument lettering (it is a ledge in the glb, needs a re-export); Springer tunnel navy wing wall.

## Verification
- Per-file --check-only is useless for these scripts (autoload identifiers), so the gate was real loads: check_b35_story 84/0, check_b36_district 106/0, district parse_probe all true, no script errors.
- Not run: check_all.sh, packaged Mac smoke (Mac busy with district render, screen lock).
