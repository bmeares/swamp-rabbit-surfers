# b76 — car-free loading stills, travel recovery, and a neutral rider name (2.45.2)

Bennett, 2026-10-20: cars in the Honor Tower Unity Park loading still; re-render that still and the other screenshots
on the bmeares.com/greenville page; re-render every loading-screen still; fast travel sometimes left the rider stuck
floating in the air with controls dead; and "Bmeares" was showing in the game.

## 1. Loading stills re-rendered with no vehicles

The four loading stills (`game/ui/loading/b40_{falls,liberty,unity,main}.png`, `ui/menus.gd` STILLS, the boot splash and
the cutscene backdrop) are re-rendered from the current world with **every car removed** — moving traffic, the Greenlink
trolley, the Bike Taxi pedicabs and all parked-car MultiMeshes.

- New tool `tools/render_loading_stills.gd`: the four shipped poses (Falls golden hour 19.6, Liberty night 21.5, Honor
  Tower 17.6, Main St dusk 20.95), drawn into an offscreen `SubViewport` at 1920x1080, quality High, summer, MSAA 4x,
  HUD off. It hides the crowd's `traffic` / `trolley` / `pedicab` nodes and every `parked_*` MultiMeshInstance3D.
- The crowd now spawns only `SPAWN_MIN` (130 m) out, so a teleport leaves the park empty. The tool clears the crowd and
  fills the ring (`census(true)`) so the postcards keep their people (12 within 64 m at Unity).
- Rendered on the `pop-os` host (RTX 5060, Vulkan, Xvfb `:1`) under an **isolated `XDG_DATA_HOME`**: the first pass ran
  with the default user data dir, loaded the machine's active save slot (whose `story_festival` forced Fall for
  Greenville onto Main St) and wrote the render position back to that slot. Every later pass is isolated.
- Web page: the stills are downscaled to the 1600x900 JPEGs in `tools/landing/shots/` and copied to
  `/mnt/data_pool/greenville/site/shots/`; `publish_updates.py` rewrites the page (via `landing_page.py`) on release.

The shipped b40 stills were rendered 2026-10-07 from that day's world; these are from the b76 world, so the framing is
the same and the scene is current.

## 2. Fast travel no longer strands the rider

**Cause.** `main.teleport` parked the rider (`p.parked = true` — gravity and input off) and then waited for the landing
tile's collision ring with `while w.ring_progress(q, LANDING_RADIUS, false) < 1.0:` — **no timeout**. The startup path
next to it has one (`_wait_startup_ring`). If the tile pump is starved (a long teleport keeps the shared per-frame
budget busy loading GLBs, so `_process` never reaches `_pump`), the ring never reaches 1.0, `teleport` never runs
`p.parked = was_parked`, and the rider stays parked a metre above the destination: the reported "floating in the air,
controls do not work".

**Fix (`game/main.gd`).**
- The mandatory landing wait is bounded by `TRAVEL_LANDING_TIMEOUT_MS` (15 s); on timeout it logs and releases the rider
  (the normal pump finishes the ring during play).
- A watchdog in `_process_body` force-cancels any trip still pending after `TRAVEL_HARD_TIMEOUT_MS` (40 s), restoring
  `parked` and hiding the travel cover, so no await can ever leave the rider parked.
- `_travel_allowed` now uses the documented story-only rule (b44: fast travel is allowed during a mini-game and cancels
  its state via `_cancel_travel_game`). The old `busy(id)` call also covered trial / fly-ball / delivery / trishaw /
  glide and contradicted it — and `check_b9_travel`'s "Mini-games must allow fast travel" assertions.

## 3. No personal name in the game

**Cause.** `game/net/net.gd` set the multiplayer display name from the OS user:
`OS.get_environment("USER").capitalize()` — "bmeares" on this machine, shown as "Bmeares" on name tags, in chat and in
the Friends list.

**Fix.** The name no longer comes from the OS. `SRS_NAME` overrides it (the same env hook the relay URL uses);
otherwise a neutral trail name (`Rider`, `Cyclist`, `Skater`, …) is chosen once per session.

## Validation

- `tools/smoke/run_smoke.sh` (release gate): **SMOKE SUITE PASS, 21 modules in 299 s**
  (`build/smoke/20261020-222406`).
- `tools/run_check.sh check_b9_travel`: **PASS** (13 assertions; the mini-game-travel assertions now pass).
- No launch-cache rebake: no cache input (`world_builder.gd`, `falls_district.gd`, `CACHE_DATA` JSON) changed.

## Files

- **New:** `tools/render_loading_stills.gd`, `docs/CHECKPOINT-b76.md`.
- **Changed:** `game/main.gd` (travel bounds + watchdog + eligibility), `game/net/net.gd` (display name),
  `game/ui/loading/b40_{falls,liberty,main,unity}.png`, `tools/landing/shots/b40_*.jpg`,
  `game/project.godot` + `game/export_presets.cfg` (2.45.2, Android code 67).

## Invented mechanics

None. The render tool's vehicle hiding and crowd fill exist only in the tool.

## Release (2.45.2, b76)

- `build_release.py --build b76`: all four platforms exported and checked (Linux, Android, macOS, Windows); packages and
  checksums complete. `build_small_launchers.py --build b76`: SMALL_LAUNCHERS PASS (APK 31,417,414 B; Linux bootstrap
  4,425,656 B). `check_updater.py`: UPDATER PASS (ABI 4).
- `publish_updates.py --build b76`: patches from all 13 compatible releases on every platform (2.45.1 → 2.45.2 is
  ~5.5 MB desktop / ~11 MB Android); Published 2.45.2 on `stable-abi4.json`; ABI-2 and ABI-3 channels re-signed.
- Public verification: the landing page shows Version 2.45.2 and the notes; the four installer URLs and the four
  re-rendered shots (`shots/b40_*.jpg`) return 200.
- Committed and pushed to `origin/main` (60f5d51).

## Side effects / notes

- The render ran on the `pop-os` host; its copy of the project is at `~/srs` (about 5.5 GB) and the render outputs are
  under `/tmp` there.
- The first render pass (before the isolated `XDG_DATA_HOME`) loaded the machine's active save slot and wrote the
  render camera's `position` / `time` back into it. The slot's progression is intact; only the saved position and clock
  were overwritten.
- `check_b9_travel` was previously failing two assertions ("Mini-games must allow fast travel" / "Free play must allow
  mini-game travel"); the eligibility fix above makes it PASS.
