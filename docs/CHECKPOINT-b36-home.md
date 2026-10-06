# b36 HOME checkpoint

Owner: the HOME agent. Nothing is committed. project.godot, export_presets.cfg and the launch caches were not touched.
Nothing under game/data was regenerated.

The player now has a home to decorate with Rabbit Bucks. It is a fictional mill cottage on Traction Street in the Village of
West Greenville. This is the main long-term way to spend Rabbit Bucks.

## Files
- New `game/home/`:
  - `home.gd`: the `Home` node, in groups `home` and `collection_provider`. It owns the exterior, getting in and out, the key,
    storage and purchases, placement logic, the rating, trophies, keepsakes, the map marker and the collection.
  - `room.gd`: the interior room.
  - `decor_kit.gd`: procedural low-poly meshes for every catalog id.
  - `decor.json`: the catalog, colours, rating tiers and starter pieces.
  - `placement.gd`: the placement bar and all of its input.
  - `catalog_panel.gd`: the Village Catalog.
  - `tests/check_b36_home.gd`: the check.
- `game/ui/ride_store.gd`: a new **Home** tab that sells the decor. It uses `home.store_items / buy / preview / lock_reason`.
- `game/main.gd`, shared, with three small additive edits:
  - `_start` adds `res://home/home.gd`. This is skipped on a dedicated server.
  - In the Use chain, `$Home.use(p)` comes just before `lifestyle.use(p)`.
  - In the prompt chain, `$Home.prompt(p)` comes after lifestyle's. Inside the cottage it replaces lifestyle's "room actions"
    line.

## What it does
- **Location:**
  - The lot centre is (-2599, -204), facing Traction Street (0.78, -0.62).
  - The check confirms the lot is:
    - inside the map (FOCUS);
    - off every carriageway and building footprint;
    - free of scattered trees;
    - inside the Village of West Greenville polygon.
  - The first probed spot, on Smith Street, was 1.6 m from the map edge, so the lot was moved.
- **The exterior** is one merged vertex-coloured mesh, plus glass quads and box and convex colliders. It has:
  - butter-yellow lap siding, brick piers, lattice skirting, a standing-seam side-gable roof and a chimney;
  - two front windows with shutters and a green door;
  - a front porch with a haint-blue ceiling, rails, posts, two rockers and a hanging fern;
  - steps you can walk up, a front walk, a mailbox, boxwoods and a clothesline out back;
  - a porch light and warm windows at night;
  - seasonal touches: pumpkins in fall, a wreath in winter, azaleas in spring and summer.
- **In and out:**
  - F at the door fades the screen and calls `lifestyle.enter({id: "b36_home"})`. Lifestyle's box room is swapped for
    `room.gd`.
  - Because the home goes through lifestyle, every existing `lifestyle.inside` rule applies: the city is suspended, and
    `main.ground`, `save_time` and teleport exits all work.
  - `lifestyle.outside` is the porch. A save written inside lands on the porch, and `_fix_saved_position` repairs any older
    save that has a y over 3000.
  - The weather rig is hidden while you are inside.
- **The interior** is a 9 × 7 m room with a 3 m ceiling. It has:
  - beadboard walls and plank floors, both with procedural textures;
  - four windows that are bright by day, warm at dusk and deep blue at night, plus a front door;
  - a brick fireplace with a flickering fire, lit in fall and winter or at night, and a mantel;
  - a schoolhouse pendant light and the Village Catalog stand by the door.
  - Walls and ceiling are single-sided and face into the room, which gives a cutaway view from outside.
- **The key:**
  - It is granted automatically once `q_mike_pizza` is done (or the story is complete). This covers old saves.
  - In Free Play the key is granted at once.
  - A toast reads "A gift from Main St Mike · Keys to a little mill cottage". It waits until nothing else is on screen.
  - Starter pieces come already placed: a rag rug, an armchair, a side table with a lamp, and a fern.
  - `grant_key()` is safe to call more than once.
- **The catalog** has 53 pieces for sale, priced from 50 to 2000 Rabbit Bucks:
  - furniture, rugs, lamps, plants and wall art;
  - a Greenville set: Falls Park print, Unity Park poster, Swamp Rabbit Trail sign, Fluor Field pennant, mill-village quilt,
    map print, Liberty Bridge model, Mice on Main figurine, Reedy River fishing rod, trolley model, Swamp Rabbit garden
    statue, Reedy River aquarium, brass telescope, wall bike mount, and a 2000 RB Reedy River kayak.
- **Trophies:** 11 of them, granted automatically and placed on their own (the mantel first, then table tops, then walls or
  floor). They are awarded for:
  - the first pizza shift and story completion;
  - 5 ears and all ears;
  - 5 caches and all caches;
  - winning the race;
  - all overlooks;
  - the Mice on Main prize;
  - a 7-day golden rabbit streak;
  - a home rated Greenville Gem.
- **Placement:**
  - The grid uses 0.5 m cells, and there is an overview camera with a cutaway view.
  - A ghost shows the piece in green when it can go there and red when it can't, with a footprint highlight.
  - Floor rules:
    - floor pieces can't overlap each other;
    - rugs go under furniture;
    - small pieces snap onto table tops and the mantel.
  - Wall rules:
    - wall pieces go on the back, left and right walls, in a mid or high band;
    - windows block the mid band.
  - The fireplace, the catalog stand and the door swing are kept clear.
  - You can rotate, pick up and move, store back to storage, and cancel (which puts a piece back where it was). A table can't
    be picked up while something sits on it.
  - Wall and floor colours: 9 wall colours and 6 floors.
  - Controls:
    - **Keyboard and mouse:** mouse or WASD to move, click or Enter to place, R or the wheel to rotate, Q to store, Tab to
      pick the next piece, C for walls, V for floors, K for the catalog, Esc to finish.
    - **Pad / Deck:** stick or D-pad to move, A to place, Y to rotate, X to store, LB / RB to pick a piece, LT for walls, RT
      for floors, Start for the catalog, B to cancel or finish.
    - **Touch:** tap a spot, then tap it again to place, plus the bar buttons.
  - The bar is `lifestyle.panel`, so it counts as a ControllerUI screen. It sets `manages_pad_focus()` and is in
    `shoulder_capture`, so LB and RB don't open the map.
- **The Village Catalog** has four tabs: Shop (by category, with a turning preview, Buy, and Buy and place it now), Storage,
  Room (colours) and Rating.
- **The rating:**
  - Points come from each piece's cosiness, with less for duplicates. On top of that:
    - variety ×3;
    - +3 per distinct Greenville piece;
    - +8 for 3 or more lights;
    - +8 when the wall and floor are both warm or both cool.
  - The tiers are Cozy at 50, Homey at 130, Charming at 240 and Greenville Gem at 380. They pay 100, 250, 500 and 1000 Rabbit
    Bucks, each only once, when you leave placement mode. The last tier also gives the rosette trophy.
  - There are gentle tips.
- **Keepsakes** (for SOCIAL):
  - `grant_item(id)` takes ids of the form `friend_<npc>_keepsake` or `_special`.
  - Each one is drawn from `friends.gift_info(id)` as a wall panel, a plinth or a rug in the friend's colour.
  - The info is saved in `save.home.gifts` and goes on show by itself. Keepsakes are not for sale.
  - They have their own Keepsakes section in the collection.
- **The map:** `home_marker()` returns `{pos: door, label: "Home", travel: front-walk xz}` once you have the key. FIXES's
  `map_overlay` and `map_screen` already read it (the ⌂ button and pin). Fast travel lands on the front walk, which the check
  verifies.
- **Save:** everything is in `save.home`: `key`, `owned`, `placed` recs, `next_uid`, `wall`, `floor`, `tiers`, `trophies`,
  `gifts` and `best`.
- **The collection:** `collection_tab_title()` returns "Home". `collection_sections()` returns the cottage (key, rating,
  pieces), Decor (owned per category), Trophies, and Keepsakes.

## Verification
- `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://home/tests/check_b36_home.gd`
  gives **83 passed, 0 failed** on Linux. The same check on the Mac with `--render` also passes (one earlier assert was later
  relaxed for the keepsake section).
- It covers:
  - the lot;
  - the key: none on a fresh save, granted on an old save, and safe to grant twice;
  - purchases in the catalog and in Reedy Rides: price limits, refusals, and trophies or keepsakes not for sale;
  - every id builds a mesh;
  - in and out, standing on the floor;
  - every placement rule;
  - the mantel trophy;
  - save and load through JSON (floats included);
  - the rating paying once;
  - the collection;
  - teleporting out from inside;
  - fast travel to the pin;
  - `grant_item`;
  - shoulder capture.
- The Mac stills (M1, Metal, High) are in `build/b36-home/`:
  - `01_exterior_day.png`, `02_exterior_dusk_locked.png` and `13_exterior_evening_home.png`;
  - `04_interior_empty.png`;
  - `07_interior_decorated_day.png`, `08_interior_decorated_corner.png` and `09_interior_decorated_night.png`;
  - `05_placement_mode.png` (piano ghost, valid) and `06_placement_blocked.png` (blocked, with the reason);
  - `10_mantel_trophy.png`;
  - `11_village_catalog.png` and `12_catalog_rating.png`;
  - `03_reedy_rides_home_tab.png`.
- The Mac runs used their own tree, `~/projects/srs-b36-home`, through `~/srs-b36-home.sh`. The user dir was moved aside by
  `mac_isolated_run.sh`, and the lock was taken and released.

## Hooks for FIXES
- **HUD location line and minimap while inside:** they show "FALLS PARK", because the room sits at x,z ≈ 0 under ROOM_Y.
  Please show `main.lifestyle.current.name` while `lifestyle.inside` (it is "Your cottage" here, and the same fix helps every
  lifestyle interior). You could also hide the minimap indoors.
- The check lives at `game/home/tests/check_b36_home.gd`, so it ships as a tiny unused script. Move it to `tools/` if you
  prefer. It uses only `res://` paths.

## Hooks for SOCIAL
- `grant_key()` and `grant_item(id)` both exist and are idempotent.
- Photo-mode sharing works inside the cottage as-is.
- The album wall is not built yet; see Open issues.

## Hooks for SEASONS
- `weather.gd`: please hide the rain and snow rig whenever `main.lifestyle.inside`. HOME already does this for the cottage
  (`/root/Weather.rig.visible`), but other interiors still get rain indoors.

## Open issues
- **HUD location while inside:** see Hooks for FIXES.
- **Album wall:** not built. `photo_album.photos()` thumbs could become a framed photo wall item.
- **Front-yard tree:** a real-data tree stands in the front yard (seen in `01_exterior_day.png`). It's believable, but it hides
  part of the porch from the street. Removing trees is world-owned.
- **Lifestyle kitchen action:** "Use your home kitchen" (`actions.gd`) only checks `kind == "home"`, so it doesn't work in the
  cottage. That is SOCIAL's file.
- **Co-op clients:** they keep their own home in their own save. Purchases go through `st()`/`commit()` the same way
  `secrets.gd` does. Other peers can't see your interior.
