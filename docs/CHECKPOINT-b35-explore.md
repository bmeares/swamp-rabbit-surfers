# b35 EXPLORE checkpoint: Swamp Rabbit ears, secrets, overlooks

The idea is A Short Hike in Greenville: exploring is its own reward, and each ear you find makes the next climb easier.
Nothing is committed. No cache rebake is needed.

## What a player gets

- **Swamp Rabbit ears.** There are 14, and they work like A Short Hike's golden feathers.
  - With 0 ears you have the single jump you had before.
  - On foot, each ear adds one more Jump in mid-air, so 14 ears give 15 chained hops.
  - Each hop is a little weaker than the last (×0.93).
  - A hop adds its height to the arc whenever you press it while rising, so mashing Jump never wastes one.
  - Measured on flat ground: one jump with 0 ears reaches 1.28 m, 3 ears reach 4.56 m, and 14 ears reach 12.2 m.
  - The ears appear on the rider's head after the first one is found. Each ear owned shows as one gold bead, in two
    rows. Spent hops dim from the top down, and they relight with a warm flash on landing.
  - Each hop makes a soft procedural "fwump" that rises in pitch, plus a small puff of gold dust.
  - Finding an ear shows the "You found a Swamp Rabbit ear! N/14" line and a journal toast.
- **Where the 14 ears come from:**
  - 6 from story missions. STORY calls `grant(quest_id)`.
  - 5 hidden in the world. Each has a gentle glint and a light shaft you can see from about 650 m.
  - 3 sold at **The Ear Keeper's Cart**, a fictional cart on the sidewalk outside Reedy Rides. They cost 300, then
    600, then 900 Rabbit Bucks.
- **Golden caches.** There are 11 new ones on rooftops, on boulders and on top of the Falls Tower. They pay 150 to
  500 Rabbit Bucks each. The existing Springer St tunnel stash is counted alongside them.
- **Gossip.** Now and then (about every 75 s, at most), a townsperson within 9 m says a rumour in a speech bubble.
  - Example: "I heard something glints on top of the Falls Tower…"
  - A rumour puts a "?" on the map.
  - The order is: today's golden rabbit first, then the nearest secret you can already reach, then the nearest one of
    any kind.
  - Gossip only happens when STORY's `is_free_exploration()` is true.
- **Scenic overlooks.** There are four: Liberty Bridge, the Honor Tower deck, the Paris Mountain fire tower and the
  Falls Tower roof.
  - Press "F: take in the view" for a slow 16 s, 360° camera pan.
  - Every secret the view sweeps over (within 1.2 to 14 km) is revealed on the map, with a toast saying how far away
    it is.
  - Jump, Use or Back skips the pan.
- **Golden rabbit of the day.** Each real calendar day it hides at one of 10 park spots.
  - It pays 75 Rabbit Bucks, plus 15 per day of streak (up to +75).
  - Gossip tells you where it is.
- **Race the Swamp Rabbit.** A brown rabbit sits on the trail between Hampton Station and the Swamp Rabbit Cafe.
  - Press F to race it 422 m up the trail to a gold ring. It runs at 7.4 m/s.
  - You can beat it on foot with a good sprint, and easily on a bike.
  - The first win pays 300, later wins pay 40, and your best time is saved.
- **Mice on Main.** Finishing the existing nine-mice hunt now pays a one-time 300 Rabbit Bucks prize with a
  "Goodnight, mice" card. The hunt is inspired by *Goodnight Moon*, as lore.json says.
- **Progression opens the map.** The hidden spots are graded:
  - walk or swim: 3 spots
  - 1 to 4 hops: 3 spots
  - 5 to 8 hops: 4 spots
  - 11 to 12 hops: 2 spots
  - jetpack: 3 spots
  - elevator: 1 spot

## Every secret location (for Bennett)

`pos` is the standing surface in world metres (x, y, z). Each one was probed against the live colliders and then
checked by standing a rider on it.

### Ears (5 hidden; plus 6 from story and 3 from the shop = 14)

| id | where | pos | how to get there |
|---|---|---|---|
| ear_liberty_rocks | A boulder (rock_14) in the Reedy just below Liberty Bridge, at the foot of the falls | 17.5, -9.92, 80.5 | swim or wade, then one jump |
| ear_paris_summit | Among the old fire tower's stone footings on Paris Mountain | 703.6, ground, -11140.6 | walk (a long climb) |
| ear_tr_depot | Roof of the trailside depot at Travelers Rest | -3867.5, 62.18, -12121.5 | 3 hops (3.5 m) |
| ear_cafe_roof | Roof of the Swamp Rabbit Cafe and Grocery | -1886, 15.83, -2703 | 5 hops (4.9 m) |
| ear_green_monster | Top of Fluor Field's Green Monster (the 30 ft left-field wall copied from Fenway) | -655, 30.86, 281 | 8 hops (8.1 m from the outfield) |

### Golden caches (11 new) and the existing tunnel stash

| id | where | pos | how to get there | pays |
|---|---|---|---|---|
| cache_falls_tower | Falls Tower roof | 51, 76.68, -87 | jetpack | 500 |
| cache_huguenot_roof | Upper roof of the 1882 Huguenot Mill (Peace Center) | -125, 17.24, -277 | 6 hops from the lower roof | 300 |
| cache_peace_lobby | Peace Center lobby roof | -80, 18.65, -230 | 8 hops | 300 |
| cache_hampton_roof | Hampton Station warehouse roof | -1356, 19.53, -2289 | 4 hops | 250 |
| cache_kids_museum | Children's Museum of the Upstate roof | 53, 35.12, -1152 | 11 hops | 400 |
| cache_library | Hughes Main Library long wing | -88, 35.24, -1257 | 12 hops | 400 |
| cache_honor_deck | Honor Tower deck, Unity Park | -1130.5, 37.89, -607 | the elevator | 200 |
| cache_bell_tower | Top of the Furman Bell Tower | -3545.3, 49.79, -9159 | jetpack | 400 |
| cache_mjudson_roof | Rooftop above M. Judson Booksellers, Main St | 66, 34.2, -364 | jetpack | 400 |
| cache_playscape | Top of the tall Unity Park playground climber | -1078, 9.58, -775 | 1 hop | 150 |
| cache_falls_rock | Second boulder (rock_13) just below Liberty Bridge | 24, -9.81, 79.5 | swim | 250 |
| springer_tunnel (existing, main.gd) | Inside the Springer Street tunnel | landmark | walk | 250 |

### Overlooks, daily spots, race and shop

- **Overlooks:**
  - Liberty Bridge deck (6, deck, 96)
  - Honor Tower deck (-1130.5, 37.89, -607)
  - Paris Mountain fire tower (703.6, ground, -11140.6)
  - Falls Tower roof (51, 76.68, -87)
- **Golden rabbit of the day spots:**
  - Falls Park (-56, 112)
  - Unity Park (-1056, -710)
  - Cleveland Park (724, 519)
  - Hampton Station (-1322, -2208)
  - Heritage Green (-62, -1225)
  - Trailblazer Park (-3866, -12095)
  - Furman Lake (-3541.7, -9138.7)
  - Rusty the Rabbit (-1296, -950)
  - Fluor Field approach (-596, 248)
  - Main Street (146, -486)
- **Race start:** the Swamp Rabbit Trail at (-1552.7, -2281.6), 422 m north-west along the trail.
- **The Ear Keeper's Cart:** (20.5, ground, -663) on the sidewalk outside Reedy Rides. It is 11.7 m from the store
  door, so the two F prompts never overlap.

All the text is in `game/explore/secrets.json`: names, hints and gossip lines. The real-place facts used are the Swamp
Rabbit railroad name, Fluor Field's Green Monster copied from Fenway, the 1882 Huguenot Mill, M. Judson Booksellers,
and Mice on Main and *Goodnight Moon*.

## Files

- **New:**
  - `game/explore/secrets.gd`: the group "secrets" node. It covers gossip, overlooks, the daily rabbit, the cart, the
    Mice prize, the Falls Tower roof collider and the save state.
  - `game/explore/rabbit_ears.gd`: the group "rabbit_ears" node.
  - `game/explore/race.gd`
  - `game/explore/glint.gd`: shared primitive looks.
  - `game/explore/glint.gdshader`: a billboard star that keeps a readable size at distance.
  - `game/explore/beam.gdshader`: a soft light shaft.
  - `game/explore/secrets.json`
  - `tools/check_b35_explore.gd`
  - `tools/probe_b35_secrets.gd`: a collider surface probe used to place everything.
  - `tools/capture_b35_explore.gd`: Mac stills.
- **`game/player/player.gd`:**
  - `air_hops_max`, `air_hops_used`, `HOP_DECAY`
  - the `air_hopped` / `hops_refreshed` signals
  - the static `hop_height()` / `reach_height()`
  - the midair hop branch in `_drive`, which replays the jump clip on each hop
  - I did not touch the wave-animation functions.
- **`game/interact/glide.gd`:** a midair Jump is an ear hop while any are left. The glide launch takes Jump only on
  the ground or once the hops are used up. A jump from the ground still launches at the Honor Tower, Liberty mast and
  Paris summit, and G while falling still works.
- **`game/interact/minigames.gd`:** when an activity completes, it calls `call_group("secrets", "activity_complete",
  id)`.
- **`game/content/rabbit_tokens.gd`:** extended rather than copied.
  - It now also loads `secrets.json` "caches", which have explicit standing points, their own value and their own save
    key `save.rabbit_caches`.
  - Caches can be claimed from a jetpack. The 12 tokens keep their jetpack rule, their radar, their count and their
    200 Rabbit Bucks.
  - Caches use a fatter gold coin with a twinkle, plus a light shaft once revealed.
- **`game/main.gd`:** one additive line in `_start()` before `_hud()`:
  `add_child(load("res://explore/secrets.gd").new())`. It goes before the HUD so the explore prompt is added to
  `main.hud_prompt` in the same frame.

**Falls Tower note (for WORLD):**
- The Falls Tower hero glb had **no collider**. Its slug is skipped in the downtown fill because it lies in the falls
  district.
- `secrets.gd` builds a ConcavePolygon from `falls_tower.glb`'s own triangles at (51.057, 2.922, -87.309) while the
  rider is within 300 m.
- If WORLD adds a real collider later, mine coincides with it and does no harm. It is named
  `b35_falls_tower_collision`.

## Save

- `save.rabbit_ears`: an array of source ids: quest ids, `ear_*`, `shop_1..3`.
- `save.rabbit_caches`: an array of cache ids.
- `save.secrets`: `{revealed: [ids], overlooks: [ids], daily: {date, found}, streak, daily_total, race: {wins, best},
  mice}`.
- All of it goes through `main.set_save` on the host or offline, the same path the journal uses.

## Hooks for UI and STORY

- **STORY:** `get_tree().call_group("rabbit_ears", "grant", quest_id)`.
  - It is idempotent, and it caps at 14 total.
  - It shows the toast itself.
- **UI, buying in Reedy Rides** (optional; the cart already sells): `get_tree().call_group("rabbit_ears", "buy")`, or
  for a result:
  `var e = get_tree().get_first_node_in_group("rabbit_ears"); e.next_price()` (-1 when sold out), then `e.buy() -> bool`.
- **UI, map** (`map_screen.gd`): `get_first_node_in_group("secrets").map_markers()` returns
  `[{pos: Vector3, kind, label, id}]`.
  - `kind` is one of `secret_ear | secret_cache | secret_legacy | secret_daily | race | shop`.
  - `label` is a "? Place" string for secrets, so draw the "?" glyph for `kind.begins_with("secret_")`.
- **UI, collection** (`collection_screen.gd`):
  - `secrets.neighborhood_progress()` returns `{name: [found, total]}`.
  - `secrets.collection()` returns rows of `{id, kind, name, place, neighborhood, needs, hint, found, revealed, value}`.
    The name and hint read "???" until the secret is revealed.
  - `ears.entries()` returns 14 rows of `{id, source story|hidden|shop, name, place, hint, found, price}`.
  - `secrets.extras()` returns `{ears, ears_total, max_hops, overlooks, overlooks_total, daily_streak, daily_total,
    race_wins, race_best_s, mice_prize}`.

## Verification

- **Main headless check:** `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s
  res://../tools/check_b35_explore.gd`. Add `-- --late` to skip the hop and per-pickup section.
  - Hops: 0 ears gives a single jump (0 midair hops, apex 1.28 m). 3 ears give 3 hops. 14 ears give 14 midair hops
    (15 chained) with an apex of 12.2 m. Landing refreshes them.
  - The shop sells at 300/600/900 and refuses a 4th.
  - Grants are idempotent and cap at 14.
  - The ears are in the save file.
  - **Every** ear and cache, plus the tunnel stash:
    - It sits on a real collider within 0.45 m (rock_14, rock_13, the depot roof, the Cafe `building`, Fluor's
      `field_barrier`, my tower collider, the Huguenot roof, `lobby`, `hall_1`, the museum `building`, `main_wing`,
      `observation_deck`, the bell-tower body, the M. Judson hull, `playscape`, the tunnel `structure`).
    - A standing capsule placed there overlaps nothing.
    - A rider set on it stays there and **collects it**.
    - The rise from the nearest lower surface fits `reach_height(N) + 1.75` m for each `hops:N`.
  - All 4 overlooks, all 10 daily spots (dry and clear) and the cart: on real ground.
  - `neighborhood_progress` covers all 17. `collection` has 17 rows and the ear list has 14.
  - Gossip picks the daily rabbit first, then the nearest reachable secret.
  - The Liberty Bridge pan takes the map markers from 3 to 11.
  - The daily rabbit pays 75 with a streak of 1.
  - The race: the path is 422 m. Standing still loses, and reaching the ring pays 300.
  - The Mice prize is paid once.
  - A glide still launches from the Honor Tower deck with 14 ears.
  - The secrets state persists.
- **Regression:** `tools/check_rabbit_tokens.gd` passes with 0 FAIL (the 12 tokens, 2400 total, the radar).
- **Mac stills** were taken on the M1 with Metal using `tools/capture_b35_explore.gd`. They are copied to
  `build/b35-explore/` (and are also on the Mac at `~/srs-b35-explore/`):
  - `01_ears_front`, `02_ears_side`: the ears on the rider's head, all 14 beads lit.
  - `03_ears_five_spent`: the five top beads dim.
  - `04_ear_pickup_under_liberty_bridge`: the gold ear on rock_14 and the gold cache on rock_13 below the falls. The
    "Take in the view from Liberty Bridge" prompt pill is visible.
  - `05_ear_glint_cafe_roof_dusk`: the light shaft over the Cafe roof ear, from about 65 m at dusk.
  - `06_falls_tower_rooftop_cache`, `07_…from_above`: the cache on the Falls Tower roof, a jetpack rider standing on
    the new collider, and the overlook prompt.
  - `08_ear_keeper_cart`
  - `09_golden_rabbit_of_the_day`
  - `10_race_rabbit`
  - The HUD shows in the stills because main.gd re-shows it every frame. It also shows that the prompt integration
    works.

## Open issues and notes

- Co-op: the ears and secrets state follow the journal's pattern, so the host's save is authoritative for the host.
  A co-op client keeps its own ears in its local save, and other peers do not see them on the client's head (the
  ears are only drawn on the local rider).
- The prompts share F. The explore prompt is added only when main.gd's prompt line has no F prompt that frame.
  - In free play, the lore card prompt (events/lore.gd) runs on its own. Pressing F at the Liberty Bridge overlook
    can therefore also open the Liberty Bridge lore card. This is harmless, but UI or STORY may want lore to skip
    when `secrets.prompt != ""`.
  - The Ear Keeper's Cart is 11.7 m from the Reedy Rides door, so the store's 5 m F prompt never overlaps it.
- The distance glint is subtle. From far away, the light shaft is what you see.
- Paris Mountain's ear is at ground level among the footings. It is hard because of the distance, not the height.
