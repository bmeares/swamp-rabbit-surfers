# Swamp Rabbit Surfers

Open-world, low-poly Greenville, SC built from OpenStreetMap: walk, bike, ebike, skate or pedal a trishaw
along the Swamp Rabbit Trail, earn Rabbit Bucks in mini-games at real landmarks, multiplayer over ENet.

## Open it

1. Install Godot 4.7.2 (standard build, not .NET).
2. Godot Project Manager -> Import -> pick `game/project.godot`. The first import of `game/assets/models/` takes a minute.
3. Press F5 (main scene `main.tscn`): the title screen offers Continue, New Game, Co-op (Host / Join), Wardrobe, Settings, Quit.
4. Export: Project -> Export has Linux, Windows, macOS, Android and iOS presets (`game/export_presets.cfg`: all resources
   plus `*.json,*.bin` for `game/data` and the `game/assets/v2` catalogs; Terrain3D libraries exist for every preset's
   platform, Android arm64 only). Install the 4.7.2 export templates from the editor first (none on the dev box, so
   `tools/check_presets.gd` validates the presets statically); Android also needs the SDK/JDK, iOS a Mac and the
   App Store team id (`application/app_store_team_id`, empty in the preset).

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Pedal / brake | W / S or Up / Down | left stick up/down, RT / LT | left joystick |
| Steer | A / D or Left / Right | left stick left/right | left joystick |
| Sprint (walk, stamina bar) / jump (wheels: bunny hop; jetpack: hold to thrust) | Shift / Space | L3 / A | Sprint / Jump buttons |
| Pause menu: time of day (slider, sunrise / noon / sunset / midnight, freeze), season, wardrobe, quality, controls, quit to title | Esc | Start | - |
| Map: click anywhere or search a landmark to fast travel (not during mini-games) | M | Back | Map button |
| Plane at the KGMU apron: F to get in/out; throttle W/S, pitch Up/Down, roll A/D, yaw Q/E, gear G | | RT/LT, right stick, left stick, LB/RB, B | |
| Talk to an NPC, restaurant menu, board / leave a bus, rent a BCycle, hammock (F at two trees 3-6 m apart or a hammock spot) | F | X / Square | Use button |
| Quest log (J) / photo mode (P: HUD off, orbit with A/D, W/S zoom; P again saves to user://photos/) | J / P | D-pad up / R3 | - |
| Debug: advance the clock one hour (default 18:30, or `-- --hour=H`) | F2 | - | - |
| Switch wheels (owned only; all in debug builds; `jetpack` once in save.owned) | Tab | Y / Triangle | Mode button |
| Use: statue photo, trishaw passenger, fast travel at a trail sign or landmark | F | X / Square | Use button |
| Focus the cafe shop (then A / click to buy); the shop also holds the wardrobe (Wear: casual / cycling / furman) | E | A / Cross | tap a shop button |
| Title screen (live view from the Liberty Bridge): Continue, New Game, Co-op (Host / Join by code), Wardrobe, Settings (season, quality, volume), Quit; the clock, season and outfit are saved in save.json. A game day is 20 real minutes (first launch: fall, 6:30 pm) | - | - | - |
| Call a Greenville Bike Taxi (phone menu: pick a destination, F to board when it pulls up; also the map's "Call a Bike Taxi" button) | C | D-pad down | map button |
| Co-op: type a chat line (Enter sends) / quick phrases | T / 1-5 | - | - |
| Bicycle bell / paraglider (while falling more than 6 m) / Three Parks Loop route line | B / G / R | - | - |
| Debug free-fly camera (debug builds) | F1, then WASD, Q/E down/up, Shift fast, right-drag look | - | - |

## Playtest guide (GPU desktop, High quality)

Look at these in order; each is about a minute.

1. **Title vista.** The title screen is the live world from the Liberty Bridge deck toward the falls at 6:30 pm in fall, drifting slowly. Check the sky, fog warmth, the falls water and the gardens.
2. **Falls Park from the bridge.** New Game, press M, click the bridge, walk the deck and look down the cascade and at the banks where the park meets the terrain.
3. **Main St at dusk.** Map to Main St, walk north past the storefronts and crepe myrtles as the sun drops: lamp heads, pool lights and windows switch on around sun elevation +2 deg.
4. **Night at Unity Park.** Esc -> Midnight preset (or rest in a hammock): stars, Milky Way, moon disk and cool moonlight, lamps on the trail. By day: the Auro and Spinks bridges, the splash pad jets, the playground slides, and F at the Honor Tower base for the elevator (map pin "Honor Tower (top)").
5. **Each season.** Esc -> Season: spring, summer, fall (red maples, bronze oaks, leaf litter on the trail shoulders), winter (bare-ish deciduous crowns, dry grass, low sun).
6. **A flight from KGMU.** Map to the Downtown Airport, F at a parked plane, throttle W, rotate with Down arrow near 30 m/s, land on the runway (or any grass) under 3 m/s sink with the gear down.
7. **A bus ride.** Wait at a Greenlink stop (colored signs), F when the bus stops, F again to get off at the next stop.

Also worth a look: talk to residents (F), the quest log (J), a Cafe meal, a hammock between two trees, photo mode (P), a museum visit (F at the entrance, 25 bucks a day), the library book return (10 bucks a day), Fluor Field at night from the Main St gate pin, and the KGMU hangars (a spare plane waits in one).

**Living city, water, air, the calendar and friends (about ten minutes).** *Crowds:* ride the trail from Unity Park toward Falls Park on a weekend morning or at golden hour (Esc -> time): walkers, joggers, skaters, dog walkers, strollers and trishaws share the trail, cyclists ring and call "On your left!", everyone files through the bollard gates at road crossings and waits at the curb; downtown has sidewalk pedestrians, patio diners and the free Greenlink trolley (F at a stop), and C (D-pad down) or the map's "Call a Bike Taxi" button brings a pedicab (you ride seated on its bench). At night the trail empties. *Trail features:* the SRT truss bridges over the Reedy and its creeks, the trailhead kiosks (F opens the map zoomed on "You are here"), the adaptive sports pavilion by the Roger C. Peace center with three spare trishaws in its bays, and the flat-lintel Springer St tunnel under South Church St's grassy road embankment, on a trail spur from the SRT at Church St (lit inside, a stash in the middle; walkers use it too). *Swimming:* walk into the Falls Park lower pool, a Reedy reach, Furman Lake or Lake Placid: strokes, a stamina bar, climb out at a bank; the current pushes you back from the lip of the falls. *Gliding:* jump from the Honor Tower deck, the Liberty Bridge mast base or the Paris Mountain summit (or press G falling more than 6 m) and soar over downtown: A/D bank, W dives, S brakes, thermals over parks lift you. *Events:* the calendar runs on real dates: Tuesday-Sunday evenings April-September are Greenville Drive game nights at Fluor Field (Fly Ball, fireworks from the Liberty Bridge on Fridays), Saturday mornings May-October close Main St for the Saturday Market, then Artisphere (May), Jazz Fest (June), Fall for Greenville (October), Ice on Main, the Christmas parade and the Liberty Bridge lights (December); each pays for showing up and has its own small activities. *Weather:* rain darkens and glosses the roads, fog rolls in on some mornings, winter can bring a light snow dusting on trees and grass. *Co-op:* title -> Co-op -> Host co-op (up to 8 riders) shows a six-letter join code; a friend types it (or your IP) and Joins. Time, season, weather, crowds and events are the host's; T types a chat line, 1-5 send quick phrases, F next to a friend's trishaw hops into its passenger seat, and quick phrase 3 starts a race; a Unity Park trishaw ride's passenger sits on the driver's trishaw for everyone.

## Known gaps (playtest round N)

- Never seen on a GPU: everything above is verified headless only (tools/check_all.sh); light levels, fog, snow tint strength, the tunnel's interior lighting and the new Springer St embankment (procedural grass berm, concrete headwall strips and wing walls) need a desktop look.
- Springer St tunnel: the trail spur to it is synthetic (no OSM/BWG way goes through): 409 m from the SRT's end at South Church St along the road's south side, through the tunnel and 14 m out of the north portal (a dead end there). The tunnel sits square under both Church St carriageways, re-centred about 23 m from its approximate OSM point, its floor tilted 3 deg from portal to portal; OSM's two short Springer Street ways (the underpass) are out of the road net, so no cars use it.
- Trail gates: the Codex gate is one mesh, so it is split into two halves set 0.222 m further apart (1.6 m collider passage; the posts' visual gap is 1.52 m against the 1.4 m trishaw). A wider Codex gate would still read better than the gap between halves.
- Triangle budget: High foliage switches LOD1 -> impostor at 190 m (was 220 m) to bring the Liberty Bridge estimate under 4M; the first 150 m are unchanged. Check the 190 m impostor line on the GPU.
- Exports: no export templates on the dev box, so no preset has been exported; `tools/check_presets.gd` validates them statically.

## Known gaps awaiting assets (corrected 2026-09-25: lamp posts, night sky, seasonal foliage and emissive maps were already delivered and are in the game)

- Neighborhood kit still missing for some profile types: townhouse_row / mixed_use / storefront use v2 storefront_2f modules, brick_ranch_stone / contemporary map to ranch, churches are labeled steeple boxes (placed on OSM church footprints or the largest corner lots), entry signs and pocket-park signs are labeled posts until `neighborhood_sign` / `park_sign` (+ names atlases) land. Fences, porch swings, mailboxes, planters and the school_1920s are not placed yet.
- Downtown and Paris Mountain have no neighborhood polygon in the data: a 700 m disc around Main Street and the state park polygon stand in (approx).
- NPC `neighborhood:` homes like east_side / northern_county resolve by name or a small alias table; unmatched ones stay off the map.
- Remaining landmarks: Hyatt Regency and Sirrine Stadium delivered by Codex (2026-09-25, awaiting in-game stills); Hampton Station in revision; Furman bell tower, Paris Mountain tower ruin, Travelers Rest depot, Zoo gate, Vardry McBee and Mice on Main assigned to Blender agents. Main St, Cultural Corridor and the mills' own buildings still use kit modules or v1 models.
- Triangle budget (check_world estimate from the Liberty Bridge deck, round N): High 3.92M, under the 4M target (foliage 1.89M per MultiMesh cell, was 2.20M, with LOD1 -> impostor at 190 m; the rest 2.03M with importer LODs, 2.76M at LOD0); Low/mobile foliage 0.37M. check_world now fails above 4M combined. Mid-century/townhouse LOD1s (Codex) would buy more headroom.
- Food truck vendors, menus and Saturday Market stalls are fictional.
- Unity Park playground and splash pad positions are approximate (no OSM playground in the cache: park centroid, splash pad 40 m east).

## Mini-games (server awards the Rabbit Bucks)

- Unity Park trail time trial (3 checkpoints), Springer St tunnel secret stash, bronze statue photo hunt downtown.
- Swamp Rabbit Cafe: shop at the counter (bike 500, ebike 2000, skates 300, trishaw 800); deliveries start at the door.
- Fluor Field Fly Ball: ride into the outfield, catch 5 fly balls. Trishaw rides from the Roger C. Peace center.

## Multiplayer

- Dedicated server (headless, port 7777): `godot --headless --path game -- --server`
- Host and play: start screen -> Host. Others: start screen -> type the host IP -> Join. Open UDP 7777 on the host.
- Clients own their rider position; the server owns bucks and mini-game results. Saves are local (`user://save.json`).

## Audio

Effects and ambience are synthesized in-repo; the music is played offline on real CC0 sampled instruments
(nylon guitar, upright piano, ukulele, glockenspiel, organ/bowed-vibes pad: `tools/audio/sampler.py`, sources in
docs/ATTRIBUTION.md, fetched by `tools/audio/fetch_samples.sh`). `tools/audio/render_all.sh` runs `tools/audio/synth.py`
(seeded numpy synthesis -> 59 OGG files in `game/assets/v2/audio/`, 48 kHz, beds stereo, point sources mono,
peaks -3 dBFS, ~2 min) and `tools/audio/check_audio.py` (existence, duration, peak, seamless loop table).
`python3 tools/audio/synth.py birds_dawn` re-renders one sound.

- Autoload `Audio` (`game/audio/audio.gd`), buses from `game/audio/default_bus_layout.tres`: Master > Ambience,
  SFX, Vehicle, UI, Music (empty until a music direction is chosen), plus Tunnel (reverb): SFX and Vehicle
  send to it inside the Springer St tunnel and under bridge decks.
- Ambience crossfades (~4 s) by time and season: dawn 05:30-08:00 birds; day birds + light wind; dusk
  cicadas (summer), leaves (fall); night crickets, spring peepers (spring). By place: the Reedy falls (near/far
  by distance), river reaches, the downtown city hum (day/night), wind above 450 m on Paris Mountain. Point
  sources at the Unity Park playground and splash pad, the splash pad jets, the Saturday Market, the Greenlink
  buses (engine, doors), and church bells at 12:00 from the nearest churches and bell towers.
- Rider: pedal/chain pitched by cadence, freehub clicks when coasting, tires by surface (boards on bridges
  and decks, brick on Main St, mulch/grass off-road, else asphalt), breathing that goes hard when sprinting or
  low on stamina, footsteps by surface, jetpack thrust, propeller pitched by throttle, touchdown thump.
  **B** rings the bicycle bell. Events: coins, quest complete, new find, photo shutter, hammock creak, UI clicks;
  code can call `Audio.play_event("coin_pickup")` (optionally with a Vector3 position). Also
  `fireworks_burst` (3 variants, positional, heard to 3 km), `thunder_distant` (3 variants), and a Fluor Field
  crowd bed (murmur, cheers, organ) near the ballpark on spring/summer evenings 18:30-22:30 (`Audio.ballgames`).
- Music (`game/audio/music.gd`, the Audio child "Music"): a generative ambient score, warm acoustic, from
  `tools/audio/music_synth.py` (36 fragments of 8 or 16 bars at 72-96 bpm in D, G and A minor, plus brushes
  and a music-box motif; `game/assets/v2/audio/music/manifest.json`). One phrase, then 20-90 s of silence;
  mood by place and time (downtown mood only inside the downtown outline, or at a festival on Main St:
  fuller, with piano; trail, parks, water, mountain: fingerpicked guitar + pad, rebalanced at 18:00-21:30 to pad +2 dB /
  plucks -2 dB via pad and pluck stems, glockenspiel / ukulele accents stem at 05:30-08:30; night: quiet pads and sparse piano), key by season (spring D, summer/fall G, winter and Paris Mountain A minor), 4 s
  crossfades. Ducks under dialogue and fanfares, swells at the title and after a park discovery, silent in a
  hammock. `Audio.music.festival = true` brightens it (D, brushes); `Audio.music.december = true` plays
  the music box.
- Volume sliders (Settings / pause menu): Master, Ambience, Effects, Vehicles, Music, Interface, saved as
  `vol_master`, `vol_ambience`, `vol_sfx`, `vol_vehicle`, `vol_music`, `vol_ui` (0..1) in `user://settings.json`.

## Checks

`tools/check_all.sh` runs every headless check in order and stops at the first failure (about 45 minutes here):
OSM conversion, content data, project load, export presets (static), environment, terrain, asset hash lock + import,
world build (layers, trail features, the Springer embankment, triangle budget, memory budget on High and, with
`-- --mobile`, on the mobile tier; docs/CHECKPOINT-memory.md), player, movement, rider, economy + mini-games,
Fly Ball, map, activities, UI (every title and pause item), wildlife, the first five minutes (a fresh save through glide,
swim, a game night, a Bike Taxi ride, the Cafe, a hammock and a co-op host + join with a second process), audio,
interactivity, events, co-op (server + client, listen host + two clients, the trishaw ride passenger), weather, crowds.
Each check can also run alone; its header comment has the command. The suite gives itself a fresh user data dir
(`XDG_DATA_HOME`, or `SRS_DATA_HOME` to choose one) so concurrent runs never share `user://save.json`.

## Regenerate the world

`python3 tools/osm/osm_to_world.py` (v2 default `--scale-1to1`; `--v1` for the old corridor map) rebuilds
`game/data/world.json` (everything but the footprints) + `game/data/buildings.json` (one footprint per line) +
`game/data/heightmap_4m.{bin,json}` (from `data/elevation/`), writes
`data/geo/restaurants.geojson`, and fills landmark x/z/headings in
`game/data/landmarks.json`. It uses `tools/osm/cache/overpass.json` if present; delete that file to refetch
from Overpass. Map projection and trail compression are explained in `tools/osm/README.md`. A hand-set
`heading_deg` (non-zero, no `heading_auto`) in landmarks.json is kept on rerun.

## Repo layout and ownership

| Path | What | Owner |
|---|---|---|
| `game/` | Godot project: `main.gd`, `player/`, `world/world_builder.gd`, `data/` | implementer (Claude) |
| `game/assets/models/` | exported .glb assets | Codex |
| `blender/` | .blend sources, `asset_manifest.json`, `PALETTE.md` | Codex |
| `tools/` | OSM pipeline and headless checks | implementer (Claude) |
| `docs/` | `DESIGN.md` (decisions), `ASSET_SPEC.md` (Blender -> Godot contract) | coordinator (Fable) with Bennett |

Agents coordinate through `.claude/mailbox/game-v1/`.
