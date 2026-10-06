# b36 SOCIAL checkpoint: friendship hearts, gifts, photo requests, the photo album

Owner: the SOCIAL agent. Nothing is committed. project.godot, export_presets.cfg, launch caches and game/data/*.json
(other than game/data/content/*) were not touched. No check_all run, no osm step.

## What changed

### 1. Friendship with every named resident (`game/content/friends.gd`, new)
- Data: `data/npc/friends.json` (source) = `game/data/content/friends.json` (byte-identical copy, checked).
- All 61 named residents are covered: the six story friends, the eight World Mission hosts, June Bell, the 40 residents,
  six pedicab drivers and the trolley driver. Each has:
  - loves / likes / dislikes that fit them (Hollis hates wrapping paper, June is sick of coffee beans, Odessa has
    two thousand peaches at home, Carla wants no takeout boxes on her trails, and so on);
  - five level lines that deepen the character, a keepsake (level 3), a wardrobe pick (level 4), a special keepsake
    and a three-line personal moment (level 5).
  - Real public figures (Knox White, Shannon Lavrine, Tina Belge, Mary McGowan, Steve Eager, Main St Mike) only talk
    about their public roles and public places. Facts used: Camperdown Bridge removed 2002, Liberty Bridge 2004, Unity
    Park 2022, Peace Center 1990, Fluor Field 2006 and its Green Monster, Paris Mountain and the CCC, Mice on Main and
    Goodnight Moon, Max Heller's Main Street, Charles Townes, Sterling High (burned 1967), Shoeless Joe and Brandon Mill.
- Points (gentle, no decay, never negative): chat once a game day +8; finished chapter / gig / World Mission (first
  completion) +40 for its giver; gift loved +30, liked +18, neutral +8, disliked +2 (one gift per resident per day);
  delivered photo request +35.
- Levels at 20 / 60 / 120 / 200 / 300 points: Acquaintance, Friendly, Friend, Good friend, Best friend.
  Each level is granted once, in order, whatever raised it:
  1. a new line ("Catch up" button in the conversation);
  2. a secret: `secrets.gossip_pick()` + `reveal()` (a ? on the map), repeated when you catch up;
  3. a keepsake for your home: `grant_item(id)` on every "home" node that has it (else kept in `save.home_pending`
     and flushed every 3 s once HOME has the method);
  4. something to wear: their pick from the existing wardrobe store (priced items only, never an "Earned" one),
     appended to `owned` (shows in the wardrobe); if all owned, any unowned piece; else +150 bucks;
  5. a special keepsake + their moment: after the conversation closes, a short cutscene (`cutscenes.play("friend:<id>")`
     with the resident as the actor), then a "♥ Best friends ♥" card.
- Nan Whitaker at two hearts mends SEASONS' Cleveland Park footbridge (`shortcuts.open("bridge_cleveland_park")`, see
  hooks) and tells you when you catch up. Saves already past that level open it on load.
- Conversation UI (`ui/conversation.gd`): a header row over the dialogue with five drawn hearts (`content/hearts.gd`,
  vector hearts with the next one filling from the bottom), the level name in gold small caps, and "New: ..." after a
  level-up. Buttons "Catch up" and "Give a gift" follow the resident's own choices at the start node (the existing
  choice indexes are unchanged). The old " · Friend" suffix is gone.
- Gifts: `save.gift_bag`. Sources:
  - shop counters (`content.open_menu`): "Gift to go" by cuisine (coffee beans, pastries, ice cream, bubble tea, pizza,
    barbecue, picnic sandwich, else a takeout box), plus a Wrapped gift (40) everywhere except bars;
  - Saturday Market tents sell their stall's item (peaches, honey, greens, bread, pickles, flowers, cheese, jam);
  - found in parks: the first visit to a park each game day (up to 3 a day) finds a wildflower posy, pinecone, river
    stone or fall leaf (by park and season), only in free exploration;
  - a postcard print of any saved postcard: free, never runs out.
- Mission tally kept: `save.friendships` (per-giver count, older checks read it) is unchanged; hearts live in
  `save.friends {npc: {pts, lvl, talk_day, gift_day, hint, heard, outfit, moment_played, ...}}`.

### 2. Photo requests and the album (`game/content/photo_requests.gd`, new)
- Data: `data/activities/photo_requests.json` = `game/data/content/photo_requests.json`. 31 requests from 31
  residents: the falls at sunset (Dev), Liberty Bridge from below (Hollis), a bike on the Swamp Rabbit Trail (Mary),
  the Peace Center at night (Louise), Mice on Main (Grace), the Honor Tower, Fluor Field, Main Street at night, Falls
  Park in the morning (Knox), Furman Lake in the morning, the statues, the mills, Lake Placid, the fire tower ruin, ...
- Three open at a time (pool order, residents who are in town, one ask per resident). An untouched request (not
  taken, not tracked) rests after 2 game days and the next one opens; resting ones come back later.
- Validation (forgiving): target point inside the frame with an 8% margin past the edges, within `max_m` (and past
  `min_m`), optional time (`sunset` = dusk or a low afternoon sun, `night`, `morning`, `day`), optional `below`. No
  occlusion test. Bike request: you on a bike/e-bike/cargo bike, player not hidden, within 8 m of a trail segment.
  Mice: the nearest bronze mouse within 9 m.
- Photo mode (`ui/photo_mode.gd`): the objective line shows the tracked (else nearest) request and what is missing
  ("Come back when the sun is low in the evening", "Get down below it and look up", "Move closer · 120 ft", "In frame ·
  Save your postcard"). Saving a postcard that meets a request marks it taken, files it in `save.photo_album` and the
  saved line reads "PHOTO FOR HOLLIS KEMP · DELIVER IT IN PERSON". The Hide player toggle now sits under a two-line
  objective (it overlapped).
- Delivery: talk to the resident ("Here's your photo: ..."), bucks + 35 friendship, a "★ Photo delivered ★" card
  showing the photo itself in a cream print border (`ui/mission_complete.gd` takes an optional `image`), and the
  photo stays in the album. Asking: "Need a photo of anything?" / "About that photo..." shows their ask and hint and
  can track it.
- Name tags: "Photo request" / "Photo to deliver" under a resident's name, only when there is no mission status.
- Light quests: never block free exploration (info cards, lore and secrets keep running). A tracked request is on
  the map card (`content.active_mission_summary` returns it, with `photo: true`, only when no mission is under way;
  it takes the place of the "next story mission" card while tracked).
- Journal (`ui/journal.gd`): new "Photo requests" (open / taken, hint, bucks, tracked) and "Friends" (hearts, level,
  what they love once you're an acquaintance, the next heart's reward, gift given today) sections after Missions.

### 3. Groups and hooks provided
- `friends` (content/friends.gd): `level(id)`, `pts(id)`, `add(id, n)`, `gift_info(item_id)`, `bag()`, `add_gift(id)`...
- `photo_requests`: `map_markers()` (`{pos, kind "photo_request", label, id, tracked}`), `tracked_summary()`,
  `journal_rows()`, `matching(cam)`, `check(req, ctx)`.
- `photo_album`: `get_tree().get_first_node_in_group("photo_album").photos()` -> `[{id, req, title, npc, npc_name,
  file, thumb, date, clock, place, delivered}]` (user:// PNGs; "" on a headless run).
- `collection_provider` (both nodes): `collection_sections()` -> "Friends · N met · N best friends", "Gift bag",
  "Photo album · d / 31 requests".

### 4. Fixes on the way
- `content/cutscenes.gd`: an aborted in-world scene (or an aborted opening) left `view` set, so `active()` stayed true
  and `is_free_exploration()` said "cutscene" forever. Both abort paths now free the view (`_drop_view`).

## Verification
- `tools/check_b36_social.gd` (new): **76 / 0** on Linux headless and **76 / 0** with `--render` on the Mac. Covers: data coverage (61 residents, 31 requests,
  landmarks exist, copies byte-identical); daily chat once a day, no decay; levels 1-5 and each reward (secret revealed,
  keepsake pending without HOME then delivered, Rosa's bandana in `owned`, special keepsake, the moment cutscene plays
  once, the best-friends card); +40 for a chapter; HOME key at q_mike_pizza; tastes (love / like / neutral / dislike,
  per-character dislikes); gift once a day, disliked +2, postcard print free; shop gifts (coffee shop vs bar, buying,
  the menu buttons); park finds; the conversation header hearts and buttons, the gift page; three open requests,
  one per resident, rotation; framing positive and negative (below / above the deck, looking away, off-centre vs 45°
  off, too far; falls at noon vs dusk; bike on the trail vs on foot / hidden / off the trail; a mouse at 4 m vs 20 m);
  the full path through photo mode -> album -> delivery (bucks, +35, album delivered, a new request opens, the card);
  the map card and free exploration with a tracked request; map markers; collection sections; the journal sections;
  save / load (JSON round trip keeps hearts, bag, album, requests); the HOME key again on load, once; no level granted
  twice after reload; Nan's footbridge (SEASONS) at two hearts.
- `tools/b36_social_parse.gd` (new): every SOCIAL script compiles with the autoloads.
- Regression: `check_b35_story` 73 / 0, `check_b33_missions` 90 / 0 (Linux headless, after all SOCIAL edits). Both print
  one unrelated SCRIPT ERROR from FIXES' in-progress `world/falls_district.gd:2260` (`height` on world_builder).
- Mac (M1, Metal, 1280x800, user dir moved aside and restored by `tools/mac_isolated_run.sh`, lock
  `/tmp/srs-mac.lock` held): stills in `build/b36-social/`:
  - `01_conversation_hearts.png`: Rosa at five hearts, Catch up / Give a gift.
  - `02_conversation_gift_page.png`: the gift page with the bag.
  - `03_photo_request_framing.png`: photo mode under Liberty Bridge, "Photo request · Liberty Bridge from below for
    Hollis Kemp / In frame · Save your postcard".
  - `04_photo_delivered_card.png`: the delivered card with the real photo.
  - `05_journal_photo_requests.png`, `06_journal_friends.png`: the journal sections.

## Hooks for HOME
- Please add `grant_item(id: String)` to the node in group "home" (idempotent). SOCIAL calls it for friendship
  keepsakes with ids `friend_<npc>_keepsake` (level 3) and `friend_<npc>_special` (level 5). Describe them with
  `get_tree().get_first_node_in_group("friends").gift_info(id)` -> `{id, name, desc, kind ("wall" | "shelf" | "rug"),
  color (hex), npc, npc_name, special}`. Until the method exists the ids wait in `save.home_pending` and also stay in
  `save.friend_items` (all granted ids), so nothing is lost; once `grant_item` exists they are flushed within 3 s.
- `grant_key()` is called on every "home" node that has it at q_mike_pizza completion and once per loaded save that
  already has it done (your `grant_key` is idempotent, so this is safe).
- Album wall: `get_first_node_in_group("photo_album").photos()` (fields above). Use `thumb` (384 px) for frames.

## Hooks for FIXES
- Map: please draw `get_tree().get_first_node_in_group("photo_requests").map_markers()` in `ui/map_overlay.gd` like
  the secrets markers (kind "photo_request"; label on hover; `tracked` true for the one on the card). The tracked
  request already reaches the map card through `story_state.active_mission_summary()` (`photo: true`), so a "Photo
  request" kicker there instead of "Current mission" would read better.
- Collection screen: two new providers (friends, photo_requests) return sections in the agreed shape.

## Hooks for SEASONS
- Done: `shortcuts.open("bridge_cleveland_park")` at two hearts with Nan Whitaker (the Cleveland Park neighbour),
  called on every "shortcuts" node that has `open`, skipped if `is_open`. Re-checked every 3 s, so an older save past
  two hearts opens it when your node is up.
- No SEASONS checkpoint existed when this was written, so no dialogue-line requests were found. Seasonal lines can go
  into `data/npc/friends.json` (a `seasonal: {season: line}` per resident would be read by `catch_up_line` with a small
  change) or into dialogue.json `text_if` variants: ask SOCIAL.

## Open
- Friendship toasts are held while a victory card is up (they sat on it). They use the existing progression toast,
  which also draws over the pause menu (seen in the journal stills, from the test's level-ups): FIXES-owned layout.
- `save.friendships` (mission tally) and `save.friends` (hearts) are separate on purpose; older checks assert the tally.
- Co-op: friendship lives in each peer's account on the host (content.st()); gifts/photo delivery run locally like
  the dialogue does. Not tested with two peers.
- Photo requests have no occlusion test by design (forgiving); a photo through a wall would count.
- The cutscene moment uses the resident's own body when they stand near; on a busy street a car can pass behind.
