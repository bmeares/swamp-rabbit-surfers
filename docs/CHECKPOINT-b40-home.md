# b40 HOME checkpoint

Owner: the HOME agent. Nothing is committed. project.godot, export_presets.cfg and the launch caches were not touched.
Nothing under game/world or game/district was edited.

## 1. The cottage moved closer to town

- **Old spot:** Traction St in the Village of West Greenville, (-2599, -204), about 2.6 km out.
- **New spot:** an empty lot on **Pinckney Street in the Hampton-Pinckney historic district**, at `SITE (-293.66, -1188.22)`. The porch faces the street, `FACE (-0.630, 0.776)`.
  - The probe first found (-295.7, -1187.3). After main's review of the stills, the lot moved 2 m back and 1 m right so the porch sits behind Pinckney St's sidewalk (world.json: sidewalk 5.85–7.6 m out, street centre 12.5 m) and clears the back-left neighbour.
  - A straight front walk runs from the steps to the sidewalk, with each slab on its own ground height.
  - The mailbox stands on the verge, and you check it from the sidewalk.
  - The nearest neighbouring house kits are 3.9 m and 5.0 m from the cottage's footprint, with no overlap.
  - It is about 0.7 km from N Main St and 1.3 km from the Liberty Bridge.
  - There are house kits about 20 m on either side, so it reads as a lot on a real street.
- **How it was chosen:** `tools/probe_b40_home_lot.gd` probed 25+ inner streets for lots that are:
  - off the carriageway, every OSM / county footprint, the city-massing footprints, house kits, props, street lamps and scattered trees;
  - on ground with less than 1.6 m of slope;
  - next to existing house kits.
- **Everything that pointed at the old spot now follows `home.gd`:**
  - `SITE`, `FACE`, `STREET`, `STREET_SHORT`, `HOOD`, `HOOD_NAME`;
  - the map pin and fast travel (`home_marker`, `travel_xz`);
  - the toasts, the collection text and the world's yard keep ring (world_builder reads `SITE`);
  - the HUD place line (main changed hud.gd to read `HOOD`).
  - No mission waypoint pointed at the cottage, so none needed changing.
- **Old saves:**
  - A keyholder whose saved position is within 30 m of the old lot respawns on the new porch.
  - Every keyholder gets one toast: "Your cottage · Now on Pinckney Street".
  - The move is marked with `save.home.site = 2`. `OLD_SITES` lists the old lot.
  - If a slot is loaded after start-up, `_slow_tick` gives the toast but does not move the player.
- **Rebake needed (HERO):** the launch cache still clears trees and props from the old lot's 14 m keep ring, not the new one. Main has forwarded this.

## 2. The home in the story (real cast only)

- **Chapter 1 ends with the key:** `post:q_mike_pizza` gets two new Main St Mike lines.
  - "One more thing. Cameron asked me to give you this: the key to a little cottage on Pinckney Street, in Hampton-Pinckney. Every newcomer needs a porch."
  - "It's a short ride up from Main. Look for the little house on your map and fix it up however you like."
  - Both copies of cutscenes.json were edited and are byte-identical.
- **Mail from the cast:** `game/data/content/home_mail.json` (source copy `data/activities/home_mail.json`, byte-identical). Seven letters:

  | From | Arrives after | Gift |
  |---|---|---|
  | Cameron | `q_mike_pizza` (the key day) | map print |
  | Steve | `q_steve_concert` | record console |
  | Shannon | `q_shannon_tour` | Liberty Bridge model |
  | Mary | `q_mary_parade` | wall bike mount |
  | Tina | `q_tima_daycare` | magnolia vase, plus a kids' crayon drawing |
  | Knox | `q_knox_district` | Falls Park print |
  | Shanna | her first mission | bookshelf |

  - Each gift goes into storage.
  - A toast announces new mail once the screen is quiet.
  - The mailbox flag by the front walk goes up while a letter is unread.
  - Read letters at the mailbox ("F: Check the mailbox · N new letters"), or in the Village Catalog's new **Mail** tab. Inside the cottage that tab opens first while anything is unread, and it has a "Place the gift now" button.
- **Memory board:** a cork board on the front wall inside, by the door. It holds up to 8 cards: each letter's painted postcard, then your own newest photo-mode postcards (their thumbnails).

## 3. Interior look and flow

- **The cosy pass** sits behind `room.gd LOOK_B40`, a static var that flips back to the b36 room.
  - **Windows show the time of day:** a painted view of the sky, Paris Mountain on the horizon, a neighbour's gable and trees. It has five phases (dawn, day, golden, dusk, night with stars, the moon and lit neighbour windows), and the leaves follow the season.
  - **Lamp-lit nights:** at night the pendant dims and warms, and the decor lamps get brighter, warmer and wider (`home._lamp_tune`). The fire is unchanged.
  - **Room dressing:**
    - a darker two-tone beadboard wainscot;
    - three walnut ceiling beams, hidden in the decorate overview;
    - a welcome mat;
    - coat pegs with a cap, a tote and a scarf;
    - the memory board.
  - **Cost:** no new lights. The windows are unshaded textures (64×80, cached).
- **Decorating flow:**
  - The overview turns ±35° to see behind tall pieces: Z / X on keyboard, the right stick on pad, or the bar's "Turn" button on touch. It glides there.
  - The control hints list the new keys.
- **Catalog browsing:**
  - Items are sorted cheapest first.
  - Q / E switch tabs, as LB / RB already did.
  - Z / X or LT / RT step through the categories.
  - A hint line per device sits at the bottom.
- **Entering and exiting are unchanged:** a 0.3 s fade, then you spawn facing into the room. F at the door steps out.

## 4. Enter triggers sit at the front door

- **The bug:** `content/lifestyle.gd` used to index each enter point with a 5 m radius. For downtown buildings that point was the facade midpoint plus 1.5 m, so the prompt reached about 6.5 m into the street. For houses it was 0.8 m past the stairs.
- **Every entry is now a door zone.** `x, z` is the door on the facade facing the street and `nx, nz` is the outward normal. The prompt shows only from 0.5 m behind the door line to `DOOR_DEPTH` 1.5 m out, and within `DOOR_HALF` 1.3 m either side. For house porches it also needs to be within 2.2 m of the door's height.
- **How each kind of door is placed:**
  - **Downtown buildings:** the footprint edge (2.4 m or longer) facing the nearest road best (`facade_edge`).
  - **Neighbourhood houses:** the kit's `entrance` marker on the porch.
  - **lifestyle.json venues and named homes:**
    - McHan St homes snap to the nearest house door within 15 m.
    - Cafés and the store snap to the nearest facade within 16 m.
    - The Peace Center has no footprint (it is a landmark glb), so it keeps its plaza point with the zone opening toward the street.
  - **Vendor carts** keep a 3 m radius.
- **The cottage:** `near_door` uses the same zone on the porch.
- **Functions touched:** all in content/lifestyle.gd (`_prepare_entries`, `entry`, new `in_door_zone`, `_door_rec`, `facade_edge`, `_snap_facade`, `all_entries`) and home.gd `near_door`. No game/world or game/district code changed.
- **Check:** `tools/check_b40_doors.gd` (run with `tools/run_check.sh --timeout=900 check_b40_doors`, ~5 min) writes `build/b40/home/door_triggers.csv` (id, kind, door, normal, distance to facade, zone in road). It gives **6 passed, 0 failed**:
  - 6,884 triggers, every one facing a door, worst 0.00 m from its facade;
  - at the door 312 of 313 sampled show their own prompt (`house_3890`, a house kit overlapping a city mass, shows its neighbour's);
  - 4 m out, 0 of 313 do;
  - the cottage passes.
- **Report only (forwarded to HERO):** 50 zones (0.7%) touch a carriageway. These are house kits whose porch overhangs the kerb, and city masses that front directly onto a lane.

## Verification

- `tools/run_check.sh --timeout=900 render_b40_home` gives **32 passed, 0 failed** (headless; the Mac run gave 29/0 before the lot fix). It covers:
  - no neighbour house overlapping the cottage; the mailbox and front walk out of the road;
  - the new lot is clear (its own keep ring excluded), has no house kit on it, sits in Hampton-Pinckney and is 1.3 km from the Liberty Bridge;
  - old-save migration;
  - the key on chapter 1;
  - the letters: Cameron's with the key, all seven after their chapters, never twice, only the real cast, every gift a catalog id;
  - Mike's key line;
  - the mailbox prompt and its Use opening the Mail tab;
  - the door prompt on the porch but not on the walk;
  - inside, the memory board's 8 cards;
  - decorate, the view turn, and getting back out.
- `check_b36_home`: **83 passed, 0 failed**. Its hood assert now uses `home.HOOD_NAME`. The two script errors in its log come from map_overlay.gd and main.set_save, not from home.
- `check_b40_doors`: **6 passed, 0 failed**.
- Every save was followed by a headless load of home/*.gd, lifestyle.gd and the three tools.

## Stills

Mac M1, Metal, High, 1600×900, fall. Swap 1.2 GB in use; no timing was taken. All in `build/b40/home/`:
- `01_cottage_new_lot_day.png`, `02_cottage_new_lot_dusk.png`, `03_cottage_street_context.png`;
- `04_mail_letter.png`;
- after (b40 look): `10_interior_day.png`, `10_interior_night.png`, `10_interior_golden_corner.png`;
- before (the b36 room, `LOOK_B40 = false`): `11_interior_day.png`, `11_interior_night.png`, `11_interior_golden_corner.png`;
- `12_memory_board.png`, `13_placement_turned.png`;
- door triggers, with the b39 5 m ring in red and the b40 door zone in green: `20_door_trigger_house.png`, `21_door_trigger_downtown.png`.
  - The first 21 picked a city mass that overlaps a house kit. The pick now skips those.

Main approved the look; `LOOK_B40` stays on (the default).

**Reshoot done** (after the rebake; swap 0.94 GB; Mac run 32/0) with `ONLY=01_cottage,10_interior_day,12_memory,21_door tools/mac_b40_home.sh build/b40/home`. It replaced `01`, `10_interior_day`, `12` and `21`:
- `01`: the steps now land at the sidewalk through a short walk, and the mailbox stands on the street side of the sidewalk.
- `12`: the board is clear of the window.
- `21`: a clean downtown facade (green door zone at the wall, the red b39 ring out over the sidewalk and street). Its camera is partly blocked by a street tree; the framing is worth improving if it's reused.

## Files

- **Edited:** `game/home/home.gd`, `room.gd`, `placement.gd`, `catalog_panel.gd`, `decor_kit.gd` (the "kids" picture); `game/content/lifestyle.gd` (the trigger section only).
- **Data:** `game/data/content/cutscenes.json` and `data/activities/cutscenes.json` (two lines).
- **New data:** `game/data/content/home_mail.json` and `data/activities/home_mail.json`.
- **New tools:** `tools/check_b40_doors.gd`, `tools/render_b40_home.gd`, `tools/probe_b40_home_lot.gd` (a one-off probe), `tools/mac_b40_home.sh`. `tools/check_b36_home.gd` updated.
- **Needs a rebake:** the launch cache (the home keep ring moved). HERO owns this.

## Invented mechanics (flag for Bennett)

- Cameron arranging the cottage for newcomers, with Mike handing over the key. Before this, the key was simply "a gift from Mike".
- The letters and their gifts from the cast; the mailbox flag.
- The memory board (letters' postcards plus your own postcards).
- The overview turn while decorating.
- The cottage itself and its lot are fictional, on the real Pinckney St.
- No towing anywhere.

## Open issues

- The letters mention no real addresses beyond Pinckney St and the Hughes Main Library's South Carolina Room (Shanna's real workplace).
