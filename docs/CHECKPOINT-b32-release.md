# 2.11.0 (b32): smoother Deck, more to earn, real Greenville history

Published 2026-10-04 at https://bmeares.com/greenville/update/ (Android version code 24, ABI 2). Patch from 2.10.1: 47.6 MB desktop, 53.7 MB Android. It is larger than usual because the launch caches were rebaked for the far layer.

This release bundles four passes. Details are in their own checkpoints.

- **Steam Deck performance and no pop-in:** [PERF-b32-deck.md](PERF-b32-deck.md).
  - A new far layer (`game/world/far_field.gd`, `impostor_far.gdshader`) carries trees, buildings and houses from the stream edge out to 900 m on Basic and 1,200 m on Low.
  - Route pop-ins fell from about 4,000 to under 400 (0 trees; 4 buildings on Basic, 0 on Low). The camera sweep pops in nothing.
  - Main-thread spikes: on Mac M1 Basic the worst frame fell from 290 to 90 ms and the 1 % low rose from 36.8 to 48.7 fps; Low is about 4 % lower on average.
  - Downtown far tiles and landmarks load in the background.
  - A worker-thread crash in `terrain.height()` is fixed.
  - The launch caches were rebaked (57.5 MB).
  - No Steam Deck or rog numbers exist: rog was unavailable, so timings are from the Mac Mini.
- **Progression:** [CHECKPOINT-b32-progression.md](CHECKPOINT-b32-progression.md).
  - 32 accessories, 8 perks, 15 timed snack buffs from 7 fictional carts, and 14 milestone unlocks.
  - A new Collection screen (Pause → Collection, or Actions).
  - Restaurant dishes also count toward the snack milestone (`content.gd` → `progression.on_food`).
- **Lore and intuitiveness:** [CHECKPOINT-b32-lore-intuitive.md](CHECKPOINT-b32-lore-intuitive.md).
  - 157 of 161 mission steps teach a sourced Greenville fact; 28 new lore cards; 28 corrected cards.
  - A skippable first-steps walkthrough.
  - Prompts that follow the last device used.
  - Side quests get guidance.
  - Clearer "can't do that yet" messages.
  - The journal now has an opaque backing card over the pause screen.
  - The Unity Park bridge is now correctly named **Spinks Bridge** (the Spinks Family Foundation funded it; it opened Oct 22, 2021).
- **Models:**
  - **14 Perry Avenue:** built from Bennett's photos (`assets-src/build_perry_ave_14.py`). It is registered as a downtown hero facade on block `dt_m1033_p0215` and can be walked up to the door. The roof was darkened after review.
  - **Shannon Lavrine:** normal proportions and head (`body_scale` 1,1,1) and long hair. Only her data entry changed.

## Verification before export

| Check | Result |
| --- | --- |
| check_content.py · check_world_missions.py · check_b27_activity_data.py · check_b32_lore.py | all pass |
| check_b30_games.gd | 62 / 0 (a test-timing wait was fixed; the round itself was always correct) |
| check_b31_map_pad.gd | 23 / 0 |
| check_b32_progression.gd | 105 / 0 |
| check_b32_lore.gd | 49 / 0 |
| check_b28_neighborhood · check_b27_gear_photo · check_b26_store_shortcut · check_b21_polish | 0 failures |
| boot (600 frames) | no script errors |
| bootstrap manifest | 27 / 27 checksums match |

Known open items:
- **Lamp posts** are the last class that pops.
- **The house:** depth and a separate distant model wait on a landmark conversion that needs a cache rebake.
- **Shannon's feet** sit slightly below the sidewalk; this predates the change. Other characters may have the same problem; that wasn't checked.
- **Older failing checks:** `check_map.gd` travel/bands and `check_b24`/`check_b18` guidance still fail.
- **No physical device tests.**
