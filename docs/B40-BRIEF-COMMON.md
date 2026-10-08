# b40 common rules (all agents read this)

Project: Swamp Rabbit Surfers, a Godot 4.7.2 Greenville exploration game ("A Short Hike for Greenville"). The repo is /home/bmeares/projects/swamp-rabbit-surfers and the game is in game/. 2.18.0 (b39) shipped as 54bef58; HEAD is e106b09. This is b40, the **polish round** → 2.19.0. Read docs/HANDOFF-b40.md first. **Do NOT commit, and do NOT git checkout/reset/stash/restore** (other agents have uncommitted work in the same tree). `git diff` / `git show e106b09:path` are fine for reading.

- **Bennett's answers (2026-10-07):** persistent objective line YES (one subtle line); the Christmas parade moves to the real Main St; first festivals are Fall for Greenville, Saturday Market and Artisphere; Windows stays an unsupported download (no updater work).
- **Godot:** ~/.local/bin/godot, headless only on this box. Give every headless run `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`.
  - `--check-only -s` gives false errors on the autoload names. Verify with a real headless load or a check script.
  - A parse error in any file main.gd loads breaks every agent, so verify after every save.
- **Tests:** docs/TEST-SUITE.md. The release gate is `tools/smoke/run_smoke.sh` (~3 min); don't run it concurrently with another agent (ask main). Deep checks: `tools/run_check.sh <check>` (3 min timeout). Don't run tools/check_all.sh. Add smoke assertions for your area if cheap.
- **Mac Mini** (`ssh mac`, M1, Metal) is the only GPU box, for stills and timing. Take the lock with `mkdir /tmp/srs-mac.lock` on THIS box, release it (`rmdir`) promptly, batch shots into one session (< 20 min; CANOPY has priority for timing windows). If the lock is held, do other work and retry later (bounded waits only).
  - The Mac has no `timeout`. XDG_DATA_HOME is ignored there: use tools/mac_isolated_run.sh.
  - It has been up 12 days with swap in use; timing numbers are unreliable until it is rebooted. Note swap (`sysctl vm.swapusage`) next to every timing you report.
- **Disk:** / has ~28 GB free. Big scratch goes under /mnt/data_pool/srs-scratch/b40/<agent>/; keep only small final stills in build/b40/<agent>/. /tmp is RAM: delete your temp dirs when done.
- **Data guard:** see docs/TESTING.md. Generators need `--write`.
- **Rebake:** only HERO rebakes launch caches (`python3 tools/bake_launch_cache.py --write`), once, near the end, after main says go. Others list files that need a rebake in their checkpoint.
- **Off-limits:** project.godot and export_presets.cfg (only main/RELEASE). New input actions: ask main.
- **Ownership:** each agent owns the files in its brief. game/main.gd is shared: tiny additive edits only, re-read right before each Edit. For anything in another agent's files, send the exact request to "main" via SendMessage (main routes it). b40 agents: CHAR, CANOPY, HERO, FEEL (wave 1); EVENTS, UX, ROBUST (wave 2).
- **Bennett's bar:** calm, beautiful, relaxing; stylised PS1/PS2-era charm with a Short Hike / Sable / Firewatch palette; fix what players notice; no sparse art; real Greenville facts only; only the eight real people give missions (Steve has no glasses); never state the ear-hop limit; no towing; keyboard, controller/Steam Deck (1280x800) and touch for everything; Deck and Android perf matter (never make the frame more expensive without measuring).
- **Art changes need Bennett's approval:** produce before/after stills (Mac) early and put the paths in your checkpoint + tell main; keep the new look behind a const/flag that can be flipped back until main confirms approval.
- **Invented mechanics:** list every one in your checkpoint.
- **Shell hygiene:** no unbounded background wait loops; every wait ≤ 20 min. Kill your own background shells and Godot processes when done.
- **Finish:** write docs/CHECKPOINT-b40-<agent>.md (changes, verification, stills paths, files needing a rebake, open issues, invented mechanics). Your final message is a short summary plus the checkpoint path.
