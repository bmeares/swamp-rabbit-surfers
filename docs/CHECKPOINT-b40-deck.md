# b40 DECK checkpoint: Steam Deck install facts, 2.19.0 baseline timing, 2.20.0 install script, library art

Owner: DECK. Nothing committed. No game code touched. New files: `tools/deck_bench.sh`, `tools/deck_bench_summary.py`,
`tools/deck_install.sh`, `tools/deck_steam.py` (runs on the Deck). Scratch: `/mnt/data_pool/srs-scratch/b40/deck/`.

## 1. What is on the Deck (2026-10-07, before any change)

- **Device:** `ssh deck@192.168.0.77`, Steam Deck LCD (Jupiter), SteamOS 3.8.28, 8 threads, 14 GB RAM, on AC power. It was in
  **Desktop Mode** (KWin Wayland, Xwayland `:0`) when I started; the playtester switched to Desktop Mode at 20:54. All timing
  below is Desktop Mode.
- **Install:** `/home/deck/Games/SwampRabbitSurfers/` (`SwampRabbitSurfers-b11` is a symlink to it). It is the **thin ABI-2
  launcher from 2.7.0** (README "2.7.0", 2 MB bootstrap pck, `launch.sh` = `tools/steamdeck/launch.sh`) plus `icon.png` (the
  shortcut icon; it is not part of the tarball). There is a stray `~/Games/swamp_rabbit_surfers-2.7.0-linux.tar.gz`.
- **Content:** downloaded by the launcher into the user dir: `updates2/active.json` = **2.19.0** (abi 2, linux pack
  248b1ac6…, 574 MB) and `previous.json` = 2.18.0 (pack 5b65be3e…, 441 MB). updates2 = 968 MB.
- **User dir:** `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers/` (1.1 GB):
  - saves: `slots.json` (active 1), `slot_1.json` (+thumb, played to 20:52 today), `slot_4.json` (+thumb), `slot_5.json`,
    legacy `save.json`, `save.json.pre-library-change`;
  - settings: `settings.json` = **quality Ultra**, `render_resolution` "480p", `deck_b12` true, fullscreen, show_fps, a
    female/ponytail appearance, volumes; `renderer_override.cfg` = forward_plus; also `calendar.json` (epoch 2026-10),
    `first_steps.json` (done), `events_shared.json`;
  - `postcards/` (32 MB of player postcards), `logs/` (godot.log, perf.log, three b31 bench JSONs);
  - caches: `cache/tiles/3eefa815…` + `cache/build/7fa239a3….bin/.lm` (69 MB), `shader_cache/` (25 MB), `vulkan/` (13 MB).
  - launch.sh logs go to `~/.local/state/swamp-rabbit-surfers/deck-*.log`.
- **Steam shortcut:** Steam user `110434433`, `config/shortcuts.vdf` entry 46: appname "Swamp Rabbit Surfers",
  exe `"/home/deck/Games/SwampRabbitSurfers/launch.sh"`, StartDir `/home/deck/Games/SwampRabbitSurfers/`, icon
  `…/icon.png`, no launch options. **appid 3952275896** (stored in the vdf; NOT the classic crc32(exe+name)|0x80000000,
  which would be 2386965115, so the scripts read the appid from the vdf). Grid art already existed for it (from b11, Oct 1).
  So launch.sh's default applies: `--deck-default-ultra`, i.e. **the Deck's default quality is Ultra (Forward+, 0.75 3D
  scale)**, not Low.
- **Backups (taken before any change):** `/mnt/data_pool/srs-scratch/b40/deck/backup/`
  - `userdata_20261007.tgz` (33 MB: everything in the user dir except updates2, cache, shader_cache, vulkan);
  - `steam_shortcut_install_20261007.tgz` (shortcuts.vdf, the old grid art, the whole install dir, the launch.sh logs).
  Copies of both are also on the Deck in `~/srs-backup/`. The old grid art is also in
  `…/config/grid/.srs-art-bak-20261007T212302/`.

## 2. Baseline timing, 2.19.0 on real hardware

**How:** `tools/deck_bench.sh` (run on this box). It starts the *installed* launcher headful at 1280x800 fullscreen,
`--max-fps 60`, with the engine and user args `launch.sh` uses (`--perf --steam-deck`, Forward+ for Ultra, Mobile
otherwise), plus the Bench autoload args. It uses an **isolated user dir** (`XDG_DATA_HOME=/home/deck/srs-bench/xdg`), seeded
from the playtester's warm caches with the packs hard-linked. That matters: the bench swaps in a throwaway save, and an
autosave would land in the active `slot_1.json`. Bench.gd only backs up save.json, not the slot files.
Fall for Greenville is forced by writing `user://event_override.json` = `{"id":"fall_for_greenville"}` (the free-play
festival override; the bench save is free play) for that run only.

```
tools/deck_bench.sh seed                       # isolated user dir from the playtester's caches + packs
tools/deck_bench.sh suite base219 Ultra Low    # 8 runs, ~25 min; results in /mnt/data_pool/srs-scratch/b40/deck/bench/<label>/
python3 tools/deck_bench_summary.py 'base219*'
```
The suite runs, per quality:
- `city`: `--bench=city` (120 s at 24.3 m/s, Falls Park → Main St → the SRT to Unity Park);
- `falls_still`: `--bench=city --bench-speed=0 --bench-secs=45` (parked under the Liberty Bridge in Falls Park, facing north);
- `srt`: `--bench=north` (the whole trail north and back, about 250 s);
- `city_ffg`: `--ffg --bench=city`.

Each run's command line on the Deck is:
`XDG_DATA_HOME=/home/deck/srs-bench/xdg ./swamp_rabbit_surfers.x86_64 --resolution 1280x800 --fullscreen --max-fps 60 --rendering-method <forward_plus|mobile> -- --perf --steam-deck --quality=<Q> <bench args>`

**Results (2.19.0, Desktop Mode, AC, warm caches; 8 s warm-up; frame ms):**

| run | fps | p50 | p95 | p99 | max | ≥33 ms | ≥50 ms | ≥100 ms | 3D scale | max draws | main hitch causes |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **Ultra** city | 32.5 | 28.8 | 42.5 | 76.4 | 1149 | 875 | 117 | 9 | 0.75 | 1928 | pump, traffic |
| Ultra Falls still | 31.6 | 31.4 | 37.4 | 43.2 | 74 | 271 | 4 | 0 | 0.75 | 1572 | pump |
| Ultra SRT (north) | 34.2 | 29.5 | 38.9 | 56.6 | 98 | 1903 | 139 | 0 | 0.75 | 1947 | pump, traffic |
| Ultra city + FFG | 32.5 | 29.5 | 43.7 | 72.4 | 102 | 971 | 117 | 1 | 0.75 | 2014 | pump, traffic |
| **Low** city | 55.0 | 18.1 | 25.2 | 35.8 | 77 | 82 | 28 | 0 | 0.70 | 1108 | player_phys, pump, crowd_inst |
| Low Falls still | 55.6 | 17.9 | 25.0 | 31.1 | 100 | 18 | 5 | 1 | 0.70 | 970 | pump |
| Low SRT (north) | 54.9 | 18.5 | 25.2 | 35.6 | 117 | 185 | 56 | 1 | 0.70 | 1228 | player_phys, pump |
| Low city + FFG | 51.9 | 19.5 | 28.8 | 44.6 | 105 | 171 | 44 | 1 | 0.70 | 1325 | player_phys, pump |

Reading it:
- **Ultra (the Deck default) runs at about 32 fps, p50 29 ms, everywhere.** It is CPU-bound on the main thread. The hitch
  breakdown is dominated by the world `pump` (`_mm_build` slices of ~13 ms) and `traffic`. GPU time in the HITCH lines is
  ~14 ms, process ~26 ms. The adaptive scale floors at 0.75 because the Deck's Ultra target is 25 ms (40 fps) and the cost
  isn't the GPU. The 1149 ms max in Ultra city is a single stall at the start of the run; it did not repeat in the FFG run of the same route.
- **Low runs at about 55 fps** (p50 18 ms, p99 31-36 ms), with a few dozen ≥ 50 ms hitches per run (player_phys, pump,
  crowd_inst).
- **Fall for Greenville:** Ultra no measurable fps change (p95 +1 ms, events 0.34 ms/frame). Low −3 fps, p99 +9 ms,
  ≥ 33 ms hitches 82 → 171, draws +20 %, primitives 1.61 M → 2.22 M. That is acceptable; the FESTPERF changes held up on hardware.
- Load to the world (Continue) is ~16-18 s warm. One cold Low run took 53 s, because it was the first Mobile-renderer run in the bench dir (pipeline caches).
- Raw: `/mnt/data_pool/srs-scratch/b40/deck/bench/base219_*/{bench_*.json,perf.log,godot_stdout.log}`, suite log
  `suite_base219.log`.

## 3. 2.20.0 install: `tools/deck_install.sh`

```
tools/deck_install.sh --info                      # what is installed, shortcut, appid, grid files, active pack versions
tools/deck_install.sh                             # install the published 2.20.0 (installer URL from stable-abi3.json)
tools/deck_install.sh --src build/b41-release     # or a local release dir / .tar.gz / URL
tools/deck_install.sh --art-only [--art <dir>]    # re-install library art only (re-runnable any time)
   options: --no-preseed  --no-steam-restart  --channel <file>  --test-root <dir> (rehearsal, no Steam)
```
Steps (all as user deck, no sudo):
1. **Backup.** It backs up the user dir (without packs and caches) and shortcuts.vdf to `~/srs-backup/` on the Deck, and copies them to `…/deck/backup/` here.
2. **Install.** It stops the game, moves the old install to `~/Games/SwampRabbitSurfers.prev-<stamp>` (one kept), and
   extracts the tarball in the same place. SHA256SUMS is checked when you give a release dir. The repo's `game/icon.png`
   (the new rabbit icon) is installed as `icon.png`.
3. **User data.** Slots, settings, postcards, logs and shader caches are kept. It deletes `cache/tiles` and `cache/build`.
   `updates2/` is left for the ABI-3 launcher's `clean_legacy()`, which deletes it on first launch. That run doubles as a
   hardware test of the legacy clean-up.
4. **Pre-seed** (default). It fetches the signed `stable-abi3.json` and the linux content pack on the Deck and checks the
   sha256 against the signed payload. Then it writes `updates3/<sha>.pck` + `updates3/active.json`, the same files a finished
   in-game download leaves (the launcher still verifies the signature at boot). Use `--no-preseed` to test the real
   first-run download screen instead; that needs a button press on the Deck.
5. **Steam.**
   - It stops Steam with `steam -shutdown`.
   - `deck_steam.py ensure` makes sure the shortcut's exe, StartDir and icon point at the install. It is the same path today,
     so this is expected to be UNCHANGED. It refuses to write shortcuts.vdf while Steam runs and keeps a `.bak.deck-<stamp>`.
   - It copies the art into `grid/<appid>{p,,_hero,_logo}.png` and moves any other file for those slots aside.
   - Then it starts Steam again. In Game Mode, gamescope-session restarts Steam by itself. In Desktop Mode, the script starts
     it as a `systemd-run --user` unit. A plain `setsid steam` from ssh dies when the ssh session closes; I found that out
     here and fixed it.
   - **Steam only reads new grid art when it starts.** Without the restart (`--no-steam-restart`), the art appears after
     the next Steam restart or reboot.

**Verified now:**
- `--art-only` ran 3 times. Steam stopped and came back (stable after 21 s, Desktop Mode).
- Steam's library page shows the new hero and logo: `/mnt/data_pool/srs-scratch/b40/deck/steam_art_desktop.png`.
- Re-runs back up nothing when the art is unchanged.
- The list icon is still the old `icon.png` until the install step copies the new one.
- `deck_steam.py` round-trips the real shortcuts.vdf byte-for-byte. It was tested on a copy for unchanged, changed and new-entry edits.
- Full rehearsal with `--test-root` (scratch Games and user dir, no Steam) on the **snapshot** 2.20.0 tarball from
  `abi3root/build/b41-release`:
  - SHA256SUMS OK;
  - the install, and the `.prev-*` move on the second run;
  - pre-seed tested against the live `stable.json` (2.19.0 pack, sha verified, 573 MB in ~10 s on the LAN).
  - Rehearsal files are deleted.

## 4. To do when main says 2.20.0 is published
```
tools/deck_install.sh                                    # installs 2.20.0 from stable-abi3.json, art, Steam restart
tools/deck_install.sh --info                             # expect README 2.20.0, updates3/active.json 2.20.0 abi 3
ssh deck@192.168.0.77 'cd ~/Games/SwampRabbitSurfers && DISPLAY=:0 ./launch.sh'   # or Play in Steam: first launch
#   -> check: reaches the title, updates2/ deleted, no failed.json, settings/slots intact, new icon in Steam
tools/deck_bench.sh seed                                 # re-seed the bench dir (now with updates3; caches are cold)
tools/deck_bench.sh run warm_Ultra Ultra --bench=city; tools/deck_bench.sh run warm_Low Low --bench=city   # warm caches, discard
tools/deck_bench.sh suite b41 Ultra Low
python3 tools/deck_bench_summary.py 'b41*'; python3 tools/deck_bench_summary.py 'base219*'
```
Note whether the Deck is in Game Mode or Desktop Mode. The baseline is Desktop Mode. In Game Mode, a window started over ssh may not get
focus under gamescope; switch to Desktop Mode for the bench if it doesn't show.

## Open issues / notes for main
- **The Deck default is Ultra and runs at about 32 fps (main-thread bound: pump `_mm_build`, traffic).** Low gives about 55 fps. If
  "Deck and Android perf matter" means the default should hit 40+ fps, the options are making Low/High the Deck default, or
  cutting the Ultra pump/traffic cost on the Deck. That is main's call; I changed nothing.
- The playtester runs Ultra with `render_resolution` "480p". The bench uses the tier's own scale (Auto). The playtester's own
  numbers may differ a little, but the run is CPU-bound anyway.
- Bench.gd backs up save.json/settings/renderer_override but not `slot_N.json`. A bench in a player's real user dir can
  have its throwaway save autosaved over the active slot. deck_bench.sh avoids this with its own XDG dir. Worth a fix in
  bench.gd (ROBUST/PERF owner), not mine.
- The 2.7.0 tarball in `~/Games/` and `~/srs-bench/` (about 100 MB of copied caches; the packs are hard links) are left on the Deck.
  `rm -rf ~/srs-bench` when done.

## Invented mechanics
None.
