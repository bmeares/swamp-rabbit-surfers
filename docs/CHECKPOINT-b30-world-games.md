# Games in the world · 2.10.0 (b30)

Published 2026-10-03 at https://bmeares.com/greenville/update/. Android version
code 22; native updater ABI 2 unchanged. Players update in Settings → Game updates.

Every tabletop "layout" puzzle is gone. The seven layout activities (five story
steps and two district bonuses) are now short rounds played in the game world.
Quest IDs, step counts and step order are unchanged, so existing saves keep their
place. A save that was partway through an old layout simply starts the new round.
The "No trivia" line in Shannon's welcome walk brief was removed.

## The three new games (`game/content/mission_arena.gd`)

| Game | How it plays | Where |
| --- | --- | --- |
| **Hop** | A floating platform climb on foot, in the spirit of A Short Hike. Jump between stones, steer in the air and collect every item. Falling just drops you to the ground, so you climb back up. Some platforms bob slowly. | Shannon: *Catch the runaway tour pennants* (balloon stones by Liberty Bridge). Nell: *Hang the field-album prints* (wooden observation platforms). Field Club bonus: *Canopy Dash*, five acorns with Gold under 40 s and Silver under 70 s. |
| **Trick Jam** | A 90-second ramp session on wheels, in the spirit of Tony Hawk's Pro Skater. Four kickers on the edges of a pad launch you toward the middle. In the air: steer to spin (180/360/540…), Jump for a Superman, Sprint for a Tabletop. Land facing forward or backward to keep the combo; a sideways landing bails. Chain jumps within 2.2 s to multiply the combo. Fly through the floating R-E-E-D-Y letters for +250 each. If you have no ride, a bike is lent for the round. | Devon: *Christen the welcome-stop ramps* (Unity Park, 1,200 points to pass). Commons bonus: *Riverfront Trick Jam* (replaces the night-market studio). |
| **Build** | Minecraft/Fortnite-style placement on a ground grid in the world. You carry the next piece over your head. Face a tile and press Use to place it; Use on a placed piece picks it up or swaps it. Green tiles show the open walking path from the IN arch to the OUT arch. The rules are the same solver-checked ones the layouts used, and the round completes automatically once every goal is met. | Tina: *Build the neighborhood play yard*. Knox: *Build the riverfront commons*. |

Rounds are short and live only while you play. Leaving the area, fast travel, or
**Help → End this round** ends a round at no cost. While a round runs, its own
banner (score, timer, goals) replaces the mission card. Story steps advance
exactly once. Practice and bonus rounds never repeat rewards. Best scores and
times are kept in `world_mission_arena` and shown on the mission page.

Sites were chosen by `tools/probe_b30_sites.gd`, which searches near each anchor
for ground that is flat, dry, free of trees and colliders. Shannon's course sits on
the Falls Park lawn above the river, not in the gorge under Liberty Bridge.
Nell's two courses stand in a clearing about 30 m from her notebook, between
the trees rather than inside their canopy. Tina's yard is on open lawn behind
the daycare, clear of the houses. The Commons trick jam moved to the conference district lawn
(`story:conference_plan`), since the riverside opening point has no open
26 m pad. During a jam, rider speed is capped at 72 % so flights land on the pad.

## Food trucks only on occasional evenings

The four parked food trucks (Falls Park ×2, Unity Park, Main St) no longer stand
there all day. Each truck comes out on roughly 2 of every 5 evenings,
17:00–21:30, staggered so they rarely all appear together
(`content.food_truck_out`). While a truck is away, its body, collision, menu
sign and menu are all off. Festival food trucks (`events/`) are unchanged. This is
done in `content.gd`, so the launch-cache input `world_builder.gd` is untouched
and the patch stays small.

Player support (`game/player/player.gd`): when `air_tricks` is on, steering in
the air spins only the rider's visual (`air_spin`), so the line of travel never
changes. There are two new air poses, `superman` and `tabletop`.

Data is authored by `tools/build_b30_games.py`, which is idempotent and writes
both `data/` and `game/data/content/`. It also rewrites the dialogue, greetings,
descriptions and district texts that described the tabletop models.

## Verification

- `python tools/check_content.py`, `python tools/check_world_missions.py` and
  `python tools/check_b27_activity_data.py` pass. The last two now require
  zero layout steps and still solve both build grids for multiple arrangements.
- `tools/check_b30_games.gd` passes **62 assertions, 0 failures**
  (`build/b30-qa/check_b30_games.log`). It checks real platform collision, collecting
  items, a kicker launch with a spin (2.9 m peak), loaner bike / speed / spin
  restore, build placement / swap / blocked tiles / solver arrangement, leaving
  the area, exactly-once story advancement, failed jams that keep the wallet and
  step, Free Play bonuses that never touch story steps, and the food-truck
  schedule. Rendered stills: `build/b30-qa/*.png`; single-site stills:
  `tools/render_b30_site.gd`.
- `tools/check_b28_neighborhood.gd` still passes (30/0).
  `tools/check_b27_missions.gd` fails at its retired-layout assertion, as expected.
- `tools/check_b27_layout_rules.gd` and `tools/render_b27_activities.gd` tested the
  retired tabletop UI. `check_b30_games.gd` supersedes them.

Physical Android, macOS and Steam Deck testing remains unavailable. The web3
(Three.js) port is on hold and still has the old activities.

## Release

`tools/build_release.py --build b30`, `tools/build_small_launchers.py --build b30`
(APK 31,655,409 bytes) and `tools/check_updater.py` (all updater regressions)
passed. `tools/publish_updates.py` verified the checksums and the ABI boundary.
Public patch sizes:

| From → 2.10.0 | Linux / macOS | Android |
| --- | ---: | ---: |
| 2.9.1 | 914,762 B | 6,952,916 B |
| 2.9.0 | 954,097 B | 6,993,759 B |

All nine public downloads in the signed `stable.json` returned HTTP 200 with
matching byte lengths. No physical-device validation was done.
