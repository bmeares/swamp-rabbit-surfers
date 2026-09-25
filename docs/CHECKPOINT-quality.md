# Checkpoint: quality pass, round N (2026-09-25)

State: `godot --headless --path game --quit` 0 script errors. **`bash tools/check_all.sh` ALL PASS** (35 min, rc 0). `python3 tools/check_content.py`
ALL OK (47 npcs, 609 restaurants, 85 parks, 67 lore, 9 events). Nothing committed.

## Suite (final run, after the last edit)
osm, content, quit, presets, env, terrain, assets, world, player, movement, rider, economy, flyball, map, activities,
ui, wildlife, first_five, audio, interact, events, net, weather, crowd: all PASS; `ALL PASS`, real 34m51s.
Fixed during the pass: check_audio's and check_crowd's mock `main.ground` take the new `under` argument; berm grass
joins `nature` after the scatter (check_interact's field test picks its grass from the start of that list).

## Triangle budget (check_world, High, from the Liberty Bridge deck)
| | before (round M) | after (round N) |
|---|---|---|
| foliage, per MultiMesh cell | 2.20M (2.18M per instance) | 1.89M (1.86M per instance) |
| non-foliage, importer LODs | 2.03M | 2.03M |
| combined | ~4.2M (over 4M) | 3.92M (budget 4.00M) |
| Low / mobile foliage | 0.36M | 0.37M per cell (0.36M per instance) |

How: High foliage now switches LOD1 -> impostor at 190 m instead of 220 m (`world_builder.TIERS.High.young`). The probe
measured the bands from the deck: LOD0 (0-80 m) 0.92M, LOD1 (80-220 m) 1.21M, impostors 2k, groundcover 49k; young 200
gave 2.00M (still over), 190 gave 1.88M, 180 gave 1.75M. 190 keeps everything inside 150 m untouched (LOD0 to 80 m, LOD1
to 190 m). check_world now also prints and asserts the combined High estimate (fails above 4M).

## Done in round N
1. Round M known gaps (no new Codex assets):
   - **Unity Park bridges on `deck_y`**: `world_builder.span_decks` (registered from landmarks.json `span_m`, also on the
     server) follows the Codex deck collider: crown at the origin, ends 0.35 m lower, 4 m wide. Crowd agents, teleports
     and `main.ground()` cross the Auro and Spinx bridges on the deck. check_world asserts centre 0.00 and ends -0.35 m.
   - **T vs Bike Taxi**: input actions `chat` (T) and `call_taxi` (C, gamepad D-pad down) in project.godot; net.gd and
     crowd.gd use the actions. check_ui asserts T -> only `chat`, C -> only `call_taxi`. README controls, the pause
     menu's Controls text and pedicab.gd's header say so.
   - **Co-op ride passenger**: the server replicates the passenger's trishaw (`main.ride_host` via the
     `ride_passenger` rpc on ride start / end / cancel / a rider leaving, and to late joiners in `hello`); every peer seats
     the passenger NPC on that rider's trishaw `seat`. net_check: c1 picks up the passenger, host and c2 see it seated on
     c1's trishaw (the check re-presses F if the host hasn't seen the trishaw mode yet, as a player would).
   - **Springer St tunnel**: the tunnel is re-centred square under both South Church St carriageways on OSM's Springer
     Street (the underpass), heading hand-set 111.2 deg; tools/osm `tunnel_cut` lowers the heightmap inside it to a floor
     line between the two portal heights (floor tilted ~3 deg, `floor_m` in landmarks.json); world_builder `_berm` builds
     the road embankment in the tunnel frame: crest 5.0 m over the mid floor across both carriageways and sidewalks
     (roof + 0.45 m cover), 6 % ramps along Church St, 1:1 grass side slopes, the berm held on the tube to the portal
     headwalls, concrete headwall strips and wing walls along the approach cut (964 cells, 29 wall quads), terrain grass
     material (season + snow tint), a trimesh collider and about 100 grass clusters (105 in the last build). Roads, sidewalks, lamps and props drape
     on it (`_at` = max(terrain, berm)); trail ribbons and crowd trail walkers use `under` (the tunnel floor). OSM's two
     Springer Street ways leave the road net (bollard: no cars). tools/osm `springer` adds a 409 m synthetic SRT
     connector from the trail's end at Church St, across it, along its south side and through the tunnel (world.json
     `connectors`, also in `srt`): ribbons, gates at its three road crossings, crowds, the cab and loop graphs. Coin,
     reverb and interior lights unchanged (check_economy / check_audio pass). check_world asserts the crest 0.90 m over the
     roof, S Church St's ribbon >= 0.79 m over it, ground in the tunnel 0.000 m off the floor, no trail vertex inside,
     the connector through it, both meshes and >= 20 grass clusters.
   - **Trail gates**: the Codex gate is one joined mesh with no face across x = 0, so `_gate_halves` splits it into
     left/right MultiMeshes (same vertices, filtered indices, the glb material) set GATE_OPEN 0.222 m further out; side
     colliders moved with them. Passage 1.604 m (posts' visual gap 1.524 m, width 6.26 m) for the 1.4 m trishaw; rider
     colliders unchanged. check_world asserts it.
   - **Triangle budget**: see above.
2. **First five minutes** (tools/check_first_five.gd, fresh save, calendar pinned to Tue 1 Sep 2026): title -> New Game
   -> event (active == ["drive_game_night"], exact banner) -> resident, quest -> Honor Tower elevator (F) -> glide off the
   deck (map fast travel refused mid-air, landing < 3 m/s) -> swim in a Reedy reach by Unity Park, climb out -> Fluor
   Field (game night go_to bonus exactly +60 once, no Fly Ball round) -> map "Call a Bike Taxi" -> shortest listed ride ->
   F -> exact fare paid (net of Park Finder / lore finds on the way) -> Springer tunnel crowd walkers on the connector
   and on the floor -> Cafe coffee -> hammock -> night -> save (the day rolls to Wed 2 Sep) -> Esc -> Quit to title ->
   Co-op -> Host co-op; a second headless process (the same script, `-- --ff-join=<dir>`, started first so its world
   builds meanwhile) joins by code and reports the host's season, events and clock (< 1 s). About 236 s of game time
   (limit 300). check_all gives this check 600 s.
   Fixed on the way: resting in a hammock (and F2) past midnight did not roll the calendar day (`env.advance`); the
   title's Host co-op button wrote to its freed status label after hosting (SCRIPT ERROR); a replicated rider's mode set
   before `_ready` tried to build its visual while the parent was busy (player.gd now waits for `is_node_ready`).
3. **Menus**: title items unchanged (Continue, New Game, Co-op, Wardrobe, Settings, Quit); the Co-op panel reads
   "Host: friends join with your code" / IP field / Host co-op, "Join a friend" / code field / Join, status line;
   outfits capitalized; a Volume heading over the six sliders; the pause Controls text lists every binding (chat T, taxi
   C, bell B, paraglider G, loop R, elevator on F); Host co-op plays the confirm sound, the map's Close the back sound.
   check_ui asserts every title item headless (Co-op labels and the bad-code message, Wardrobe items and default,
   Settings season/quality lists and defaults, 6 volume sliders, Quit wired), the bindings, and the pause items in order,
   the Controls text, the slider at the clock (0.25 h steps) and focus on Resume.
4. **Export presets**: Linux, Windows, macOS, Android and a new iOS preset; all resources + `*.json,*.bin`; Android
   arm64 only (the Terrain3D extension ships only arm64 for Android). No export templates on this box: every
   `godot --headless --path game --export-debug <preset>` stops at "No export template found" (Android also: no Java
   SDK), with no other configuration error. tools/check_presets.gd now validates statically: names, platforms, filters,
   ../build/<os>/ paths, bundle ids, a Terrain3D debug + release library on disk for each preset, every non-imported
   runtime file under res:// covered by the include filter, Mobile renderer + ETC2/ASTC.

## Left for Bennett's GPU playtest
- Everything is headless-verified: look at the Springer embankment (grass berm, headwall strips, wing walls, the road
  ramping over it, lamps on the crest), the tunnel interior lights, the 190 m foliage impostor line from the bridge, the
  split trail gates with a trishaw going through, and the Unity Park bridge decks with the crowd on them.
- The Springer connector is synthetic and ends 14 m past the north portal; the tunnel position is approximate.
- iOS needs the team id in the preset; install export templates to try real exports.
- README "Known gaps (playtest round N)" has the list.

## Exact next commands
```sh
cd /home/bmeares/projects/swamp-rabbit-surfers
godot --headless --path game --quit 2>&1 | grep -c "SCRIPT ERROR"      # expect 0
bash tools/check_all.sh                                                # ALL PASS, ~45 min here
python3 tools/check_content.py
(cd game && godot --headless --path . -s ../tools/check_world.gd | grep -E "tris|PASS|FAIL")
```
