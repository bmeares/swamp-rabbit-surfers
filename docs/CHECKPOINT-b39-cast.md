# b39 CAST checkpoint

Bennett's rules (2026-10-06):
- A) Every mission, story and world/community alike, uses only real people.
- B) Steve Eager has no glasses.

Later rules routed by main:
- Two more real people join the cast: Shanna Raines and Cameron Campbell.
- Cameron gives a litter cleanup at the Springer Street Tunnel.
- The game never states the ear/hop maximum.

## The cast (eight)

| id | name | role in game | where they stand | in town from |
|---|---|---|---|---|
| main_st_mike | Main St Mike | pizza place on Main | Mike's pizza (36, -210) | start |
| steve_eager | Steve Eager | local musician | TD Stage lawn | after Mike's first shift |
| shannon_lavrine | Shannon Lavrine | city manager, visitor tours | Main Street tour stop | after the concert |
| mary_mcgowan | Mary McGowan | Bike Walk Greenville volunteer coordinator | BWG float assembly | after Shannon's tour |
| tima_belge | Tina Belge | city councilor, families and daycares | downtown daycare | after the parade |
| knox_white | Knox White | Falls Park / Unity Park champion | Conference District site | after Tina's chapter |
| **cameron_campbell** (new) | Cameron Campbell, she/her | City of Greenville downtown project manager | **Court Square · Main Street** (116, -326) | start (she welcomes you in the opening) |
| **shanna_raines** (new) | Shanna Raines, she/her | librarian, South Carolina Room, Hughes Main Library | **Hughes Main Library · Heritage Green** (-64, -1245.4), outside the library entrance | start |

### Looks for Bennett to confirm (npcs.json)
- **Cameron:**
  - average female body, business outfit, colour #3E5C76 (slate blue)
  - hair "bun", the NPC kit's existing hair_bun mesh, so no new mesh was needed; hair colour #6B4423 (brown)
  - face "oval", skin #F7D9C4 (the same default the other real people use)
- **Shanna:**
  - average female body (Bennett 2026-10-06: she/her; lines stay pronoun-free)
  - business outfit, colour #5A4A6E (muted plum)
  - hair "bob", colour #3B2A20 (dark brown)
  - face "oval" (no glasses), skin #F7D9C4
- Hair, skin and outfit colours for both are guesses. Please send corrections.

## Reassignment table (mission → giver, why)

The final talk is always with the giver at their own spot. Missions from Steve, Shannon, Mary, Tina and Knox open once you've met that person, after their chapter (`requires_all` = their chapter). Mike's, Cameron's and Shanna's open after Mike's first shift, like every gig. Started or finished missions are grandfathered.

### World Missions (12)

| mission | was | now | why |
|---|---|---|---|
| q_world_srt_unity (Down the Rabbit Trail) | Kit Morales / Devon Pratt | **Mary** | SRT group ride, banner (BWG) |
| q_world_reedy_relay | Devon Pratt | **Mary** | timed trail relay, BWG bearings reward |
| q_world_hampton_relay | Ravi Mercer | **Mary** | bike repair afternoon supply ride |
| q_world_unity_wetlands | Mira Sutton | **Knox** | Unity Park river restoration |
| q_world_unity_welcome | Devon Pratt | **Tina** | family meet-up map |
| q_world_cleanville | June Bell | **Tina** | readying Unity Park for families. Stays at Unity Park because its lore is Unity / Mayberry Park and moving it would scramble in-progress saves. |
| q_world_cleveland_pollinators | Nell Calder | **Shannon** | garden guide for visitors |
| q_world_furman_echoes | Ellis Cho | **Steve** | audio postcard, chime echo (music) |
| q_world_west_end_print | Kit Morales | **Shanna** | neighborhood print exchange, local-history photos |
| q_world_reedy_field_notes | Nell Calder | **Shanna** | field album (archive-flavoured) |
| q_world_fluor_batting | Coach Lena | **Mike** | beginner batting clinic ("I'm bringing the pizza") |
| **q_world_springer_cleanup** (NEW) | none | **Cameron** | Bennett: Cameron's litter cleanup by the Springer St tunnel |

### Rabbit Bucks gigs (26)

| mission | was | now |
|---|---|---|
| q_first_wheels | June Okafor (and Bev) | **Cameron** (Opening logistics) |
| q_bus_loop | Tasha Grier | **Cameron** (visitors on Greenlink) |
| q_saturday_market | Odessa Pike | **Cameron** (Main St market morning) |
| q_courier_sprint | Benji Tran | **Cameron** (Opening deliveries) |
| q_statue_photo_hunt | Grace Holloway | **Shanna** (library photo wall) |
| q_tr_shop_run (Overdue) | Priya / Sam | **Shanna** (a book up the trail) |
| q_mill_memories | Dale Whitlock | **Shanna** (mill village file) |
| q_mural_hunt, now "Mill Walls" | Nico Vance | **Shanna** |
| q_peanuts_at_the_drive | Marcus Bell | **Mike** |
| q_barista_rush | June Okafor | **Mike** |
| q_food_crawl | Tomas Ruiz | **Mike** |
| q_skate_school | Gus Petrakis | **Mike** |
| q_hammock_tour | Ana Beltran | **Steve** |
| q_furman_lake_fishing | Frank Duckett | **Steve** |
| q_ranger_patrol | Carla Ayers | **Steve** |
| q_trishaw_tour | Walt Pruitt | **Shannon** (visitors who'd rather ride) |
| q_tunnel_secret | Sofia Marsh | **Shannon** |
| q_pocket_parks | Nan Whitaker | **Shannon** |
| q_ebike_upgrade | Bev Tolliver | **Mary** |
| q_paperclip_climb | Ray Mabry | **Mary** |
| q_counter_census | Ted Albright | **Mary** |
| q_unity_kids, now "Family Day Scout" | Elena Rivera (and Mateo, Ivy) | **Tina** |
| q_reedy_birds | Hollis Kemp | **Knox** |
| q_jetpack_licence | Lena Sorensen (and Earl) | **Knox** |
| q_pilot_licence | Lena Sorensen | **Knox** |
| q_sightseeing_flight, now "Sightseeing Hop" | Earl Maddox | **Knox** |

Totals: Mary 7, Mike 6, Knox 6, Shanna 6, Cameron 5, Shannon 5, Steve 5, Tina 4.

### Step changes (step counts unchanged, so saved progress stays valid)
- q_tr_shop_run: talk to Sam becomes "eat at Pink Mama's", and the final talk is with Shanna.
- q_unity_kids: the two talks with the invented kids become go_to the playground and splash-pad paths.
- q_jetpack_licence: the talk with Earl becomes "check in at the airfield's flight line".

### Photo requests and the opening
- All 32 photo requests now come from the eight. Asks and thanks were rewritten in each person's role.
- The opening letter and lines are now Cameron's ("— Cameron Campbell, City of Greenville"). Mike says "Cameron said you'd be coming."

### Lines about real people
- They speak only about their public role and real places.
- Invented events stay labelled fictional in each mission's sources note ("the Community Opening", "the repair afternoon", "the batting clinic … does not imply team endorsement").
- Lore cards keep their sources. Lore texts that named invented people were reworded with the same facts.

## Invented characters
- **Removed entirely** (npcs.json, dialogue.json, friends.json): mira_sutton, devon_pratt, nell_calder, kit_morales, ellis_cho, ravi_mercer, june_bell, coach_lena. Their desks keep the same coordinates under neutral names ("Survey table · Unity Park west path", "Outdoor print table · Reedy Riverwalk", "Fluor Field · beginner batting clinic", and so on).
- **Ambient residents (the other 47 npcs.json rows, e.g. Rosa, Hollis, Earl, plus the 6 Bike Taxi drivers and the trolley driver):**
  - They keep their names, chat, friendship and gifts, but give **no missions and no photo requests**.
  - Every quest offer was cut from their conversations: give_quest effects and "want to help?" pitches. Some lines now point to the real giver ("Those licences go through Knox White now…").
  - **Question for Bennett:** keep them as named townsfolk, or demote them to unnamed passers-by too?
- Old saves (content.gd `_b39_cast_migrate`, idempotent):
  - Friendship records with the removed eight move to `save.retired_friends`; they are hidden and raise no errors.
  - A home keepsake they gave stays, renamed "Community keepsake", without the invented name.
  - In-progress missions continue with the new giver. A giver who hasn't had their chapter yet still appears in town while you have their mission active: npc_available already allowed that.
  - Photo requests already taken now go to their new owner.
- Free Play: gigs were never offered through the Accept greeting there, and the later people aren't in town. So the old ambient gigs are no longer startable in Free Play. All rides are free there anyway.

## New: q_world_springer_cleanup "Clean Through the Tunnel" (Cameron)
- **Landmark:** springer_street_tunnel at (43.1, 823.1) is modelled.
- **Why the litter sits at the mouths:** inside the covered span (local |z| < 20 m), `main.ground` returns the Church St embankment top (y ≈ 5.8), not the tunnel floor. So the litter is on the trail at both mouths:
  - "east mouth" (70.85, 833.98)
  - "west mouth" (17.2, 812.95)
  - pieces 22–38 m from the centre
- **Steps:**
  1. Bag the east mouth.
  2. Bag the west mouth.
  3. Photograph the tunnel.
  4. Talk to Cameron at Court Square.
- **Reward:** 400 Rabbit Bucks plus the keepsake "Springer Street Litter Grabber" (no new perk).
- **Difficulty:** the litter count scales with `DIFF.target_mult` via a new step key `"litter_base"` (mission_cleanup.gd `count(sp)`):
  - east 4/5/6, west 5/6/7 by tier (Easy/Medium/Hard)
  - Cleanville has no litter_base, so it is unchanged.
- **Lore:** existing sourced cards only: lore_srt_opening, lore_haynie, lore_srt_rail, lore_srt_length.

## Steve's glasses (B)
- **Cause (found from the Mac renders with main):**
  - Nothing in the game gives Steve a glasses mesh. npcs.json sets face "oval"; npc_body shows face_oval at LOD0 and LOD1; every stand-in uses that builder (concert stage, cutscenes, district crew, finale). There are no 2D portraits or icons, and crowd.gd's random "glasses" face is never applied to npcs.json rows.
  - The "glasses" are the hair-masked atlas swatches. The brows are 0.44–0.55 grey and the fringe underside is a 0.8 lavender-grey band. They only *multiply* by hair_tint.
  - On white hair (Steve and Knox, #F5F3EB) that leaves heavy dark-grey brows under a grey band across the forehead. With the big dark eyes, at stage or cutscene distance it reads as a thick eyeglass frame.
- **Fix (affects every NPC with light hair, including white-haired crowd seniors):**
  - `game/content/npc_tint.gdshader` gets a new `uniform float hair_lift` (default 0, so it is unchanged for everyone else). Hair-masked swatches are raised toward white before tinting.
  - content.gd `_dress` sets it from the hair colour's luminance: `clamp((lum - 0.55) / 0.35, 0, 0.7)`. Dark hair gets 0 (unchanged); white or blond hair gets 0.7.
  - Steve's and Knox's brows end up about 0.87 of their hair colour, and the fringe band about 0.94, matching the hair.
- **Not done:** thinner or higher brows, or a lifted fringe. Both need a glb mesh edit (Codex asset); the colour fix removes the frame read without it.
- **Hardening:** Mike and Knox had no explicit face, so one was seeded from their id. Their current faces (oval, angular) are now written into npcs.json, so they can never roll glasses. check_b39_cast asserts that none of the eight has face_glasses (LOD0 + LOD1).
- **Glasses on other real people:** none set, none rendered.
- **Stills** (Mac M1, Metal, studio light, tools/render_b39_cast.gd; build/b39/cast/):
  - Files: `<id>_face.png` (1.1 m), `<id>_stage.png` (9 m), `<id>_far.png` (45 m, LOD1).
  - Contact sheets: `contact_face.png` / `contact_stage.png`, labelled. Order: row 1 Steve, Cameron, Shanna, Mike; row 2 Knox, Mary, Shannon, Tina.
  - Before / after: the plain files are the 2.17 look; `after_*` (and `after_contact_*.png`) are with hair_lift. Steve's and Knox's brows are now light and the grey fringe band is gone. Dark-haired people are unchanged.

## Ear/hop maximum
- cutscenes.json:
  - Mike's line now ends "Find more and you can hop higher and higher."
  - Steve's drops ", up to 15".
- No other statement in my files. check_b39_cast asserts that no player-facing string matches /up to 15|15 hops|15 jumps|15 in a row/ across 5,607 strings.

## Tiered-place moves (WORLD's destination check, approved by main)
Keys are kept so latched saves still resolve.
- **pizza_earle (Medium):** (267.4, -1947.8), the front walk of the house_victorian at (278.3, -1946.6). WORLD's (272.3, -1947.3) is inside its footprint polygon, so this is 1 m clear. Route about 2.0 km.
- **pizza_overbrook (Hard), now West Mountainview Avenue, North Main:** (359.7, -2716.3), at a house_ranch with the OSM address 124 W Mountainview Ave 7 m away. 204 house kits lie within 300 m. Route about 2.8 km. Text: "5 McHan Street" → "West Mountainview Avenue".
  - Overbrook Road had no house kits within about 590 m.
- **daycare_morrah (Hard), now Shoeless Joe Jackson Memorial Park (Brandon Mill):** place (-2834.3, 399.1); yard centre (-2864.3, 386.1): open, level lawn (rise 0.05 m), and the whole yard is at least 10 m inside the map boundary (29 m clear all round). It was first at (-2894.3, 373.1), 0.1 m from the edge. 16 house kits within 300 m. Route about 4.0 km.
  - Hessie T. Morrah Park is real, but sits in aerial forest with only one open yard.
- check_b39_difficulty's expected Hard text and name were updated to match ("West Mountainview").

## Code edits
- **npc_tint.gdshader:** `hair_lift`, see above.
- **content.gd:**
  - `open_talk(id, chat := false)`: the Accept greeting shows at most 3 offers, plus a **"Just chat"** button into the giver's own conversation, so photo requests, gifts and catch-up stay reachable while they have gigs.
  - `giver_done_line`: one short line for a giver with more than 2 finished missions.
  - `_b39_cast_migrate`.
- **mission_cleanup.gd:** `count(sp)` (litter_base × target_mult).
- **mission_briefing.gd:** "Nell's" observation session becomes "The marked".
- **cutscenes.gd:** a comment only.
- **main.gd:** the pilot-licence message now names Knox, not Lena.
- **Data:**
  - quests, npcs, dialogue, cutscenes, friends, photo_requests and story_places
  - data/npc/{friends,dialogue}.json and data/activities/photo_requests.json re-synced as byte copies (check_b36_social checks that)
- No changes needed:
  - search_index.json has no NPC entries.
  - lifestyle.json has no givers ("Kit Dye" is a product).
- **Requests routed through main:**
  - UI: cutscene_player.gd:303 voice id june_bell → cameron_campbell.
  - RHYTHM: the story_concert.gd:69 audience should exclude story NPCs. It was drawing the real people as unnamed crowd doubles.

## Verification (logs in build/b39/cast/)
- tools/check_b39_cast.gd: **40 passed, 0 failed** (no script errors). It checks:
  - **Who appears:**
    - every giver, talk_to and npc reference, photo request, cutscene actor and speaker is one of the eight
    - the removed eight are gone
    - no ambient conversation gives a quest
  - **Text:**
    - no invented name in 1,682 mission-facing strings (quests, story places, photo requests, cutscenes, the game's briefings, the eight's own lines)
    - no hop maximum anywhere
  - **Gating:** missions unlock by giver and name the chapter they need.
  - **Missions:**
    - all 12 World Missions and 21 reachable gigs start and complete at Easy, Medium and Hard, finishing with a talk_to the real giver in town
    - each pays its tier
  - **Accept greeting:** at most 3 offers, plus Just chat.
  - **Old save** with Kit/Devon friendships, a Kit keepsake, a mid-way SRT mission and a taken photo request:
    - loads and migrates
    - the card names Mary
    - Mary appears and both missions complete
  - **Bodies:** no glasses on any of the eight (LOD0 and LOD1).
  - **Springer:** litter spots are dry, open, off-road, outside the covered span and within 8 m of the route graph; counts are 4/5/6 and 5/6/7.
- Re-runs after all changes:
  - check_b39_difficulty **53/0**
  - check_b35_story **84/0**
  - check_b36_social **76/0**
  - district/tests/check_b36_district **130/0**
- Three other checks needed an update for the reassignment (test expectations only):
  - check_b35_story:216 now expects the after-pizza World Mission to be q_world_west_end_print (Shanna), since Unity wetlands is now Knox's and waits for his chapter.
  - check_b36_social:367 now gives the Liberty Bridge photo to its asker (Knox; it was Hollis).
  - check_b39_difficulty finishes the chapters through Mary's before the SRT mission (it is Mary's now).

## Open
- Older checks that name the removed NPCs will now fail on purpose and need retiring or updating: check_b27_missions, check_b28_neighborhood, check_b30_games, check_b34_cutscenes (opening actor), and render_b27_activities. I did not re-run these.
- Bennett to confirm:
  - Cameron's and Shanna's looks
  - Shanna's pronouns
  - whether ambient named residents stay
- Invented mechanics:
  - "Just chat" on the Accept greeting
  - the giver-gated unlock of gigs (requires_all = the giver's chapter)
  - `litter_base` difficulty scaling
- Rebake: none.

## Bennett decisions (2026-10-06, after CAST finished)
- Shanna Raines uses she/her (npcs.json updated by main).
- Keep all other named townsfolk (names, chat, gifts; no missions).
- Approved: giver-gated gigs, "Just chat" button, difficulty-scaled litter; gigs not startable in Free Play is OK.
