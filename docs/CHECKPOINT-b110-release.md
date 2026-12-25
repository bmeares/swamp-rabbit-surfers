# 2.68.0 (b110), Christmas 2026: a new Party Mode, and Greenville polished

Bennett asked for it on December 24, 2026: Party Mode "completely redesigned", because the old one crashed with real players, its
karts turned like trucks and its models came from another game. Then the story: fewer words on the screen, every mission
finishable, and the old models lifted to the quality of 2.67.

## The new party

`game/games/` replaces `game/party/` (23,748 lines of code removed, 278 files including `.uid`s). It is a scene of its own (`show.tscn`): the title's city is put away first.

| Part | Where |
| --- | --- |
| Evening: lobby, trail to the Golden Carrot, card, game, places, podium | `show.gd`, `lobby.gd`, `trail.gd`, `curtain.gd`, `board.gd`, `podium.gd` |
| Guests, controllers, computers, touch | `seat.gd`, `touch.gd`, `avatar.gd`, `stage.gd` (`think`) |
| Big Ball, Market Rush, Lily Pad Bump, Fort Fight, After Dark, Duck Derby | `play/` |
| Greenville Cup, three tracks, split screen for up to twelve | `cup/` (a circle of 8.1 m at top speed) |
| Online (everything but the Cup) | `link.gd`; the host plays, guests show |
| Look: one paint material, rounded shapes, no text but what the hands need | `kit.gd`, `paint.gdshader`, `button.gd` |

- A new game is one file in `play/` and one row in `catalog.gd`. `stage.gd` says at its top what the file has to answer.
- The city's helpers (people, weather, sounds) rest while the party runs: `show.gd` `_quiet`. A child with its own
  `process_mode` runs on under a disabled parent, so each one is disabled by itself.
- A scene that frees a game does it with `_drop`: taken out of the tree at once, freed a picture later.
- **The old crash was never reproduced.** Likely it came with the separate drawing thread: the old party asked the renderer for
  answers and built meshes while it drew. The new one does neither, and `show.gd` watches the thread like the story does.
  A six-game night and nine trips title-game-title ran clean with that thread on an RTX card.
- An abort with "finalize can only be called from the render thread" belongs to test tools that end with `quit()`. The game ends
  its own process (`quit_now`).

## The city's prepared tiles

`tools/bake_city_tiles.gd` and `game/world/city_tile_seed.gd` are the old party tiles under their right name. They have nothing to
do with the party: without them the first ride of a version starts about 20 s later.

## The story, quieter

- `content.in_a_task()` is the one question to ask before anything speaks up: side notices, trophies, "fast travel" and the text of
  a found rabbit wait until it says no. `home.gd` lets one piece of news through, then nothing for 45 s.
- World Missions are done by hand now: `content/stops/` (sketches, flags, bells, parcels, the oak), `content/handwork/` (tables).
  A photo step names the button and wants its landmark in the picture.
- Tina's play yard: `content/room_to_grow/`, models from `assets-src/room_to_grow/`. Errands: `content/gigs/`, `assets-src/gigs/`.
- `content/lawn_way.gd` leaves the ground out of its rays: where the terrain is cut open (Falls Park) it has no height, and every ray
  over it cost a warning in the log.

## Several players in the story

- `coop.gd` `_beside_spot` / `_taken_by_rider`: riders set down after a trip must not count each other as ground (two of four were
  thrown 40 m up). `_solo_stage` compares cameras with `is_same`, a freed one is not equal to anything.
- Handwork tables, bells and the notes at the bottom fit the narrow panes of a split screen.
- The map joins the names of riders who stand together (`map_screen.gd` `_draw_party_labels`).
- Start by a controller nobody uses no longer closes somebody's talk; player 2 cannot end player 1's photo or game of batting.

## The city, one look

| What | Where |
| --- | --- |
| Lawns, curbs, paths and hedges at the foot of blocks | `terrain_tex.bin`, `world_builder.gd`, `foot.gd` |
| Tree crowns, winter branches; wood and leaves make way for the camera | `assets-src/build_tree_canopy.py`, `canopy.gdshader`, `park_canopy.gdshader` |
| Lakes without river foam | `water.gdshader` |
| Travelers Rest's shops, restaurant easels | `north_town.gd`, `chalk_signs.gd`, `assets-src/december24/north/` |
| Neighbors with faces at the festivals (22 at most on Ultra: `CAST`) | `game/events/strollers.gd` |
| 34 houses that stood in the ground | `assets-src/downtown/raise_sunk.py` |
| Unity Park, the Swamp Rabbit Cafe, Heritage Green, the airport, Hampton Station | `unity_grounds.gd`, `hampton_yard.gd`, `assets-src/december24/` |

After `bake_greenville_walks.gd` or `bake_civic_paths.gd` run `godot --headless --path game -s ../tools/replant_beds.gd -- --write`.

## Prepared Deck graphics

A Steam Deck that meets the party's shaders for the first time stands still while it builds them: 14.7 s at the first lobby, 2 to 7 s
before each game (six-game night, empty cache). With the finished ones in place the same night has only 1 to 2 s behind each card.
So `game/data/deck_graphics/` has to be recorded again whenever a shader or a material changes; 2.67.3's knew nothing of the party.
Recorded on 2026-12-25 with every kind of scene. A step file that sets the festival by hand leaves `event_override.json` in the profile:
remove it, or Santa's float stays away and is not recorded.
Recorded with the steps of three rounds (the party, this round's places and missions, the list of b107), without the drawing thread;
then `tools/steamdeck/bake_graphics.py`. The engine's cache keeps what it has: changed scenes can simply be played once more in the
same folder.

## Main Street at Christmas, and where paths end

- `game/events/evergreen.gd` makes the tree, wreaths, garlands and glass balls (vertex colors, no textures); `festival_props.gd`
  and `seasonal.gd` hang them up. Lamps on the trunks are one mesh per 160 m, not one for the whole street.
- A trail that ends at an authored path meets its surface (`world_builder.gd` `_seam_y`), but only over a lip under 36 cm
  (`SEAM_LIP`). Without that limit it pulled a corner of the trail 1 m up; `check_world.gd` found it.
- Falls Park, beside Passerelle: the walk climbs the bank as a stair (`reedy_stage.gd` `CLIMB`). Survey spurs that led nowhere are
  left out in `falls_district.gd` (`gis_412_*`, the end of `gis_408_0`); `gis_143_0` reaches the walk above it (`_bench_meet`).
  `check_falls_benches` passes again.
- "Vector3 cannot be normalized" in a log comes from the engine: a ray or the rider at the edge of the loaded ground, or beside a
  hole in it. To find the caller, put `settings/gdscript/always_track_call_stacks=true` under `[debug]` in an `override.cfg` of a copy.

## Rules that changed

- World Missions are `untimed`: on Medium and Hard they had a limit nobody was told about, and one knock by a car began all six
  steps again.
- The favor said yes to last is the one on the card and the map (`st().side`).
- "Park discovered" stays small when the rider has already left the park.

## Checks

| Check | Result |
| --- | --- |
| Release test (`run_smoke.sh`) | 22 of 22 modules |
| Party: nine games and tracks with 2, 8 and 12 guests; online | `play_check.sh`, `net_check.sh` |
| The whole story in one save, played by a script: seven chapters, ending, credits, Continue afterwards | no script errors |
| Two people online in the story and free play | `check_story_coop_transport.py`, `check_b99_online_spawn.py`, `check_rabbit_network.py`, on our own machines only |
| `check_world` | six old lines: 505, 705, 854, 976, 1097, 1125 |

## Left for later

- The Greenville Cup is for one screen only.
- The piers of Fluor Field's scoreboard can be ridden through; a planter outside the zoo gate hangs over its slope.
- The airport's road is empty.
- Furman Lake: the engine reports "min_height > max_height" 52 times when a ride starts there, before the ground around the rider
  has loaded (`terrain.gd` `_terrain3d`). Nothing is seen of it.

## Published

2.68.0 has been live since 2026-12-25 7:22 am EST; all 125 addresses checked. Before that the final build was tried on a Steam Deck: the update
from 2.67.3 with a copy of real saves, all six party games and the three Cup tracks, without a script error. A last round of
playing by helpers (World Missions 7 to 12 above all) was left out because Bennett wanted to play.
