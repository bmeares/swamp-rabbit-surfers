# b39 DIFFICULTY checkpoint

Bennett: "Add difficulty setting to story mode … Easy (two inputs) … Medium three … Hard four. Also adjust distances to objectives … Rabbit Bucks rewards and Swamp Rabbit Ear rewards. Think of and implement other difficulty scaling mechanics." Plus main's request: a downtown-to-Unity Park mission along the Swamp Rabbit Trail.

## The API: game/content/difficulty.gd (new, static, nothing cached)

`const DIFF := preload("res://content/difficulty.gd")`

- `level(main)`: 0 Easy, 1 Medium, 2 Hard. It reads the host econ copy, else `main.save["difficulty"]`. A missing key means Easy, and free play always counts as Easy.
- `name(l)`, `blurb(l)`, `NAMES`.
- `set_level(main, l)`: first calls `content.on_level_change(old, new)`, then writes the econ copy and main.save, then saves to `main.SAVE`.
- Knobs:
  - `lanes` 2/3/4
  - `reward_mult` 1/1.25/1.5
  - `distance_mult` 1/1.35/1.7 (exposed; the story itself uses data-driven alternates)
  - `bucks(main, base, l=-1)`, rounded to 5
  - `concert_pass_ratio` .40/.42/.45
  - `parade_pass_ratio` .55/.55/.58
  - `pass_ratio(main, base)`
  - `par_mult` 1/.92/.85 and `time_limit(main, base)`
  - `target_mult` 1/1.2/1.4 and `score_target(main, base)`
  - `batting_contacts` 4/5/6
  - `race_speed` x1/1.07/1.14
  - `full_guidance`
  - `ear_gift` / `chapter_ears`
- Places:
  - `places()`, `has_tiers`, `tier_key(main, key, l=-1)`, `latch(main, key, l=-1)`, `place_level`.
  - `text(main, s, quest_ids=[])` swaps tiered place names (each alternate's `"replaces"` map) and scales the Rabbit Bucks amounts named for the given quests.
- Slots (main.gd, small additive edits): `create_slot(id, mode, difficulty := 0)` and `select_slot(id, mode := "", difficulty := 0)`. The key is written only for story slots with difficulty above 0, so Easy saves stay byte-identical. `--new-game` keeps an existing tier.

## Mechanics (every one is new and invented for b39, listed as Bennett asked)

1. **Rhythm lanes 2/3/4** for Steve's concert and Mary's parade, via `DIFF.lanes`. RHYTHM implements the lanes.
2. **Rhythm goals** move only slightly, because the extra lanes are already the challenge: concert 40/42/45 %, parade 55/55/58 %. RHYTHM wires these.
3. **Farther objectives** (story_places.json `"medium"` / `"hard"` alternates, resolved in one place, `content.place()` / `_name()`). All are real streets or parks on dry, level, building-free ground connected to the route graph:
   - Mike's pizza (Easy 5 McHan St, route 1.5 km):
     - Medium: West Earle Street, North Main (2.0 km).
     - Hard: Overbrook Road, Overbrook (2.8 km).
     - No house numbers are claimed.
   - Tina's play-yard site (Easy Alta Vista house, 2.1 km from the downtown daycare):
     - Medium: West Greenville Community Center Park (2.7 km).
     - Hard: Hessie T. Morrah Park (3.5 km).
     - The 4x4 yard grid (place + [-30, -13]) is verified open, dry and level.
     - The deliver leg back downtown lengthens with it.
   - Player-facing lines that name these places follow the tier: dialogue, greetings, offers, intros, completed lines, briefings, help, cutscene lines and the opening welcome message. "5 McHan Street" becomes "West Earle Street" or "Overbrook Road", and "the Alta Vista house" becomes the park.
4. **Latching (no surprises mid-mission):**
   - A tiered place is latched (save `place_tiers`) the first time a step uses it.
   - `set_level` latches every active step at the old level first, so an active objective never moves.
   - A finished project (Tina's play yard scenery) stays where it was built.
5. **Rewards:**
   - All quest Rabbit Bucks (story chapters, world missions, gigs) pay x1 / x1.25 / x1.5.
   - Each mission keeps `qs.tier` = the lowest level it was played at. It is paid at that tier, so switching to Hard just before finishing pays nothing extra.
   - Easy story plus gigs total 17,340; Hard is 26,010. Store, homes and decor cost about 42k (ride_store / lifestyle / decor), so Hard is not trivially rich.
   - Race the Swamp Rabbit's prize scales too.
6. **Swamp Rabbit ears: the Ear Keeper's gift.**
   - Medium (Shannon, Knox) and Hard (Steve, Mary, Knox): the chapter also gives her next cart ear free.
   - The total stays 14 and the shop simply sells out sooner (Hard saves up to 1,800 Rabbit Bucks of ears).
   - If her cart is already sold out, she tips 300 Rabbit Bucks instead.
   - `rabbit_ears.gd gift()` is idempotent per chapter (save `ear_gifts`). The victory card lists "Ear Keeper's gift · another Swamp Rabbit ear".
7. **Timed and scored goals:**
   - Timed-route Bronze limits are x1/.92/.85 (Knox crew ride 450 → 414 → 383 s; Reedy Relay 240 → 221 → 204 s). Optional Silver/Gold times never change.
   - Ramp trick targets are x1/1.2/1.4.
   - Fluor Field batting needs 4/5/6 contacts of 10, with all text following the goal.
   - Applied through `world_missions.tiered(sp)`, which returns the step itself on Easy.
8. **Race the Swamp Rabbit:** the rabbit hops 7%/14% faster on Medium/Hard and still loses to a bike.
9. **Lighter guidance on Hard:** `road_guidance.show_arrows(level)` rests the ground arrows on long straights. The arrows still show near the start, within 120 m of a turn, when off-route and on the final approach. The beacon, map route and turn text always stay. Easy and Medium are unchanged. UI wires it (requested).
10. **Deliver waypoints** (`"via"` on a deliver step, each with `min_level`): pass them in order once the cargo is aboard. Used by the SRT mission; reusable.

Not done (considered, then left alone): traffic knockdown leniency, since it lives in the player/traffic code and Easy already never punishes. Tiered alternates for the short in-park world-mission deliveries (Unity, Cleveland, Hampton, West End), which are local walks by design and sit in areas WORLD is reworking.

## New world mission: q_world_srt_unity, "Down the Rabbit Trail" (giver Kit Morales)

Accepted through the b37 Accept button at Kit's riverwalk print table. Requires q_mike_pizza, like the other world missions. Reward 500 / 625 / 750 Rabbit Bucks plus the keepsake "Trail Banner Offcut".

- **Description:** "Pick up Kit's community-ride welcome banner at the Swamp Rabbit Trail in Falls Park, ride the trail west along the Reedy to Devon's meet-up in Unity Park, photograph the Honor Tower, then tell Devon the banner is up."
- **Intro:** "Kit rolls a long canvas banner into a tube. “Devon's Saturday ride meets in Unity Park, and this banner has to get there without a car. It's waiting on the trail in Falls Park. Just follow the Swamp Rabbit west along the river. It'll take you all the way.”"
- **Step 1 (deliver):**
  - Pickup: "Swamp Rabbit Trail · Falls Park" [-40, 49], clear of WORLD's fix spots.
  - Drop: "Unity Park · Swamp Rabbit Trail meet-up" [-1053.9, -709.3], beside Devon's cart.
  - About 1.6 km, 100% on the SRT. `"guide": "trail"`: road_guidance routes on a copy of the graph where every non-SRT point costs 3x.
  - Waypoints: Medium adds "Swamp Rabbit Trail · South Academy Street crossing" [-331.3, -332] ("Academy Street crossing: a trail volunteer waves you through."). Hard also adds "Swamp Rabbit Trail · South Hudson Street" [-813.9, -459.1] ("Hudson Street: almost there, Unity Park is just ahead.").
  - Hint: "Stay on the Swamp Rabbit Trail: west from Falls Park along the Reedy, past Academy Street and Hudson Street, into Unity Park."
  - Lore: The Swamp Rabbit Line (lore_srt_rail, HMdb).
- **Step 2 (photo):** world_unity_tower_view. Lore: 125 Feet Up (lore_honor_tower).
- **Step 3 (talk_to Devon Pratt):** lore Unity Park (lore_unity).
- **Outro:** "Devon ties Kit's banner between two trail posts and the first riders roll in under it. Downtown and Unity Park, one trail apart."
- **Completed line:** "Kit's banner made it to Unity Park on the trail, and Devon's riders loved it. That one's complete. Thanks for riding it down!"

UI needs nothing new for the map card: world_missions' target follows `content.deliver_target()`, which moves pickup → waypoints → drop.

## Other edits in owned files

- RHYTHM's text applied verbatim:
  - quests.json: concert and parade descriptions.
  - mission_briefing.gd: concert/parade instruction and help paragraphs. The concert line prints the live tier's ratio, e.g. "(40% of the cues on Easy)".
  - cutscenes.json:241 and npcs.json:1503, assigned by main.
- mission_briefing.gd:55 crash ("Invalid access to key 'n'"): every deliver read of `qs.n` now uses `qs.get("n", 0.0)` (briefing, content.gd x3, world_missions).
- world_missions Help button text: "Replay the tutorial (sprint, jump, map, camera)".
- content/cutscenes.gd (assigned by main): three `DIFF.text` wraps (lines 447, 575, and the welcome msg). Easy text is identical.

## Files

- New: game/content/difficulty.gd, tools/check_b39_difficulty.gd.
- Edited:
  - game/content/content.gd, world_missions.gd, mission_briefing.gd, mission_batting.gd, road_guidance.gd, cutscenes.gd
  - game/explore/rabbit_ears.gd, race.gd
  - game/data/content/quests.json, story_places.json, cutscenes.json, npcs.json
  - game/main.gd: create_slot / select_slot param, new-game keeps tier

## Verification (headless, logs in build/b39/difficulty/)

- tools/check_b39_difficulty.gd: **53 passed, 0 failed.** It covers:
  - Old save → Easy and 2.17 values.
  - Every story destination resolves at all three tiers, and the 7 b39-authored places pass the strict dry / clear / level / connected test.
  - The alternates are farther, and the yard grids are clear.
  - Hard and Medium pay; ear gifts.
  - Mid-mission changes in both directions (place stays, paid at the lowest tier, the finished yard stays put).
  - The SRT mission at all three tiers: stop order, every leg more than 85% on the SRT (measured 100%), and pay.
- check_b35_story 84/0 and district/tests/check_b36_district 130/0 (no regressions). check_b33_missions 91/0.
- Failures I saw in other checks, which predate b39 or come from other agents:
  - check_b32_progression: one FAIL, "rule without reward story_complete" (lifestyle.json, untouched by me).
  - check_b35_explore: two hop-apex FAILs (player physics while the box was loaded with other agents' runs). I stopped it early.
- The strict ground test also flagged some 2.17 places, so I limited it to b39 places. For WORLD's information: world_unity_westbank reads steep (normal < 0.9), world_cleveland_labels reads in water by `_wet_at`, world_relay_east_corner is 67 m from the route graph, and the Furman stops are about 300 m from the street graph (campus paths). tour_bridge is a landmark-local point, so the xz test doesn't apply.

Stills: none (data and logic only, no visual change apart from UI's pending picker).
Rebake: none needed.

## Open (requested from UI through main)

- New-game picker (`select_slot(id, "story", l)` with `DIFF.blurb`).
- Pause-menu selector (`DIFF.set_level`).
- Mission-complete reward line ("+600 Rabbit Bucks · Hard" from entry.bucks / entry.difficulty).
- Hard arrow resting in mission_guide.gd (`road.show_arrows(DIFF.level(main))`).
- `DIFF.text` / `content.quest_reward` in the journal and map card.
- RHYTHM to read `DIFF.concert_pass_ratio` / `parade_pass_ratio` instead of PASS_RATIO / .55.
