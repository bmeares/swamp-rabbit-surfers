# Checkpoint: world-content round (2026-09-26)

Owner this round (no other agent editing these): world_builder.gd, terrain.gd (the aerial tint), world/*.gdshader +
interact/foliage_wind_disturb.gdshader (the leaf-card coverage fix), world/wildlife.gd (handed over mid-round), main.gd,
crowd/**, player.gd (movement / sprint / ride height / push-out only), interact/swim.gd + interact.gd, content.gd,
menus.gd (Settings: Play > Free play, the Controls text), touch_controls.gd (bell button), project.godot ([input], the
default renderer), tools/osm/osm_to_world.py, game/data/**, tools/check_*.gd, tools/render_stills.gd, README.md.

Small edits outside that list:
- `game/world/env.gd`: the tier -> renderer map (task B).
- `game/audio/audio.gd`: ring_bell no longer calls Crowd itself.
- `game/ui/hud.gd`: the stamina arc on wheels.
- `tools/check_perf.sh`: the gate is High on the Mobile renderer.
- `data/npc/dialogue.json` + `data/activities/quests.json`: the trail-counter quest text (source copies of game/data/content).
- `tools/external/install.py`: it globbed `usn_bush*` and copied `usn_bush_large`'s files as `shrub_round_large*`; it now
  skips a longer sibling id's files.

Nothing is committed.

## Result

- **Suite:** `bash tools/check_all.sh` on the live tree, **ALL PASS, 26 of 26** (the final run after every edit
  below except the two render_stills pose tweaks, which are not in the suite and ran clean on the Mac):
  osm, content, quit, presets, env, terrain, assets, world, world_mobile, player, camera, movement, rider, economy,
  flyball, map, activities, ui, wildlife, first_five, audio, interact, events, net, weather, crowd.
  - Earlier runs this round failed and were fixed: ui and interact hard-coded 11 journal species (now 13); interact
    checked the primitive rabbit's parts (the rig is in); presets had un-imported external files (fixed by `--import`).
  - check_interact's photo check failed once under box load and passed alone. See "What is left".
- **High tier on the Mobile renderer, Mac mini M1:** every pose 62 fps or better on a warm launch (table below). Warm
  launch to title **9.78 s** (a16; 9.95 s in a14, 9.42 s in a17); cold (first launch, writing the caches) 22.2 s.
- **Ultra (Forward+) on the M1:** 10-33 fps, and Continue took 362 s (f5). It is not playable on this 8 GB machine; see
  "What is left".

### Frametimes, High on the Mobile renderer

Mac mini M1, 1280 x 720 window, 3D at 1920 x 1080 (`--quality=High --target-height=1080`), warm run.

- **before:** the perf round's r15 (a lighter world, without this round's downtown model, props or crowds).
- **mid-round:** m5b, before the aerial tint and the external content.
- **final:** a14.

| pose | before (r15) | mid-round (m5b) | final (a14) | p95 ms final | draws final |
|---|---|---|---|---|---|
| bcycle_rusty | - | 69.7 | 72.1 | 14.9 | 400 |
| falls_park_lawn | 61.5 | 62.3 | 63.7 | 17.0 | 723 |
| hero_furman_night | 86.5 | 88.8 | 91.2 | 12.1 | 238 |
| hero_hampton_dusk | 82.1 | 82.0 | 79.2 | 14.1 | 284 |
| hero_hyatt_night | 66.2 | 66.0 | 66.0 | 16.7 | 393 |
| hero_ruin_golden | 85.4 | 87.6 | 89.8 | 12.4 | 236 |
| hero_sirrine_friday | 66.6 | 67.1 | 67.8 | 16.1 | 384 |
| main_street_crosswalk | 61.6 | 62.1 | 63.9 | 16.8 | 262 |
| main_street_day | 60.9 | 61.1 | 62.4 | 17.0 | 704 |
| main_street_night | 61.6 | 61.4 | 63.4 | 17.0 | 642 |
| paperclip | 64.6 | 66.4 | 67.3 | 15.8 | 505 |
| paris_mountain_golden | 81.6 | 84.9 | 86.1 | 13.4 | 212 |
| title_screen | 101.7 | 120.1 | 120.0 | 9.4 | 589 |
| title_vista | 86.4 | 79.9 | 81.0 | 13.3 | 567 |
| trail_code_summer | 68.6 | 70.0 | 71.0 | 15.3 | 461 |
| trail_furman_summer | 77.8 | 84.5 | 87.1 | 12.9 | 339 |
| trail_snow_winter | 86.0 | 87.5 | 89.7 | 12.8 | 324 |
| trolley_downtown | 62.8 | 63.9 | 65.8 | 16.4 | 644 |
| unity_commons | - | 65.1 | 66.8 | 16.2 | 377 |
| unity_park_paving | 66.2 | 66.6 | 69.6 | 15.7 | 507 |
| unity_park_trail_summer | 62.1 | 62.6 | 63.8 | 16.7 | 551 |
| unity_reedy_spring | 65.5 | 66.4 | 68.4 | 15.8 | 452 |
| **launch to title** | 18.4 s | 9.92 s | **9.95 s** | | |

**Launch (warm, M1), by stage:**
- Engine boot: about 0.9 s.
- Build-cache load: 0.85 s (read and unpack 0.52 s, decode 0.30 s, replay 0.03 s).
- The rest of the build: terrain, landmarks and the first streaming ring.

**How the frames got over 60:**
- Content animation is culled beyond 90 m (buses within 150 m). This matters because the frame is CPU-bound: turning
  content off gained 12 fps, half-resolution rendering gained nothing.
- Ground samples are cached per walker or bus and redone after 0.6 m of movement.
- `lift_at` rejects most ribbon entries with a packed bounding box before the exact test.
- Downtown near tiles are drawn out to 220 m.
- The Mobile light cap: the 8 nearest lamps and porches, minus the hero omni lights. With more than 8 paired lights
  the Mobile renderer lit nothing at all.

## Tasks, before -> after

**A. Downtown city model.**
- 1,632 of CHECKPOINT-downtown's buildings are placeable (the other 3 sit under a landmark). They replace 1,518 OSM
  boxes. 26 Main St lots keep their Codex storefront modules, where the footprint matches with an IoU above 0.6. The
  Commons' 2 buildings are left out for its override.
- Near tiles (220 m on High) stream in per building with LOD0, LOD1 and the -colonly hulls. Far tiles are merged, with
  per-building LOD1 where a tile has skips. 632 meshes use building.gdshader.
- Where the model's S Main bridge crosses the falls it becomes a deck, so the bus no longer drops into the pool.
- The check_assets snippet is in.

**B. Renderer and street pieces.**
- High is the Mobile renderer with the full world; Ultra is Forward+.
- Streets, sidewalks and trail are split into 64 m pieces below Ultra (1,224 street pieces), so each piece gets its
  own nearest lights and Main St reads lit at night.
- `env.renderer_of()` and `check_env` cover the map. The first launch never restarts; the desktop auto tier is High or
  Low.

**C1. Rusty.**
- Rusty is restored.
- No trees within 2.5 m of a landmark: 36 landmark keep-outs and pads, and inventory trees skip them.

**C2. The Commons.**
- It is no longer a church: 9 warehouse_brick_2f modules via `BUILDING_OVERRIDES`, no bell, and no church within 80 m.
- osm_to_world's corner-lot church picks now skip parks (30% overlap) and landmarks within 40 m.

**C3. Trail junctions.**
- 43 trail-to-trail junction patches (the convex hull of every arm's edge at its reach), including the spur by Rusty.
- The pale concrete patch on the trail is gone: 1,208 sidewalk points within 3.4 m of the trail are dropped, and 5
  OSM paths that double the trail are skipped.

**C4. BCycle.**
- The 14 stations sit on their geojson points, moved at most 17.2 m, and none are on a ribbon or across a path.
- Rusty's station is 5.0 m from the curved spur, on the spur's side of the trail.

**C5. Wheels sink.**
- The rider rides on the drawn surface (`ground_y` = terrain + ribbon lift). Lifts: trail 0.20, streets 0.15, Main St
  walks 0.17.
- The lift eases in (`_ride_height`), as rider_bike_trail shows.

**C6. Collision with people and vehicles.**
- `Crowd.push_out` moves the rider out of a person's soft circle (0.55 m overlap -> out) and out of the footprint box
  of a car, the trolley or a cab (0.85 m out).

**C7. Duke lamps.**
- Deduped within 2 m.
- Snapped to the kerb and pushed off the trail.
- The Main St lantern downtown, cobras elsewhere.

**C8. Sprint on wheels.**
- Shift sprints on every wheeled mode: x1.35 speed, faster cadence, drain x0.75.
- The HUD shows the stamina arc on wheels.

**C9. Free play.**
- Settings > Play > Free play gives every vehicle and look and tireless sprint (not the plane licence).
- It is saved in settings.json and the save. New Game keeps it.

**C10. Railbed grading.**
- osm_to_world grades the SRT to a 3% cap with a 60 m low-pass: Lipschitz envelopes, pinned at road crossings, chain
  ends, water, the falls and the tunnel. Willard St and the Paperclip are exceptions.
- It writes game/data/railbed.json.
- check_world asserts the result: p50 1.72%, p99 3.56%, max 17.8% (a pinned crossing).

**C11. Carve and water.**
- The river carve never cuts under a street or trail crossing (133 ribbon gaps under crossings).
- 0 of 635 street or trail points within 25 m of the Reedy are below its water. Asserted.

**C12. Trail counters.**
- Removed everywhere: world, places.json, content, quests (reworded "Mile Code Rounds") and checks.

**C13. Arterials.**
- 24 cars/km on the named arterials; check_crowd measures 5.0x the other streets' density at 18:00.
- 6 roll + hum voices on the Vehicle bus, no horns.
- Downtown cars stop 8 m before every junction, and longer while someone waits to cross.

**C14. Swimming exits.**
- The nearest ledge up to 2.6 m high within 1.6 m reach, with a capsule clearance test.
- Jump climbs out: out in 0.0 s at 0.69 m depth; climbing out on its own took 3.4 s.

**C15. Fast travel.**
- Map travel lands outside the door (`safe_spawn`: never in a footprint).
- 1,439 walk-in lobbies (3.6 m deep, 1.6 x 2.6 m doorway); a pool of 6 meshes within 30 m.

**C16. Bell.**
- B, the touch Bell button (on wheels), or X on wheels with nothing usable rings it.
- Agents within 6 m ahead step aside; nobody behind reacts.
- Gamepad X is no longer bound to the bell directly.

**D. Launch to title under 10 s on the M1.**
- The global pre-title build is cached in `user://cache/build/<hash>.bin` (162 MB): every script var except
  `BC_SKIP`, objects through a table, and a replay journal for the node-making calls.
- Warm launch is **9.95 s** (it was 18.4 s in r15).
- Far journal replays (placeholders, historic markers and mile plates beyond 700 m) now run after the title, with a
  2 ms box per frame. This took the replay from 1.0 s to 0.03 s.
- Bug fixed on the way: the Springer embankment's meshes were deferred as a lambda. The cache stored it as
  "<anonymous lambda>", which never ran on a warm launch (9 script errors a run). They are a bound method over plain
  arrays now, and the cache refuses any lambda.

## Added mid-round

**Aerial ground colour (docs/CHECKPOINT-aerial.md).**
- Each Terrain3D region's colour map tints the painted layers toward the graded SC imagery. Strength by layer: lawn
  45%, forest floor 20%, dirt 40%, meadow 45%, rock 30%, gravel 35%. The far field is 60% aerial.
- Texture gain x1.6 in `apply_season`. Terrain3D does not clamp it: albedo_color reads back 1.6, and the shader
  multiplies `_texture_color_array` raw.

Launch cost on the M1:
- Waiting for the start ring's maps cost **+1.0 s** (9.9 -> 10.9 s).
- The build is now lazy:
  - The load and every region's map run on WorkerThreadPool after the (blocking) build.
  - A region shows a flat 1/GAIN map, which looks untinted, until its map lands about 1 s later.
  - Far meshes are recoloured one per frame.
- Worker code is static over a shared Dictionary, so no task locks or outlives the node. `_exit_tree` waits for every
  task, which fixed the "corrupted size" abort at exit.

Loading:
- The loader reads the PNG directly if the project has not been imported, and skips the tint cleanly if there is no file.
- Low keeps the aerial at 16 m (8 MB instead of 33): Low-tier resident peak 947 MB against a 1,000 MB budget. The
  16 m map matches 8 m to within 0.8% per channel.

Stills on Mobile High:
- In falls_park_lawn, paris_mountain and main_street, lawns take a lighter yellow-green, lots stay tan and woods go
  olive. The brushwork stays; nothing reads photographic.
- The falls lawn now leans lime in fall light. That is the graded summer imagery under SEASON_MUL.

**External CC0 content (docs/CHECKPOINT-external.md).** Installed with tools/external/install.py.

Planting:
- Three USN shrubs: foundation plantings on about 30% of house lots (1-2 each), 12% of the park-edge groundcover, and
  the trail's understory at 4.6-6.5 m. They have their own cap of 14,000. When they shared GROUND_CAP they took it
  all from the ferns, flowers and cane.
- USN river birch (young, medium and mature) as 35% of the riparian forest (NLCD 90).

Street props (batched, with box colliders), per check_world:

| prop | count | placement |
|---|---|---|
| traffic signals | 727 | a pole per arm at every downtown junction of two through streets |
| stop signs | 9,108 | residential arms meeting a bigger street, all arms of residential 4-ways, the stem of residential T's |
| hydrants | 552 | every 90 m on downtown kerbs |
| dumpsters | 41 | 22-40 m behind the Main St storefronts |
| cones | 65 | round 6 construction sites |

None of 1,241 sampled props sit on a carriageway.

Wildlife (wildlife.gd, now mine):
- White-tailed deer (2 does and a buck) graze open ground at forest edges more than 3 km from Main St at dawn and dusk.
  They look up, go alert at 30 m and bolt at 18 m.
- A red fox trots the trail edge outside town at night and runs off at 15 m.
- Shiba and husky breeds join the dog walkers.
- The journal has 13 species.
- The wildlife rebuild hooks are in: mallard hens are every other duck; the rigged swamp_rabbit plays
  sit / nibble / hop, with `rabbit_visual()` kept as the fallback and render_lineups shim; `slide` doesn't loop.
- Swamp rabbits had never appeared at all: spots came from every third river vertex within 120 m, and long straight
  reaches have none. They now sample the nearest river segments, and check_wildlife asserts 4 at 22:00 by the Reedy.

**Leaf-card coverage (foliage_wind + the disturb copy).**
- The alpha test is mip-scaled: alpha x (1 + mip x 0.25), Golus' method, via the `mip_scale` uniform.
- Our willow oak LOD0 and LOD1 no longer thin to twigs at distance. They hold a full crown into the impostor switch
  (lineup_trees_lod on both renderers), and the far trees in trail_furman_summer keep their density.

**Fixes the stills showed.**
- **title_vista:** the trolley and the pedicabs sat at the world origin, under the Liberty Bridge in the Reedy, until
  a player existed. They are placed on their route at setup.
- **title_vista:** five residents anchored at the Liberty Bridge stood in the water. `main.ground` follows the falls
  pool, and Terrain3D's collider spans the falls hole. Standing residents now settle onto a walkable non-terrain
  collider (the deck) once after spawn, title included. Wander goals stay on the anchor's level and out of the gorge
  and the water.
- **main_street_day / night:** a tan or orange egg and a dark bar sat in front of the lens, and trail_code_summer /
  trail_snow_winter had a teal helmet and handlebar. That was the rider's own visual: a mode set rebuilds it visible,
  and pose() stood the rider in the lane under the camera. pose() now hides it every time and stands the rider 6 m to
  the right of the view.
- **main_street_crosswalk:** the eye sat inside a street tree's crown (since r15). It now searches a ring for the eye
  with the most room.

## Stills

Mac mini M1, all at `--quality=High --target-height=1080`.

- **Final, Mobile High:** `build/renders_world/world_a14/` (22 poses + HUD/map/loading/wardrobe) and
  `build/renders_world/world_a15/`, `world_a16/` (the final tree, both warm: the residents on the Liberty
  Bridge deck in title_vista), plus `world_a17/`, `world_a18/` (main_street_crosswalk and trolley_downtown with
  the final eyes). Crops: `cmp/a16_cw_pool.jpg`, `cmp/signals.jpg`.
- **This round, Mobile High:**
  - `world_m5a` / `world_m5b`: before the aerial tint.
  - `world_a1`-`world_a8`: aerial tint iterations.
  - `world_a9` / `world_a10`: external content, before the pose fixes.
  - `world_a11` / `world_a12`.
- **Ultra (Forward+):** `build/renders_world/world_f4`, `world_f5`.
- **Earlier this round:** `build/renders_world/{w1_mobHigh,w2_mobHigh,w3_mobHigh,world_m4a,world_m4b}`.
- **Before references:** `build/renders_perf/r15_mobHigh`, `r16_fp`, `r16_mob`.
- **Tree LOD lineups:**
  - after: `build/renders_world/lineups_{forward_plus,mobile}/lineup_trees{,_lod}.png`
  - before: `build/renders_lineups/lineup_trees_lod.png`
- **Side-by-sides** (`build/renders_world/cmp/`):
  - aerial before/after: `falls_park_lawn.jpg`, `paris_mountain_golden.jpg`, `main_street_day.jpg`, `title_vista.jpg`
  - `trees_lod.jpg`, `trail_furman_summer_a9.jpg`
  - contact sheets: `a9_sheet{0,1,2}.jpg`
  - `a14_fixes.jpg`
- **New poses:** `bcycle_rusty`, `unity_commons`, `rider_bike_trail`.

## What is left

- **Ultra on the M1:** 10-33 fps, launch 28 s cold, Continue 362 s. The cause is not measured. Memory pressure on the
  8 GB Mac, or Forward+ shader compilation on first sight, are the suspects. Ultra needs a profile on a bigger GPU, and
  possibly a lower Ultra foliage and streaming radius on 8 GB machines.
- **check_interact's photo check is load-sensitive.** The photo-mode ease is a real-time tween, and under box load it
  sits at time_scale 0.74 after 0.9 s. It passes on a quiet box. The fix belongs in the photo_mode owner's tween, or
  in the check waiting on the tween.
- **The falls pool has no swim volume under the Liberty Bridge.** swim.gd's pool box and the gapped river segments
  miss the reach below the bridge, and Terrain3D's collider spans the falls hole there. A player can stand on invisible
  ground about 4.5 m over that water. The Terrain3D collision needs the hole (or a clip), and swim.gd needs that reach.
- **Rusty's BCycle station is 17 m from its geojson point.** The spur side needed room clear of the Unity Park
  keep-out.
- **The build cache is 162 MB** on disk; the read and unpack take 0.5 s on the M1. No size breakdown yet: that is the
  next place to look for launch time.
- **Cold-launch counts can differ by one or two** (tiles, cards) between cold runs, from streaming order. It does not
  affect any check.
- **The shrub cap binds** at 14,000, so the lots planted first win. A per-neighbourhood share would spread them better.
- **Stop signs are rule-based**, from OSM classes, not the city's sign inventory. There are no signals outside
  downtown yet.
- **The aerial imagery is leaf-off, summer-graded.** Seasons tint on top, and the fall falls lawn reads lime. The
  city's leaf-on imagery would replace it without code changes. The map's "Aerial" toggle is the UI owner's.
