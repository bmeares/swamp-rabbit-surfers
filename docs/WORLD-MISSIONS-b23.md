# World Missions — b23 / 2.6.0

December 2026: the planning boards and stencil puzzles described below are gone. Those steps are done by hand in the world now: `game/content/handwork/` (places in `sites.gd`), checked by `tools/check_handwork.gd`.

Six optional neighborhood stories open after the first completed Mike pizza shift. They preserve every preexisting quest and character ID. A player can track a branch from **Pause → World Missions**, then meet its character to accept it in person. Switching the tracked story does not abandon progress. Clearing the selection restores the original story guidance.

All six new characters, their projects and conversations are fictional. Their appearance uses the existing native character library with distinct clothing, skin and hair palettes. Their all-day meeting points stay on the playable map. The stories take place outdoors and do not depend on real business opening hours, a calendar event or a purchase.

| Mission | Character and location | What the player does | First-completion reward |
| --- | --- | --- | --- |
| A River With Room | Mira Sutton, an observant field volunteer with a battered clipboard; Unity Park | Follow three river observation stops, take a photograph, fit a wetland care plan into a limited work budget, deliver field notes and return to Mira | 450 Rabbit Bucks, friendship, Reedy Field Notebook |
| Every Way Through | Devon Pratt, an enthusiastic mapmaker learning to test their own maps; Unity Park | Pack a welcome cart, deliver it, test four regrouping stops, photograph Honor Tower from the ground, finish the map legend | 500 Rabbit Bucks, friendship, Everyone's Unity Map |
| Small Wings, Big City | Nell Calder, a retired teacher who makes paper butterfly bookmarks; Cleveland Park | Follow three observation stops, balance nectar/host plants/shelter/water in a habitat plan, visit and photograph Rock Quarry Garden, deliver labels | 550 Rabbit Bucks, friendship, Nell's Monarch Bookmark |
| Impressions of the West End | Kit Morales, an independent printmaker with an experimental ink blot; Reedy Riverwalk and West End | Study three exterior textures, take a reference photo, solve a nine-pad printing puzzle, deliver an edition near the ballpark, arrange a small display | 650 Rabbit Bucks, friendship, West End · Print No. 1 |
| A Bell Between Places | Ellis Cho, a student making audio postcards; Furman Lake | Echo three short chime phrases, photograph the Bell Tower from land, visit three postcard stops, connect the two campuses in a caption | 750 Rabbit Bucks, friendship, Ellis's Three-Note Chime |
| Good Neighbors, Full Panniers | Ravi Mercer, a repair volunteer who keeps losing pencils; Hampton Station and the Trail | Balance a pannier load, deliver an order to the Cafe, ride three handoffs, take a courtyard photo and print the crew's emblem | 700 Rabbit Bucks, friendship, Good Neighbor Spoke Card |

There are 36 major objectives, including 19 ordered outdoor checkpoints, five constrained planning boards, two stencil puzzles and one three-round echo challenge. Travel between ordinary objectives can use the player's existing rides. Since December 2026 the observation circuits take any ride with wheels as well as walking; only the cycling relay asks for a bicycle. Mike's awarded bicycle is sufficient for the relay; no late main-story vehicle unlock is required. Furman's duration estimate excludes the journey to campus.

## How the activities work

The existing `service` quest type carries an `activity` field. `world_missions.gd` handles these four activities and leaves the existing quest system responsible for ordinary deliveries, photos, dialogue, completion, currency and friendship.

- **Planning:** players add or remove useful items, see capacity and benefit totals immediately, and can submit any combination satisfying every constraint. The scenarios use small fictional planning budgets rather than representing engineering or gardening prescriptions.
- **Stencil printing:** pressing one of nine pads flips it and its direct neighbors. Players match a visible target proof. Every scramble is constructed from legal moves; a bounded solver offers an optional next move. Ink/paper words and pad numbers accompany color. Numeric comparison explicitly handles Godot JSON floats and integer presses.
- **Bell echo:** phrases contain three, four and five notes. Note-name captions accompany the synthesized original chimes; a written score and unlimited replay are available. Entry has no reaction timer. An incorrect note restarts only that phrase. The tones respect the SFX volume bus.
- **Outdoor circuits:** the player travels between ordered markers, then holds a gentle stop for 1.5 seconds within each marker. Checkpoint progress is saved. A minimum amount of actual movement is required per leg. A teleport pauses that leg until the player returns to its origin; an unsupported ride only brings up a sentence that names the button which changes it, and the leg goes on. Saving, loading, switching missions and closing menus retain this continuity. The guide follows the current checkpoint and explains recovery or mode changes.

Workshop activities can be practiced after finishing their story. Practice creates no active quest and never grants more currency, friendship or items. The full missions are not repeatable. Post-project dialogue unlocks through each souvenir's existing `owned` key. The board lists the earned collection and source cards.

The module validates each callback against the exact quest, step and still-open panel. Closing or replacing a panel cancels pending chime playback. Repeated submit callbacks cannot advance a later objective. Route state uses `quests[id].world_route`; route records use integer-form `quest_id:step` keys even after JSON serialization. The selected mission and collection use additive `tracked_world_mission`, `world_souvenirs` and `world_mission_routes` save fields. Old saves need no migration.

## Real-place research

Sources were checked on October 3, 2026. The in-game source cards distinguish the real setting from the fictional project. No source is used to claim that a real organization employs or endorses the invented characters.

- The city's [Reedy River Wetlands page](https://www.greenvillesc.gov/the-reedy-river-wetlands?contentId=15f549d0-135a-4222-af62-e83d5f29488d) describes restored wetlands along Unity Park's northern perimeter, the former river course, and their roles in habitat, water filtration and flood abatement. Mira's survey is an authored interpretation of those themes on existing game paths; it does not require entering wetland habitat.
- The city's [Unity Park page](https://connections.greenvillesc.gov/1843/Unity-Park) identifies the playground, splash pad, trails and river restoration setting. Devon's family meet-up, cart, route notes and map are fictional. The tower stop is at ground level.
- The city's [Pollinator Gardens page](https://connections.greenvillesc.gov/2475/Pollinator-Gardens) identifies Cleveland Park as a certified Monarch Waystation and lists milkweeds, coneflower and goldenrod among its plants. Nell's observation markers and token-based habitat exercise are authored gameplay; no required insect sighting or exact modeled plant species is implied.
- [Artisphere's Impact & History](https://artisphere.org/impact-history) describes its downtown arts and community role since 2005. This provides context for Kit's fictional year-round print exchange. The mission does not stage an actual Artisphere event or reproduce an artist's work. A preliminary Brandon Mill concept was moved to the West End after runtime checks showed Brandon outside the playable focus boundary.
- [Furman's Bell Tower history](https://www.furman.edu/news/?p=8486) dates the downtown original to 1854 and the lakeside replica's dedication to 1965. Ellis's caption uses those facts. The chimes are generated from an original three-note game exercise and are not recordings of the university bells.
- [Hampton Station's own site](https://hamptonstation.com/) describes its position on a Swamp Rabbit Trail spur and its mix of local businesses. Ravi's volunteer repair afternoon and supply handoffs are fictional. The mission does not depend on a particular tenant remaining open.

## Integration and validation

The root implementation creates `main.world_missions` after content and lifestyle setup and adds the pause-menu board entry. It calls `on_started(q)` and `record_completion(q)` around the existing quest mutations, delegates custom `civic_use` actions to `use_step(id)`, excludes running routes from repeated civic interaction, and gives `tracked_text()`/`tracked_marks()` first choice of guidance. The module defers to active concert/parade/cutscene presentation. Free Play clearly explains the Story-save requirement, and quest acceptance is guarded accordingly. Intro/outro cutscenes and souvenir completion labels use the new quest metadata.

Authored destinations are in `game/data/content/story_places.json`; six quest/NPC/dialogue records are kept in both source and native content JSON. `tools/build_world_missions.py` merges the authored records without replacing unrelated records. No world mesh, native library, save ID, collision layer, existing main-story step or preexisting reward was changed by the mission expansion.

Validation commands:

```sh
python3 tools/check_content.py
python3 tools/check_world_missions.py
godot --headless --path game --script ../tools/check_handwork.gd
XDG_DATA_HOME="$PWD/build/b23-worldqa/userdata" \
XDG_CONFIG_HOME="$PWD/build/b23-worldqa/config" \
  godot --headless --path game --script ../tools/check_world_missions.gd \
  -- --quality=Basic --check-footing
```

The native harness loads the actual game and tests prerequisite access, all six character spawns, board tracking without remote acceptance, valid and invalid planning loads, stencil solving, incorrect and successful echo phrases, stale callback rejection, teleport recovery, serialized route progress, ordered stop completion, one-time payouts, friendship, idempotent souvenirs, practice and Free Play messaging. Its optional footing pass moves the camera and player to every authored destination, waits for physical streaming, checks supporting geometry with a ray, then checks standing capsule clearance and dry terrain. Evidence is written to `build/b23-worldqa/world-missions.log`. The root's separate UI checks include portrait board, planner, stencil and echo renders. These checks exercise native gameplay and layout; they do not claim physical Android or Steam Deck testing.
