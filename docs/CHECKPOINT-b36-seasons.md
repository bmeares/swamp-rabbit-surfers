# Wrap-up addendum (event density, final)
- Added to seasonal.json/seasonal.gd: deterministic "scatter" placement, 8 low-poly person/kid looks (crowds at NOMA, Duck Derby, Fourth at Unity), more chairs, blankets, booths, bunting, hay bales, and idle ducks on the Reedy (one MultiMesh). `--seasons` 83 passed / 0 failed after the change.
- Stills: `build/b36-seasons/pass5/` (v10 duck derby, v11 NOMA audience, v13 Fourth picnic; ray-checked cameras, 3 each). NOT reviewed by me: stopped for the release, so look before shipping.
- My Mac lock was released; no Godot processes of mine are left.

# Wrap-up (W-SEASONS, 2026-10-05 evening)

Files touched: game/interact/sit.gd, game/events/events.gd, game/explore/shortcuts.json, tools/capture_b36_seasons.gd (mine to extend).
Checks (headless, temp XDG): `--shortcuts` 121 passed / 0 failed, `--seasons` 83 / 0, `--indoors` 20 / 0 (all after the changes below).
Stills (Mac, one lock session, released): `build/b36-seasons/pass4/` (events), `pass4/redo/` (four-side re-shoots), `pass4/shortcuts/`.

1. **Honor Tower glide: NOT a game bug; the check's wait is wrong, and not the mat's 0.9 s either.**
   After `main.map.travel.emit`, `main.teleport()` parks the rider (`p.parked = true`) until the landing ring streams in
   (151 physics frames here). check_first_five waits only 10 frames, so the elevator `F` and the Jump press land while
   parked; glide.gd correctly ignores a parked rider. The zip mat is 4.2 m from the elevator exit and its radius is 0.95 m,
   so it never takes the Jump press. With the wait fixed (probe `build/b36-seasons-probe/ff5_dbg.gd`) the glide step passes
   (launched, map travel refused mid-air, landed 210 m out at 0.61 m/s) and so does the swim step that follows.
   **Hook for FIXES (tools/check_first_five.gd):** after each `main.map.travel.emit(...)` replace `await frames(10)` with
   `var wq := 0; while (p.parked or wq < 10) and wq < 1200: await physics_frame; wq += 1` (two places: the Unity/Honor Tower
   travel, ~line 201, and the Fluor Field travel, which already loops on `ekey` but see 2). The zip itself is covered by `--shortcuts`.
2. **Drive game night +0.** Cause: the same travel plus a radius. Fast travel to Fluor Field lands at the street door, ~80 m
   from the park's centre, and the `go_to` claim needed d < 40 m, so no claim happened (found stayed empty, +0). Fix in
   events.gd: `go_to` at `fluor_field` claims within 110 m, and `claim()` now returns early when `bucks <= 0`, so nothing
   can ever "claim" for 0. With the check's wait fixed the gamenight step reads `+60 Rabbit Bucks` once (verified with the
   probe).
3. **LB while seated.** LB is the map button (and yaw_left / photo_zoom_out). sit.gd stood the rider up on ANY pad button.
   Now keys and pad buttons only stand when they match STAND: moves, jump, sprint, cycle_mode, interact, **ui_cancel / gear / jet_down
   (B on a pad)**, throttle/pitch. LB (map), RB (photo), quest log, taxi, route, chat and bell no longer stand; Esc and P
   still pause / photo without getting up; F still stands through content.gd. **Hook for DISTRICT (content.gd lines ~1922 and
   the bench message):** the prompt says "(F to get up)"; change to "(F or B to get up)".
4. **Event stills (pass4).**
   - M. Judson tree: shot from the west (`e06_1_...`) shows the lit tree clear of shrubs, gifts round it, string lights.
   - **Ice on Main (new, moved to the Village Green, 104.9, -256.3):** the rink is now a level deck at the mean ground height of
     its 30 x 15 m footprint with a plinth down to 35 cm under the lowest ground, so the low side is built up and the high
     side sinks into the lawn; skaters stand on the deck. Stills `e07c`, `e07d` (good), `e07e`.
     Open: the rider is still on the sloping terrain on the rink (walking through the plinth by up to the slope, ~0.5 m); a
     rink-rect height override in world `ground_y` is W-WORLD's.
   - NOMA: the camera in `e11` was not inside the stage; the stage reads well from the south-east and north-east
     (`redo/r11_3`, `r11_4`): lights over the lawn, tables and chairs. Still no audience crowd (known, open).
   - Duck derby booths, Fourth at Unity picnic: the generic four-side re-shoot (`redo/r10_*`, `r13_*`) mostly landed in
     buildings or canopy; `r13_1` and `r13_3` are usable. The decor is there (bunting, blankets, booths) but these two
     remain on the sparse side; a hand-placed camera per spot would be better than my auto angles.
   - **Paris mast:** `top_post_m` raised 12 -> 26 m in shortcuts.json (cable rises with it; ride and checks pass). The stills
     (`s03`, `s03c`) are still inside canopy, so I cannot confirm it clears the trees. **Hook for W-WORLD:** keep trees out of
     the Paris lane: segment from (714.4, -11130.2) to (800.0, -9750.0), half width 5 m, and a 6 m radius circle round the
     summit mast; `shortcuts.tree_clearings()` returns exactly these segments.
5. Reruns done: `tools/check_b36_seasons.gd --shortcuts/--seasons/--indoors` as above; `check_first_five` still FAILs
   glide, swim and gamenight only because of the 10-frame wait (see 1).

# b36 SEASONS checkpoint (INTERIM 2: paused at 88% of the session limit)

Owner: SEASONS (game/events/*, game/explore/*, game/interact/*, game/weather/*). Nothing is committed.
- I did not touch project.godot, export_presets.cfg, game/main.gd, launch caches or game/data/*.json.
- Every file I touched parses. Check with `build/b36-seasons-probe/parse.gd` (it loads with the autoloads):
  `godot --headless --path game -s res://../build/b36-seasons-probe/parse.gd -- res://<file>`. Plain `--check-only -s`
  reports a false "Identifier not found: PerfTelemetry / ControllerUI".
- No Godot process of mine is running, here or on the Mac. I released the Mac lock; the lock that exists now is someone
  else's. The Mac app_userdata was restored after every run.
- Probes and logs are in `build/b36-seasons-probe/` (gitignored).

The first interim (the event table, the shortcut table and how both work) still holds, with the changes below.

## Done this resume

### 1. Real game
- main.gd builds `explore/secrets.gd` in `_start()`, and secrets.gd adds Shortcuts and Seasonal. So both run in the real
  game, and main.gd needs no edit.
- Note for every check script: the world is only built by `main._offline()` or begin. Waiting on `world_ready` before
  that just burns the whole deadline. Fixed in check_b36_seasons.gd.

### 2. Shortcuts: 121 passed, 0 failed (`-- --shortcuts`)
- **Paris zip.** Lake Placid is outside the map boundary (FOCUS); a teleport there is refused and no terrain streams in.
  - No cable to the lake, in one leg or two, stays inside FOCUS and clears the terrain.
  - New bottom: Paris Mountain's south slope at (800, ground, -9750). The cable is 1.38 km, the summit mast is 12 m, and
    the cable clears the terrain by 5 m.
  - The ride takes 72.6 s against 277 s on foot. `_end_ride` now snaps a zip landing to `main.ground`.
- **Rope.** The old tie-off sat 4 m from the Liberty Bridge fast-travel landmark (radius 5 m), so F opened the travel
  menu and blocked every later prompt. That was the cascade.
  - Moved the rope: top (-10, top, 94.5), bottom (-10, -12.2, 98.5).
  - The climb takes 6.3 s.
- **swim.gd: teleporting onto a deck over water.** The rider kept swimming under the bridge. Now swimming stops when the
  rider is more than 1 m above the surface.
- **swim.gd: unbound queries.** `water_at()` binds Interact itself when it is unbound. Under headless, Interact is
  disabled and never bound, so the river read as "none". That was STAGE's false river gap. A centreline probe found 0
  gaps within 450 m of the falls.
- **Gates.** The prompt reach is now 4.5 m, because the gate leaf stands 3 m onto the deck.
- **Map markers.**
  - secrets.map_markers() no longer merges in the shortcut markers. map_overlay.gd polls the group itself and draws
    them as diamonds; merging them as well drew them twice.
  - The check asserts there are no duplicates.
  - Still `s09` shows the diamonds.
- **NaN guard.** `_ray_down` and the "top" anchor now guard against a NaN `main.ground()`.
- **Check script.** It gained `--only=id,...`, a `why()` diagnostic and a dry approach for each shortcut.

### 3. Seasons: 83 passed, 0 failed (`-- --seasons`); env check (duck_derby) 2 passed, 0 failed
- **Nudging.**
  - `_fit()` and `_nudge()` move points off the carriageway and out of the water, and, where colliders exist, onto open
    ground.
  - Collectibles are re-settled within 110 m of the rider.
  - "at" and "around" decor is nudged, and every decoration is kept out of the water.
  - When a main_st spot has no open kerb point, it falls back to the nearest open spot, so the count is always met.
- **The tree.** It now stands on the M. Judson plaza at (98, -369), between the 130 S Main facade and Main St. Before, it
  was on the Court St carriageway.
- **Density pass** (Bennett: no thin art). Decor instances per event, before → after:

| event | before → after | added |
|---|---|---|
| Fall for Greenville | 264 → 817 | harvest displays and corn shocks every 13 m |
| Pumpkin season | 98 → 333 | jack-o'-lantern trios every 11 m |
| Holidays | 1 → 98 | gift pile, a ring of lights round the tree, lit planter trees every 14 m on Main |
| Artisphere | 24 → 91 | easels every 9 m, art racks |
| Duck Derby | 2 → 14 | 4 booths, derby bunting |
| NOMA | 5 → 25 | 8 tables, 16 lawn chairs, 8 light posts |
| Fourth | 8 → 34 | 16 bunting posts, 18 picnic blankets |

### 4. Indoor weather: 20 passed, 0 failed (`-- --indoors`, new)
- Tested in the real cottage (`home.enter_home`) under rain, thunderstorm and snow:
  - the weather rig is hidden and all emitters are off;
  - audio.rain is muffled to 0.18 against 1.0 outside;
  - there is no lightning flash;
  - the weather comes back on leaving.
- A node in group `indoors` also works, including `active=false`.

### 5. Other checks
- `check_b35_explore`: 57 passed, 0 failed (secrets.gd changed).
- FIXES' `check_first_five` glide report: my probe (`build/b36-seasons-probe/glide_probe.gd`) does not reproduce it.
  The elevator reaches the deck at (-1131.4, 37.9, -608.3), 4.2 m from the zip mat, the rider is not parked and the
  shortcut is not riding. Jump then starts the glide: `glide.active = true`.

### Mac stills
All are in `build/b36-seasons/`. The newest pass wins:

| pass | folder | contents |
|---|---|---|
| 3 | `build/b36-seasons/pass3/` | events, framed down the sidewalk or from a set side; not yet reviewed |
| 2 | `build/b36-seasons/pass2/` | shortcuts: s01 Falls Tower mat and cable, s02 Honor Tower mid-ride, s03 and s03b Paris, s04 rope, s05 gate, s06 and s07 Cleveland footbridge broken and mended, s08 kiosk, s09 and s10 map with shortcut diamonds |
| 1 | `build/b36-seasons/` | superseded |

Reviewed:
- Good: the rope, the footbridge, the Falls Tower mat, the Artisphere tents and the map.
- Pass 2 framing was poor for e02, e06 and e07 (tree hidden behind a plaza shrub), e10, e11 (camera inside the stage)
  and e13.

## In progress: exact next steps
1. **Relayed: Honor Tower glide (glide.gd).**
   - Rerun `tools/check_first_five.gd` (glide step). My probe launches fine.
   - If it still fails, compare the check's state after `walk_to` + `press("use")`: is the rider parked, is a ride under
     way, does `sc._mat_t` climb? The check waits only 10 frames, while the mat needs 0.9 s standing still.
   - Make sure the zip mat never takes the Jump press.
2. **Relayed: Drive game night pays +0** (`event:drive_game_night:fly_ball:2026` is claimed just by standing at Fluor
   Field).
   - Find the go_to claim in game/events/events.gd (`_key("drive_game_night", "Fly Ball")`).
   - Either pay its bonus on claim (the check expects 60) or claim only after a Fly Ball round.
   - The check expects bonus == 60 with no round started, so: pay on claim.
   - Rerun the check's gamenight step.
3. **Review pass3 event stills.**
   - Where a still is still sparse or blocked, adjust `ring()` / `row()` in tools/capture_b36_seasons.gd.
   - Rerun on the Mac with `~/srs-b36-seasons3.sh`. It runs events only; take the lock first.
   - If the plaza shrub hides it in every angle, move the tree.
4. Rerun `--seasons` once after any decor change.

## Not started / open
- **Zip cables pass through tree canopies** (Paris summit and the whole Paris line, one tree on the Honor Tower line).
  Players will notice.
  - Hook for FIXES: world forest/scatter should skip points within 5 m of each
    `get_tree().call_group`-able `shortcuts.tree_clearings()` segment, given as `[a: Vector2, b: Vector2, half_width]`.
    It is already implemented on my side.
- **NaN rays.** A physics body with a non-finite transform near the Falls / Liberty Bridge spams "Vector3 cannot be
  normalized" from rays: content.gd `_walk_y` via ground_ray.gd, and shortcuts. `main.ground()` returned NaN at
  (-10, 94.5) after a Paris trip. This is for FIXES/DISTRICT.
- **Mac capture hang.** A teleport after the Paris trip hung on the Mac: `ring_progress` never reached 1. The capture now
  does Paris last. This is for FIXES.
- Crowds at the NOMA concerts and the Duck Derby.

## Hooks
- **FIXES:**
  - `tree_clearings()` (above).
  - Shortcut diamonds already render; secrets no longer duplicates them.
- **DISTRICT** (content):
  - The Ice on Main rink is still to move about 70 m east, to Main & Broad (64.9, -236.3).
  - Confirm the `bridge_cleveland_park` id in the Nan Whitaker hook.
- **HOME:** the decor item ids are unchanged; see the first interim.
