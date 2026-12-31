# Swamp Rabbit Surfers

Explore Greenville, South Carolina, by bike. Follow the story, wander the greenway, or invite friends for Party Mode. [Ride with Mary, try the outdoor music garden, and save a postcard](docs/sunday-rides.md).

[Download the game](https://swamprabbitsurfers.com/) for Windows, macOS, Linux, Steam Deck or Android.
Production hosting and publishing instructions are in [deploy/README.md](deploy/README.md).

## Steam Deck and Linux

1. On Deck, press **Steam → Power → Switch to Desktop**. Sign in to Steam once.
2. In Dolphin, right-click the download with the left trigger and choose **Extract → Extract Here**.
   Move the entire `SwampRabbitSurfers` folder to a permanent home, such as `Home/Games`.
3. Inside that folder, double-click the **Install Swamp Rabbit Surfers** icon. KDE may hide the
   `.desktop` ending. If you see a rename box, press Escape and double-click the picture above the name.
   Choose **Execute** or **Continue** if prompted and you trust the download.
4. Choose **Add to Steam**. If prompted, save open games, choose **Steam → Exit**, wait for Steam
   to close and select **Try Again**. Setup adds the native shortcut and artwork for each local Steam profile.
5. Choose **Return to Gaming Mode → Library → Non-Steam → Swamp Rabbit Surfers**, or reopen Steam on Linux.
   Stay online for the first game download. Leave Proton off.

Keep the folder in place. If you move it, run the installer again. Automatic setup needs Python 3,
`pgrep`, and KDialog or Zenity. For older downloads or manual setup, use **Steam → Games → Add a
Non-Steam Game → Browse**, choose **All Files** and select `launch.sh`. The shortcut may be named
`launch.sh`. For artwork and backups, see `Steam/README.txt` or exit Steam and run
`bash Steam/add-to-steam.sh` from the game folder.

## Open it

1. Install Godot 4.8 stable (standard build, not .NET).
2. Godot Project Manager -> Import -> pick `game/project.godot`. The first import of `game/assets/models/` takes a minute.
3. Press F5 (main scene `main.tscn`). Choose Play and then Story Mode, Free Play, Party Mode, or [Sunday Rides](docs/sunday-rides.md) on desktop. Game Slots shows all saves.
4. Export: Project -> Export has Linux, Windows, macOS, Android and iOS presets (`game/export_presets.cfg`: all resources
   plus `*.json,*.bin` for `game/data` and the `game/assets/v2` catalogs; Terrain3D libraries exist for every preset's
   platform, Android arm64 only). Install the 4.8 stable export templates first. The published Linux, Windows,
   macOS and Android builds use the [patched Terrain3D bindings](tools/native/README.md); iOS is not validated for 4.8.
   Android also needs the SDK/JDK, iOS a Mac and the
   App Store team id (`application/app_store_team_id`, empty in the preset).

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Pedal or brake | W or S | Left stick forward or back, LT to brake | Left joystick |
| Steer | A or D | Left stick left or right | Left joystick |
| Sprint or hop | Shift or Space | RT to sprint, A to hop | Sprint or Jump |
| Trick while riding | K | R3 | Trick |
| Talk, use, board or sit | F | X | Use |
| Walk where you point | W A S D | Left stick; R3 brings the view behind you | Left joystick |
| Get off the ride, or back onto the last one | tap Tab | tap Y | tap Wheels |
| Choose a ride from the list | hold Tab | hold Y | hold Wheels |
| Switch first and third person | V | D-pad left | View |
| Pause, Scrapbook, wardrobe and settings | Esc | Start | Pause |
| Open the map | M | LB | Map |
| Open camera and save a postcard | P then Enter | RB then RT | Camera then Save |
| Actions | B | D-pad right | Actions |
| Show current mission | J | D-pad up | Mission card |
| Call a Bike Taxi | C | D-pad down | Bike Taxi |
| Rest in a hammock | H | D-pad right | Actions |
| Use an equipped item | G | B | Item |
| Advance the clock one hour in debug builds | F2 | | |
| Co-op chat or quick phrases | T or 1–5 | | |
| Debug free-fly camera (debug builds) | F1, then WASD, Q/E down/up, Shift fast, right-drag look | - | - |

## Playtest guide (GPU desktop, High quality)

Look at these in order; each is about a minute.

1. **Title vista.** The title screen is a still picture taken in the game: a rider by the Reedy, the falls under the curve of the Liberty Bridge and the Falls Tower behind them. Under Play it changes with the ride you select.
2. **Falls Park from the bridge.** Play → Free Play, press M, double-click the Liberty Bridge, walk the deck and look down the cascade and at the banks where the park meets the terrain.
3. **Main St at dusk.** Map to Main St, walk north past the storefronts and crepe myrtles as the sun drops: lamp heads, pool lights and windows switch on around sun elevation +2 deg.
4. **Night at Unity Park.** Pause → Settings → World → Midnight (or rest in a hammock): stars, Milky Way, moon disk and cool moonlight, lamps on the trail. By day: the Auro and Spinks bridges, the splash pad jets, the playground slides, and F at the Honor Tower base for the elevator (map pin "Honor Tower (top)").
5. **Each season.** Choose a season in Pause → Settings → World. Try spring, summer, fall (red maples, bronze oaks, leaf litter on the trail shoulders) and winter (branching deciduous trees, dry grass, low sun).
6. **A flight from KGMU.** Map to the Downtown Airport, F at a parked plane, throttle W, rotate with Down arrow near 30 m/s, land on the runway (or any grass) under 3 m/s sink with the gear down.
7. **A bus ride.** Wait at a Greenlink stop (colored signs), F when the bus stops, F again to get off at the next stop.

Also worth a look: talk to residents (F), the quest log (J), a Cafe meal, a hammock between two trees, photo mode (P), a museum visit (F at the entrance, 25 bucks a day), the library book return (10 bucks a day), Fluor Field at night from the Main St gate pin, and the KGMU hangars (a spare plane waits in one).

**Small rewards for looking (about five minutes).** *Photo mode:* press P on the Liberty Bridge at golden hour: the falls and the crowd slow to a stop, the HUD goes; orbit, zoom to 70 mm, try Warm film and Dusk (V), turn on the thirds grid (H) and press Enter: the frame, the Fraunces caption ("Liberty Bridge", the date, season and time) and the postmark print into the PNG for one frame (user://postcards/). *Sit and watch:* F on a Falls Park bench and let go of the keys: after 3 s the camera sits low over your shoulder, the sun runs down at 60x, shadows swing, the lamps and windows come on, the music and ambience dip, "Sitting at Falls Park, 6:42 pm" in the corner; touch any key to get up. *Journal:* stand by the Reedy and watch a mallard, a heron or a squirrel for a moment (1.5 s, within 8 m; deer, foxes, herons and turtles count from farther away): "New in your journal" and a stamp in Pause -> Scrapbook -> Journal -> Wildlife (among them dusk swamp rabbits above the banks, sliders basking on logs, white-tailed deer grazing the forest edges on Paris Mountain and the upper trail at dawn and dusk, and a red fox on the trail edges at night). *Hidden spots:* the Leap of Faith Overlook in Cancer Survivors Park, the Reedy at the Wyche Pavilion, the Furman Lake peninsula, the Paris Mountain summit, the top of Honor Tower, the Springer St tunnel floor, the lawn under the Liberty Bridge, the Swamp Rabbit Cafe patio and Linky Stone Park each show a quiet title card once and unlock a postcard frame; the Journal counts them ("Found 3 / 9") and Postcards shows your saved cards.

**Living city, water, air, the calendar and friends (about ten minutes).** *Crowds:* ride the trail from Unity Park toward Falls Park on a weekend morning or at golden hour (Pause -> Settings -> World): walkers, joggers, skaters, dog walkers, strollers and trishaws share the trail, cyclists ring and call "On your left!", everyone files through the bollard gates at road crossings and waits at the curb; downtown has sidewalk pedestrians, patio diners and the free Greenlink trolley (F at a stop), and C (D-pad down) or the map's "Call a Bike Taxi" button brings a pedicab (you ride seated on its bench). At night the trail empties. *Trail features:* the SRT truss bridges over the Reedy and its creeks, the trailhead kiosks (F opens the map zoomed on "You are here"), the adaptive sports pavilion by the Roger C. Peace center with three spare trishaws in its bays, and the flat-lintel Springer St tunnel under South Church St's grassy road embankment, on a trail spur from the SRT at Church St (lit inside, a stash in the middle; walkers use it too). *Swimming:* walk into the Falls Park lower pool, a Reedy reach, Furman Lake or Lake Placid: strokes, a stamina bar, climb out at a bank; the current pushes you back from the lip of the falls. *Gliding:* jump from the Honor Tower deck, the middle of the Liberty Bridge or the Paris Mountain summit (or press G falling more than 6 m) and soar over downtown: A/D bank, W dives, S brakes, and on summer afternoons thermals over the parks lift you. *Events:* the calendar runs on real dates: Tuesday-Sunday evenings April-September are Greenville Drive game nights at Fluor Field (Fly Ball, fireworks from the Liberty Bridge on Fridays), Saturday mornings May-October close Main St for the Saturday Market, then Artisphere (May), Jazz Fest (June), Fall for Greenville (October), Ice on Main, the Christmas parade and the Liberty Bridge lights (December); each pays for showing up and has its own small activities. *Weather:* rain darkens and glosses the roads, fog rolls in on some mornings, winter can bring a light snow dusting on trees and grass. *Co-op:* load your game, then Pause -> Friends -> Invite online friends (up to 8 riders). Share the five-character room code; friends use Play with Friends -> Join a friend online. Party Mode also invites directly from its lobby. Time, season, weather, crowds and events are the host's; T types a chat line, 1-5 send quick phrases, F next to a friend's trishaw hops into its passenger seat, and quick phrase 3 starts a race; a Unity Park trishaw ride's passenger sits on the driver's trishaw for everyone.

## Known gaps

- The Mac app is ad hoc signed and not notarized; the Windows app is unsigned. The Intel Mac build is not tested on a device.
- Party Mode works on one screen with a controller each, and online: in the party's lobby press RB for a room, or type a friend's room code into Play with Friends -> Join a friend online on the title. The Greenville Cup is for one screen only.
- Many homes use neighborhood-specific models fitted to mapped building footprints. Their colors, windows and porches are approximate. Some industrial sites and buildings outside the city still have simple walls and roofs.
- Steep streets can meet the ground abruptly, especially near freeway ramps. On hillside lots, part of a foundation may extend into the slope.
- Springer St tunnel: the trail spur to it is synthetic (no OSM or BWG way goes through). It leaves the Swamp Rabbit Trail at South Church St and ends 14 m past the north portal.
- Food truck vendors, menus, Saturday Market stalls and what people say when they open their front door are fictional.

## Mini-games (server awards the Rabbit Bucks)

- Unity Park trail time trial (3 checkpoints), Springer St tunnel secret stash, bronze statue photo hunt downtown.
- Swamp Rabbit Cafe: shop at the counter (bike 500, ebike 2000, skates 300, trishaw 800); deliveries start at the door.
- Fluor Field Fly Ball: ride into the outfield, catch 5 fly balls. Trishaw rides from the Roger C. Peace center.

## Multiplayer

- Dedicated server (headless, port 7777): `godot --headless --path game -- --server`
- Party Mode: title -> Play -> Party Mode, or `--party` on the command line. Up to twelve players, one controller each; press A in the lobby to join, RB to play online. Six short games (Big Ball, Market Rush, Lily Pad Bump, Fort Fight, After Dark, Duck Derby) and the three races of the Greenville Cup, in [game/games](game/games).
- Online co-op: load a game, then Pause -> Friends -> Invite online friends. The room relay needs no router changes.
- Local network: Pause -> Friends -> Invite on local network; guests use Join a friend online -> Join on local network. Direct IP connections use UDP 7777.
- Clients own their rider position; the server owns bucks and mini-game results. Saves are local (`user://save.json`).

## Audio

The soundscape is meant to be quiet (Bennett, 2026-09-25: "peaceful and nature-focused", Firewatch as the
reference): wind in the leaves is the default bed (about -34 LUFS), water only near the Reedy (30 m) and the falls
(100 m), birds as occasional single calls, a quiet layer of people (muted murmur, the odd laugh or dog bark near
groups; nothing after 22:00), the soft roll and low hum of the nearest cars within 40 m (no horns). **B** (the `bell` action), gamepad X on wheels when nothing is usable, or the touch Bell button rings your bell. The water beds and the default wind are CC0
field recordings (`tools/audio/fetch_field.sh`, credits in docs/ATTRIBUTION.md); the other beds and all effects are
synthesized (`tools/audio/synth.py`, seeded numpy, 48 kHz OGG in `game/assets/v2/audio/`); the music is played
offline on CC0 sampled instruments (`tools/audio/music_synth.py`, `fetch_samples.sh`). Levels come from targets in
`tools/audio/mix.json`: each tool measures its file and writes `gain_db` into `game/assets/v2/audio/manifest.json`,
which audio.gd applies. `tools/audio/render_all.sh` rebuilds everything; `python3 tools/audio/synth.py crickets_night`
re-renders one sound; `tools/audio/check_audio.py` checks loudness, peaks, loop seams, ringing tones and crackle.

**Your own recordings.** Record 1-3 minutes holding the phone still (no talking, no wind on the mic; airplane mode),
copy the file over and run `python3 tools/audio/import_field.py <file> --as <bed>`, then
`godot --headless --path game --import`. It drops the first and last second, trims silence, high-passes rumble,
picks the steadiest 60 s (skipping a passing car or a voice), crossfades it into a seamless loop, normalizes the
loudness, writes the OGG, its manifest entry (so it plays at the mix level) and your credit in docs/ATTRIBUTION.md.
Beds that fit: the falls from the Liberty Bridge or the rocks below it -> `river_falls_near`; the trail at dusk ->
`trail_dusk` (plays at dusk away from downtown); a trolley stop on Main St -> `trolley_stop` (within 40 m of each
stop); downtown at noon -> `city_hum_day`; the river bank -> `river_reach`; a breeze under trees -> `wind_light`.
Several files of the same place (`import_field.py a.m4a b.m4a --as river_falls_near`) are layered for a fuller bed;
`--start 12` picks the window yourself; synth.py and fetch_field.sh never overwrite your recording.

- Autoload `Audio` (`game/audio/audio.gd`), buses from `game/audio/default_bus_layout.tres`: Master (hard limiter
  at -1 dB) > Tunnel (reverb: SFX and Vehicle send to it inside the Springer St tunnel and under bridge decks),
  Ambience > Water (low-pass that closes with distance from the water), SFX, Vehicle, UI, Music.
- Ambience crossfades (~4 s), at most 5 beds at once: wind in the leaves all day (quieter downtown); dusk cicadas
  (summer), dry leaves (fall); night crickets (summer, fall), spring peepers (spring); the falls (plunge pool
  inside 50 m, the far roar to 100 m), the river within 30 m of its banks, a faint downtown air (day/night), wind
  above 450 m on Paris Mountain, light rain. Birds: single calls from the nearest perched birds (wildlife.gd:
  cardinal, blue jay, mockingbird; plus wren, robin, chickadee, titmouse, dove), each every 25-45 s by day and
  20-35 s in the dawn chorus 05:30-07:30, at most 2 birds and 2 calls per 10 s, none at night. People: murmur, laughs,
  talk and dog barks from nearby groups, patios, the market and the Falls Park lawn (People bus, <= -28 LUFS at 5 m). Point sources at
  the Unity Park playground and splash pad, the fountain jets and the Saturday Market (only within earshot);
  Greenlink buses and the trolley roll softly when moving within 80 m (electric: quiet at the stops), the
  trolley rings its bell as it pulls away; one noon peal from the nearest church or bell tower.
- Rider: pedal/chain pitched by cadence, freehub clicks when coasting, tires by surface (boards on bridges
  and decks, brick on Main St, mulch/grass off-road, else asphalt), footsteps by surface, jetpack thrust, propeller
  pitched by throttle, touchdown thump. Sprint and stamina recovery are silent.
  **B** rings the bicycle bell. Events: coins, quest complete, new find, photo shutter, hammock creak, UI clicks;
  code can call `Audio.play_event("coin_pickup")` (optionally with a Vector3 position). Also
  `fireworks_burst` (3 variants, positional, heard to 3 km), `thunder_distant` (3 variants), and a Fluor Field
  crowd bed (murmur, cheers, organ) near the ballpark on spring/summer evenings 18:30-22:30 (`Audio.ballgames`).
- Music (`game/audio/music.gd`, the Audio child "Music"): a generative ambient score, warm acoustic, from
  `tools/audio/music_synth.py` (156 fragments in eight sets (trail, downtown, night, dawn, rain, night city, festival, winter) at 58-84 bpm in D, G and A minor, rotating lead instrument, progression and motif with a no-repeat memory of 12, plus brushes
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

The release gate is `tools/smoke/run_smoke.sh` (21 headless modules, see [docs/TEST-SUITE.md](docs/TEST-SUITE.md));
the older `tools/check_all.sh` has been archived at `tools/archive/check_all.sh`. Individual deep checks run through
`tools/run_check.sh <check>`. Party Mode checks are `tools/party/play_check.sh`, `tools/party/net_check.sh`, and
`tools/check_party_door.gd`. Each run gets its own user data dir (`XDG_DATA_HOME`, or `SRS_DATA_HOME`) so concurrent
runs never share `user://save.json`.

**Frame-time gate (manual, needs the GPU box):** on the M1 Mac Mini, from the repo root, `bash tools/check_perf.sh`
renders every `tools/render_stills.gd` pose on the High tier (the Mobile renderer since the world-content round; Ultra is
Forward+) and fails when any pose measures under 60 fps (DESIGN.md "Art direction" budget); it takes the shared `/tmp/srs-mac.lock`, writes
the stills and `frametimes.json` to `build/perf/<renderer>/` and prints launch-to-title against its 8 s / 12 s targets.
Run it before a release and after any change to world_builder.gd, the shaders, env.gd or the foliage. The headless
suite carries a proxy (check_world's frame proxy: script time per frame of the streamed world with the crowd active,
mean under 4 ms). Tiers and measurements: docs/CHECKPOINT-perf.md, docs/CHECKPOINT-world.md.

**Free Play** opens from Play. Every outfit and vehicle is available, including the plane at KGMU. Use Pause → Scrapbook → Journal for community outings, wildlife, and visits. Select a resident to get directions. At the Bike Valet, Mary offers a ride upstream with optional steering assistance. Choose **Story Mode** to continue the Greenville missions and unlock vehicles as you go.

**Caches:** the first launch writes the tile meshes (`user://cache/tiles/<hash>/`) and the global build's state
(`user://cache/build/<hash>.bin`, ~150 MB: streets, footprints, houses, kits, trees); later launches load them. Any data
or builder change gives a new hash. `-- --no-tile-cache` / `-- --no-build-cache` turn them off. A warm launch replays
the placeholders, historic markers and mile plates within 700 m of the start and the rest over the first seconds.

**Street furniture and planting:** traffic signals on downtown junctions of two through streets, stop signs where
residential streets meet, hydrants on downtown curbs, dumpsters behind the Main St storefronts, cones around
construction sites (rebuilt in-repo in `assets-src/december24/props/`); shrubs in front yards, park edges and along
the trail; river birch in the riparian forest. The dogs are our own, six breeds with one skeleton
(`assets-src/wildlife/dogs.py`).

**Aerial ground color:** `game/data/aerial_8m.png` + `aerial_2m_core.png` (SC RFA imagery, graded;
docs/CHECKPOINT-aerial.md) tint each Terrain3D region's color map toward the real ground hue (lawn 45 %, forest floor
20 %, others 30-45 %; the layers carry a x1.6 gain) and the far field 60 %. Built on worker threads after the title is
up: a region shows the untinted layers until its map lands (about 0.2 s). Without an imported PNG the loader reads
the PNG directly; without the file the terrain is untinted.

## Regenerate the world

For the current release map, follow the [map rebuild order](tools/osm/README.md).
The northern lots, visit IDs and named storefronts depend on the original
footprint catalog. A new Overpass extract can change those identities.

### Starting a new survey

`python3 tools/osm/osm_to_world.py` (v2 default `--scale-1to1`; `--v1` for the old corridor map) rebuilds
`game/data/world.json` (everything but the footprints) + `game/data/buildings.json` (one footprint per line) +
`game/data/heightmap_4m.{bin,json}` (from `data/elevation/`), writes
`data/geo/restaurants.geojson`, and fills landmark x/z/headings in
`game/data/landmarks.json`. It reads `tools/osm/cache/overpass_v2.json` for the current map
and `overpass.json` for v1. Save the original extract before requesting a fresh one. A hand-set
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

## Recording tools

The hidden developer console opens with **/** (or **Ctrl+Shift+F10**) in a loaded single-player game; Escape closes it.
Use `missions` to list quest IDs and steps, `mission 3 2` to jump to Shannon’s second step,
`mission 1` to stand before Mike and begin his pizza mission, `bucks 5000` to add Rabbit Bucks, or `bucks set 1200`
to set the balance. `goto story:mikes_pizza` travels to a named place. `help` lists the commands.
Mission jumps without a step stop before the NPC without starting the mission. An explicit step stages that active step without opening a minigame. Mission steps start at 1. State edits save to the current slot; the first edit keeps its original file
as `<slot>.console-backup` in the save folder. Story jumps set earlier chapters complete and reset
later chapters so dialogue and objectives follow the chosen chapter. Use a separate slot for recording.

The engine and export templates are pinned to **Godot 4.8 stable** in `.godot-version` and checked by release tools.
Godot 4.8 supports mip-level texture streaming.
World foliage impostors, surface grain and clouds use streaming with a 512 MB budget; UI textures stay resident.
The game uses the ABI-7 installer and preserves existing slots. Victory cards use independent Control transforms.

Mary's chapter is now **Bike Valet**, beside the trail under the S Main Street bridge in Falls Park.
Begin one full-screen shift with music. Collect tagged bikes, park them in any open rack,
then return the matching bikes to their owners at pickup. The first bike is untimed;
one short prompt and a glowing path guide the next task. Move with WASD, arrows, stick or D-pad;
Space / F / A picks up, parks or hands over. Click a station or use Y / Walk to task for assisted walking.
Touch arrows repeat while held. Easy/Medium/Hard use 3/4/6 racks and goals of 3/5/7 returns.
Permanent warm work lights illuminate Mary and the trail beneath the bridge.
The former parade's save key is retained so completed chapters and later missions remain valid.

Steve's concert uses three inputs on Easy and four on Medium/Hard. Hard uses more authored musical
onsets and a faster note approach; the recording's tempo stays intact. Buy permanent upgrades in the
shop's **Gear** tab to travel faster through longer sprints and quicker energy recovery. Fast-travel
prompts and map travel actions are hidden while a mission is active.

Release 2.46.0 adds a saved left-stick / touch-joystick turn slider (60% by default), calmer camera look,
and a photo-mode **Wide angle · Gameplay view** button matching the 65° gameplay lens. Free Play starts
without the story intro. Lake beds now sit below their shared render/swim surface; swimming has slower
strokes and a wider bank-climb reach, and swimming reads the bound rider’s controls.

Release **2.74.0 (b116)** rebuilds the Falls Park Conference District finale. Work the crane in the light and weather you rode in with, connect the terrace to the river overlook, and return to a park that follows the paths you drew. Look for a smoother crowd on Main Street and skaters circling a level rink at Ice on Main.

Release **2.73.0 (b115)** takes you through three downtown plazas. Follow the water under the canopy at ONE City Plaza, rub Il Porcellino’s nose for luck at Poinsett Plaza, and take the steps to the shade sails at Camperdown. In Unity Park, Rusty faces the Reedy. The ride beyond Main Street passes mill villages, neighborhood porches, Greenlink stops and overhead signals. Try the [Greenville reference guide](docs/greenville-reference-routes.md) to match a view in the game to a real street.

Release **2.70.0 (b112)** fixes the streaks on Duck Derby’s river and removes the looping crowd sound in Party Mode. Ride up to a storefront in Free Play and steer away from a stop. Open **Scrapbook → Journal → Activities** to find your next trick challenge. See [the release notes](docs/CHECKPOINT-b112-release.md).

Release **2.69.0 (b111)** gives each split-screen rider a map, a partner arrow and directions. On a second controller, press **D-pad up** for a reminder or **X** next to the rider carrying the pizza to take it. Share story jobs, walk around the cottage together and choose **Together vs. computer** for two local players in Party team games. Open **Pause → Tonight** for three ideas and a route. Sound settings offer the full score, artist recordings only, or nature sounds only. See [the release notes](docs/CHECKPOINT-b111-release.md).

Release **2.68.0 (b110)** replaces Party Mode (`game/party/` is removed) with a standalone scene in `game/games/` for up to twelve players on one screen, or online for the six short games: **Big Ball**, **Market Rush**, **Lily Pad Bump**, **Fort Fight**, **After Dark**, and **Duck Derby**, plus three **Greenville Cup** kart tracks (**Swamp Rabbit Run**, **Main Street Dash**, **Falls Park Plunge**) on one screen for the Golden Carrot. In Story and Free Play, notifications stay quiet during active tasks, World Missions are played by hand, Tina's play yard (**Room to Grow**) and errands are rebuilt, and Travelers Rest, Unity Park, the Swamp Rabbit Cafe, Heritage Green, the Downtown Airport, Hampton Station, 34 sunken houses, tree crowns and lake water are refreshed. See the [2.68.0 notes](docs/CHECKPOINT-b110-release.md).

Release **2.61.0 (b93)** rebuilds Party Mode and most Story chapters around things you do. **Party Games** is now five events: Unity Park Soccer (slide tackles, diving saves, golden-goal overtime), a two-story Unity Park Foam Tag where a hit knocks the rival down, Bounce Bump with a landing stomp, Fluor Field Fort Fight with three jobs (lob exploding mortar balls from the tee, charge in and bonk rivals and their fort with the bat, or man the rapid-fire pitching machine), and the new **Reedy River Duck Derby**, the double-points finale: toss a rubber duck in at RiverPlace, steer it down the current and over Reedy River Falls. The **Greenville Cup** collects Speed, Sprint and Jump power stacks that build through the race, adds a held sprint meter and rooftop lines across storefront blocks on all three circuits, gives each of the nine rides its own style, and lets finishers ride a victory lap; its lobby and race display are new. In Story, Mike's pizza shift starts on foot and teaches Switch wheels; Mary's Bike Valet is a one-minute rush; Ty and Calin's chapters are four ridden tasks that light the Unity Park network board; Shannon's welcome tour, Tina's play yard and Knox's finale are played beat by beat; and after each chapter Reedy Rides is the default next stop. Menus gained missing symbols, consistent controller names and a store that fits phone screens; the Reedy now flows past the streets that cross it. See the [Story notes](docs/CHECKPOINT-b93-story.md) and [Party notes](docs/CHECKPOINT-b93-party.md) for validation and limits.

Release **2.60.0 (b92)** separates a simple Story rider editor from Party costumes, adds skin/hair/body choices to each Party editor, and removes Quick Party from the title. Story has tap/hold jumps, corrected full car collision and Augusta road-surface ownership. Ty and Calin share a trail board and two authored chapters about the Green, Blue, Orange and Gold network, city/county collaboration and everyday access. Unity Park gains Mayberry Field, PKL's eight courts and Southernside's screen-and-picnic garden. See the [release notes and validation](docs/CHECKPOINT-b92-story.md).

Release **2.56.0 (b88)** adds more depth to Greenville Cup with drafting, cornering and landing rewards across three distinct circuits. Party Games gains passing and charged shots in Soccer, grounded Foam Tag and a separate trampoline Bounce Bump contest, and a moving-bag rally in Launch Off. Downtown Chase gives couch players a public pursuit contest. Friends can customize their own rider simultaneously, enter names with controllers and warm up together before a fresh match. Physical ragdoll characters, responsive dives and jumps, original Party music and clearer feedback accompany an early cooperative Story adventure with Ty Houck and Calin Owens, ending in a permanent trail-side meetup. See the [release notes and validation](docs/CHECKPOINT-b88-party.md) and [Astra design review](docs/design-b88-astra-review.md).

Story adds Ty Houck and Calin Owens with video-referenced character models and an optional trail-connections visit. Litter collection is removed; existing quest progress and rewards remain compatible. Conversations keep the speaker visible across controllers, larger captions and phones. Story gifts and stamina no longer give competitive Party advantages, and local co-op riders receive their appropriate upgrades.

Release **2.54.1 (b86)** separates **Party Games** (three short team events), the **Greenville Cup** (three individual city races), and **Practice**. The Cup has Unity River, Main Street and West End Ballpark circuits, two laps each, nine selectable rides with different handling and air hops, pickups, spring pads and optional raised lines. Bounce Blasters returns in Unity Park and above downtown with textured foam blasters, double air tags and three air hops. Launch Off rewards timed green-beat swings with uncapped Drive and Streak. Unity's timber bridge connections and six-rider trail start have been rebuilt; the event is now **Swamp Rabbit Trail Ride**. Seasons and daylight change automatically between matches. See the [b85 release notes](docs/CHECKPOINT-b86-party.md).

Release **2.53.0 (b84)** supports controller-only Party nights on a desktop and TV, with up to six local human players. It adds an in-game name keyboard, controller-friendly match settings, wardrobe tab navigation and reliable seat recovery/rebinding. It also fixes an unused split-screen background covering the shared camera after loading. Native pop-os checks use six Linux virtual controllers through SDL, including real menu dropdowns and shared/split gameplay views. See the [controller party-night guide](docs/CHECKPOINT-b84-couch.md).

Build **2.52.0 (b83)** adds validated graphics seeds, lossless terrain startup and genuinely rebuilt geometry/tile caches. On a Steam Deck LCD at unchanged Ultra, Native 1280 × 800, a six-player Soccer run from a fresh isolated profile with supplied compatible caches reached the ready round in **9.924 seconds**; a separate ordinary installed-native Cup with one human and one CPU took **9.616 seconds**. These measure Party Start to the fresh countdown, excluding Steam launch and downloads. Exact-driver cache compatibility affects results; see the [b83 loading notes](docs/CHECKPOINT-b83-loading.md) for gameplay frame times, verification and limits.

Build **2.51.0 (b82)** improves Party loading and CPU work while preserving Greenville geometry, quality settings and saves. In a controlled Steam Deck LCD comparison at Ultra, Native 1280 × 800 with six participants, initial loading fell from 147.2 to 84.6 seconds (42.5%); steady Soccer improved from 30.85 to 34.73 FPS and Launch Off from 29.37 to 42.06 FPS. Cold shader compilation remains substantial; this is not a 60 FPS promise. See the [b82 performance notes](docs/CHECKPOINT-b82-performance.md) for conditions, frame times and validation.

Release **2.50.0** rebuilds the **Greenville Cup** around three competitions, with fixed Blue/Gold teams. A win earns 3 Cup points and a tie earns 1. An odd roster receives a CPU so teams start even. Practice offers each event separately.

- **Swamp Rabbit Trail Run:** ride two kilometers of actual trail into Falls Park, draft, corner and hop. Ordered checkpoints stop shortcuts; straying off the trail slows you after a grace period, then returns you with a three-second penalty.
- **Unity Park Soccer:** one big ball on a walled, 64 × 40 meter lawn. Bank shots stay in play. Left click / G / the action button performs a real leg swing; kicks, goals and force-sensitive bounces have distinct sounds.
- **Fluor Field Launch Off:** two shared team bags, unlimited animated swings, three heats. Rally to build power and teammate combos, time your launch, then follow the bag's physical flight and compete on total distance. No player dot covers the target.

Main Street Market Relay has been removed. The separate **Downtown After Dark** Practice event keeps four-minute hiding and searching around real downtown streets. One season carries through the cup, with daylight progressing between events. Equal event gear keeps cosmetic choices fair. The simpler setup puts saved names, fourteen fun costumes and hats up front; phone controls adapt to portrait and landscape. Online friends who arrive mid-round can watch without obstructing play. See [b81 notes](docs/CHECKPOINT-b81-party.md) for evidence and platform limits.

Story co-op supports six local players or an online room (local and online sessions remain separate).
Load a Story save, then Pause → Friends to add controllers or invite online friends. Guests join from
Play with Friends. Shared objectives accept supported physical contributions from the group; conversations
and authored story activities remain host-led. Regroup, reconnect and assist rewards preserve each guest's
personal quest progress. See [b79 notes](docs/CHECKPOINT-b79-party.md) for verification and limitations;
[b78 notes](docs/CHECKPOINT-b78-party.md) record the preceding audio, wardrobe and bridge update.

## Regenerating the chibi cast and Sunday Rides

The landmark and trail extract comes from the local world, story, and lore files. Edit the shared palette and outfit choices in `game/assets/characters/likeness.json`. The shared head mesh is in `game/sunday/face.gd`. Edit the painted features and smiles in `game/sunday/expression.gdshaderinc`, and the clothing, hair, and props in `game/sunday/neighbors.gd`. The cast bake also smooths the modular wardrobe offline using `tools/sunday_wardrobe.gd`. The full city uses baked skinned meshes for the named residents up close, then the existing simplified models at distance. The editor and export used here are Godot 4.8 stable.

```bash
python3 tools/sunday.py
godot --headless --path game -s res://../tools/sunday_cast.gd
godot --headless --path game -s res://../tools/sunday_glasses.gd
godot --path game --rendering-method mobile -s res://../tools/sunday_portraits.gd
mkdir -p build/sunday
godot --path game --rendering-method mobile -s res://../tools/render_sunday.gd -- --out="$PWD/build/sunday" --title-only
cp build/sunday/title.png game/sunday/liberty.png
godot --headless --path game --import
tools/run_check.sh check_sunday
tools/run_check.sh check_b40_char
```

The two rendering commands need a display. The controller test uses an isolated save directory. For a hardware sample, use the matching editor with the exported Linux pack, the debug Terrain3D library, a fresh XDG data directory, and `tools/check_sunday.gd` with `--sunday-bench`. The samples cover three sections of Sunday Rides.
