# b37 common rules (all agents read this)

Project: Swamp Rabbit Surfers, a Godot 4.7.2 Greenville exploration game ("A Short Hike / MySims / Animal Crossing for Greenville"). The repo is /home/bmeares/projects/swamp-rabbit-surfers and the game is in game/. 2.15.0 (b36) just shipped; this is b37 → 2.16.0. Do NOT commit, and do NOT git checkout/reset/stash. git HEAD is ancient and is not a restore source.

- **Godot:** ~/.local/bin/godot, headless only on this box. Give every headless run `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`.
  - `--check-only -s` gives false errors on the autoload names (PerfTelemetry, ControllerUI). Verify with a real headless load or your check script instead.
  - A parse error in any file main.gd loads breaks every agent, so verify after every save.
- **Mac Mini** (`ssh mac`, M1, Metal) is for visual stills. Take the lock with `mkdir /tmp/srs-mac.lock` on THIS box, release it promptly, and batch your shots into one session.
  - The Mac has no `timeout`.
  - Move `~/Library/Application Support/Godot/app_userdata/Swamp Rabbit Surfers/` aside per run and restore it (or use tools/mac_isolated_run.sh).
- **Data guard:** see docs/TESTING.md. Generators need `--write`. Don't run tools/check_all.sh; only the release agent does, if at all.
- **Rebake:** only WORLD rebakes launch caches (`python3 tools/bake_launch_cache.py --write`), and only when main says go.
- **Off-limits:** don't touch project.godot or export_presets.cfg.
- **Ownership:** each agent owns specific files (see its brief). game/main.gd is shared: make only tiny additive edits, and re-read right before each Edit. For anything in another agent's files, send the exact request to "main" via SendMessage.
- **Logs:** keep them small (no multi-GB logs). Pipe through grep or tail, and delete big temp files when done. /tmp is shared.
- **Bennett's bar:** calm, beautiful and relaxing; fix what players notice; real Greenville facts; keyboard, controller/Steam Deck and touch for everything; Steam Deck perf; no sparse art.
- **Finish:** write docs/CHECKPOINT-b37-<agent>.md (changes, verification, stills paths, files needing a rebake, open issues). Your final message is a short summary plus the checkpoint path.

Agents running in parallel: MOVE, WORLD, STORY, DISTRICT, UI, AUDIO.
- **Shell hygiene (Bennett asked):** no unbounded background wait loops. Every wait has a timeout (≤ 20 min). Kill your own background shells and Godot processes as soon as their result is in, and before you finish. Don't leave `until ...; do sleep` loops polling files that may never appear.
