# Checkpoint: core implementer, round M (2026-09-25)

State: `godot --headless --path game --quit` 0 script errors. **`bash tools/check_all.sh` ALL PASS** (full run after the
last edit, ~40 min on this box). Nothing committed.

## Suite (final run)
osm, content, quit, presets, env, terrain, assets, world, player, movement, rider, economy, **flyball**, map, activities,
ui, wildlife, first_five, audio, interact, events, net, weather, crowd: all PASS; `ALL PASS`, rc 0.
`python3 tools/check_content.py`: ALL OK (47 npcs, 609 restaurants, 85 parks, 9 events).

check_world tris near the Liberty Bridge (High): foliage 2.16M per instance / 2.18M per MultiMesh cell; non-foliage
2.76M at LOD0, **2.03M with importer LODs** (largest: unity 0.24M, unity_park 0.17M, fluor 0.14M, liberty 0.14M,
peace 0.11M); drawn within 500 m 3.36M, all in range 4.81M. Low foliage 0.35M. Combined High estimate ~4.2M (was 4.1M).

## Done in round M
- **Flyball** (real cause): the fresh save's date is a Friday game night, so Events pays its own "Greenville Drive
  Game Night: Fly Ball" go_to bonus (+60) on arriving at Fluor Field; the check summed it into the catch. Game logic is
  right; `tools/check_flyball.gd` now asserts it exactly and separately: arrival bonus == 60 while drive_game_night is
  active (0 otherwise), catch == +60, miss == +0 per ball, total == 60 + bonus.
- Stale checks fixed to the systems added in round L (assertions kept exact): check_ui title = 6 items with Co-op
  (Host / Join folded under it); check_activities cold brew buff/price from the menu data (+6 %), food-truck price paid
  measured synchronously (a park discovery was landing in the same frames), Saturday Market on the first Events
  calendar Saturday with 30 frames for Events' 0.25 s refresh; check_world accepts foliage_wind_disturb.gdshader;
  check_interact reads glide.WINGS. Real bug: content.tree_use called Interact's touch.shake while Interact is disabled
  headless (null world) -> now guarded on `ia.enabled and ia.world`.
- Hooks items 1-2 finished: map button -> Crowd.open_phone() was already in; bike_lanes exported to places.json (EXISTING,
  non-sharrow only, 552 lanes) and crowd reads them there (geojson only as a dev fallback); wetness already covers road,
  runway, sidewalk, srt_asphalt trail, edges, mulch (`world_builder._wet`); **snow**: `weather_snow` global in
  foliage_wind(.gdshader), foliage_wind_disturb and impostor (upward faces whiten), terrain grass/forest/dirt tints lerp
  to a dusting (`_terrain_snow`, re-applied on season change and when snow moves by 0.02).
- **Trail group 3 placed** (world_builder `_find_bridges`, `_gates`, `_kiosks`, `_trail_features`, `_pavilion`,
  `_tunnel_glb`):
  - springer_street_tunnel.glb replaces the procedural tunnel (fallback kept if the glb is missing); floor at the mean of
    the two portal heights; optional mural hidden (plain concrete, flat lintel per the reference); 5 warm OmniLights at
    light_4..36 (not in the night pool); `pickup` coin and Audio reverb zone unchanged (check_economy/audio pass).
  - 11 SRT truss bridges at SRT x river crossings (10 x 30 m, 1 x 60 m for a shallow crossing), skipping Unity Park's own
    bridges, Liberty Bridge and Falls Park; deck tilted from ribbon height to ribbon height; trail/edge/mulch ribbons
    clipped under the deck; thin rail colliders (0.08 m, 1.1 m high) both sides; LOD1 beyond 150 m; named
    `srt_bridge_N` in World.landmarks so Audio's under-bridge reverb applies. `World.deck_y(xz)` + `main.ground()` =
    max(terrain, deck): NPCs and teleports cross on the deck (rider physics lands exactly on it).
  - 88 trail_gate_bollards on both approaches of every SRT road crossing (following the trail polyline, clear of other
    roads, skipped under landmarks/bridges/tunnel); side gates collide, 1.156 m centre passage open; crowd trail agents
    funnel single file through gates (`World.gate_dist`).
  - 11 trailhead kiosks (Unity Park, Swamp Rabbit Cafe, Travelers Rest, Furman, Hampton Station, Falls Park via Cancer
    Survivors Park, Cleveland Park, Linky Stone, Lake Conestee, Mayberry, Legacy Park); F at the read point opens the map
    zoomed 6x centred on the kiosk with "You are here" (`map_screen.open_at`, clipped canvas; M resets); HUD hint.
  - adaptive_sports_pavilion between the Roger C. Peace center and the passenger's trail point, entry facing the
    trail, a spare trishaw in each of trishaw_bay_0/3/5.
  - trishaw `seat` (0111) via `Player.trishaw_seat()`: co-op passenger (net.gd), Bike Taxi rider (pedicab.gd, now seated
    with the sit clip, visible on foot), crowd trishaw NPC passengers, and the Unity Park ride passenger (now an NPC
    library body instead of a capsule; stands waiting, sits on the player's trishaw during the ride).
  - Liberty deck_line_a/b: Events' rail arc already reads them from the landmark (hashes match 0111); asserted in
    check_assets.
- **Bicycle LOD1 (0114)**: player loads `<mode>_lod1.glb` beyond 40 m (remote riders) and crowd rebinds bone indices per
  skeleton; wheels, crank and a new handlebar steer (from the yaw rate; wheel_front hangs under handlebar in both LODs)
  drive LOD0 and LOD1 alike.
- tools/check_assets.gd: bike_lod1, ebike_lod1, road_bike(+_lod1), springer tunnel, 30/60 m trusses, pavilion (+ all
  _lod1), kiosk, bollards, trishaw `seat`, liberty deck_line_a/b with every catalog marker by name, colliders present,
  and the trail/mural/trailhead_map atlases loadable. tools/check_world.gd asserts the placements (bridges with decks +
  rails, >= 20 gates, >= 8 kiosks, 3 spare trishaws, Springer glb + coin + hidden mural).
- README: playtest paragraph (crowds, trail features, swimming, gliding, events, weather, co-op) and a round M known
  gaps list; triangle budget line updated.

## Left / known gaps
1. Budget: ~4.2M combined on High near the bridge (target 4M); non-foliage alone is 2.03M. Mid-century/townhouse
   LOD1s (Codex 5k files) still pending; `_kit_tiers` picks them up automatically.
2. Springer tunnel: no road embankment in the heightmap, so South Church St crosses at ground level, and no mapped
   trail reaches the tunnel (nearest trail 330 m). Needs a terrain cut or a trail connector in the data.
3. trail_gate_bollards passage (1.156 m) is narrower than the trishaw (1.4 m): the 0.7 m rider collider fits, the
   trishaw body clips the posts. Ask Codex for a wider gate variant if it reads badly on the GPU playtest.
4. Unity Park's own two bridges are not in `deck_y` (crowd crosses them on the terrain under the deck).
5. T is both co-op chat and Bike Taxi call; ride passenger only shows for the host in co-op.
6. Everything is headless-verified only: GPU playtest per README.

## Exact next commands
```sh
cd /home/bmeares/projects/swamp-rabbit-surfers
godot --headless --path game --quit 2>&1 | grep -c "SCRIPT ERROR"      # expect 0
bash tools/check_all.sh                                                # ALL PASS, ~40 min here
python3 tools/check_content.py
(cd game && godot --headless --path . -s ../tools/check_world.gd | grep -E "tris|PASS|FAIL")
```
