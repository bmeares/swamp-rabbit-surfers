# Checkpoint b35: story order, Tina, Knox's final chapter, the finale, and gigs

Bennett's requests:
- the new chapter order;
- "Tina", not "Tima";
- Knox White as the final and hardest mission;
- a finale cinematic of real Greenville;
- community missions as Rabbit Bucks gigs after Knox;
- a Swamp Rabbit ear for each chapter;
- the `story_state` API.

## Story order: Mike, Steve, Shannon, Mary, Tina, Knox

- Data: `tools/content/patch_b35_story.py` is new and idempotent. It writes the `data/` sources and the
  `game/data/content/` copies, then asserts that the two are byte-identical.
  - `q_mary_parade` now requires Shannon, `q_tima_daycare` requires Mary, and `q_knox_district` requires Tina.
  - Knox's `requires_all` is now only the five chapters. The World Missions are no longer a gate.
  - In quests.json, Mary's entry moved ahead of Tina's, so file order is story order.
  - Each chapter has `chapter: 1..6`, and Knox has `final: true`. The NPC `requires` values follow the same order.
- Code: `content.gd` has `STORY_CHAIN`, `FINAL_CHAPTER`, `is_chapter()` and `chapter_number()`.
  - `next_mission()` walks the chain in order. It no longer picks the first `story` quest in the dictionary, so a
    World Mission is never offered as "next".
  - `mission_text()` and `story_marks()` use `next_mission()`.
  - The mission card shows "Final chapter · …" for Knox.
- Dialogue and cutscenes now say who sent you, in the new order:
  - Shannon sends you to Mary ("I told her you can lead a crowd").
  - Mary sends you to Tina.
  - Tina opens with "Mary recommended you", then sends you to Knox.
  - The greetings and dialogue starts for Mary, Tina and Knox are rewritten to match.
  - Knox's old greeting carried a biography ("my first major project… more than thirty years as mayor"). It is now
    "everyone I talk to mentions you… one last thing", with no biographical claims.
- Old saves are never sent backwards:
  - A save that finished Tina but not Mary gets Mary next, then Knox.
  - Cutscene lines can carry `if_done` or `unless_done` (`cutscenes.gd line_ok`). A migrated save is never sent to a
    friend it already helped. For example, Mary's post scene sends a save that already finished Tina straight to Knox.
  - A save that was mid-Knox is migrated once by `_repair_quests` (marker `v: 35`) to the new six steps. Finished work
    is kept and the new stages before it are skipped: old step 0→0, 1–3→3 (the bunting climb), 4→5 (talk to Knox).
    Stale route or activity state is cleared.
  - Every in-progress or finished quest is grandfathered.

## Tina

- Every visible string says Tina: the name, greetings, dialogue, cutscenes, quests and lore. The check greps all of
  that content for "Tima" and finds none.
- The ids stay `tima_belge` and `q_tima_daycare`, so saves keep working.

## Knox: the final chapter, six stages

`q_knox_district` uses the existing frameworks. Every stage is its own quest step, so a finished stage stays
finished. Every round retries for free.

| # | stage | skill from | framework |
|---|---|---|---|
| 1 | **Round up the opening crew**: a timed ride from the Bohemian site to five stops. Mike's pizza → Steve's stage → Shannon on Main St → Mary's float → Tina's daycare. Bronze is 300 s, Silver 215 s and Gold 165 s. Menus pause the clock, and a missed time only means riding it again. | riding (Mike, Mary) | `timed_route` (world_missions) |
| 2 | **Opening supplies**: picked up at Tina's daycare, where the ride ends, and delivered to the Bowater site | guided delivery (Mike, Tina) | `deliver` |
| 3 | **Build the Riverfront Commons**: the existing build | building (Tina) | `build` arena |
| 4 | **Hang the opening bunting**: a climb of 18 stones of 1.8 m, against Shannon's 12 of 2.1 m. It rises 0.6 m per stone to about 10.6 m, three stones bob, and there are four strings to catch. A fall drops you to the lawn and caught strings stay caught. | hops (Shannon) | `hop` arena |
| 5 | **Play opening night with Steve**: the concert again. The stage sign reads "COMMUNITY OPENING NIGHT". | crowd and stage (Steve) | `concert` |
| 6 | **Talk to Knox** → victory card ("★ Final chapter complete ★") → the "Welcome home" scene → the finale | | `talk_to` |

The stencil and walking-route steps were removed, because the stencil leaned on the print workshop, which is now a
gig. Their lore moved to the new steps. Opening night's lore card repeats a real fact about Fall for Greenville in
1982.

**Staging**
- Knox's pre scene ("The final chapter") gathers June, Mike, Steve, Shannon, Mary and Tina in an arc around the
  rider. Each friend says one line. Knox lists everything the player did ("You fed neighbors, played the stage…"),
  and then June and Knox say "one last thing".
- The post scene "Welcome home" gathers the whole crew and hands over the last ear: "From all of us: one more Swamp
  Rabbit ear."
- In `cutscenes._cast`, more than four actors now stand in an arc.
- Facing fix (b34 bug, seen on the Mac): stand-ins and the speaker faced away from the camera. NPC models face −Z, as
  `content._wander` already assumes, so `_face` now uses `atan2(-d.x, -d.z)`.
- Floating name tags hide while any scene plays (`content._fade_tags`).

**Journal and card**
- Story rows read "Chapter 1 · …" through "Final Chapter · The Next Falls Park Chapter".
- The victory card kicker is "★ Final chapter complete ★" for Knox and "★ Gig complete ★" for a gig.
  `mission_complete.gd` reads `entry.kicker`.
- After the finale, the panel says "The story is complete! … Rabbit Bucks gigs are open now" (`lifestyle._show_reward`
  for `final`).

## Finale (`cutscenes.json` "finale", `content/cutscenes.gd _play_tour`)

**Flow**
- Card → post scene → finale. The post scene stays in black straight into the finale, so there is no gameplay flash.
- The finale is a camera tour through black cuts. Before each cut is revealed, the world streams round the look point
  (`ring_progress` ≥ 0.98 or 8 s), because streaming follows the camera.
- The camera glides from `from` to `to` (smoothstep). Its height is measured from the higher of the ground under the
  camera and the ground under the look point.
- The rider is never moved and stays parked. The camera, the parked state and the time of day are restored at the end.
- A night or dawn finale borrows late-afternoon light (17:24) for the tour, and the clock is restored afterwards.

**Audio and text**
- Knox's lines are **subtitles only**: `show_line(..., voice=false)` plays no babble blips.
- The music is `greenville.mp3` on the Music bus. It swells from −34 dB to −7 dB over 5 s and fades over 3 s at the
  end.

**Shots**, every fact sourced from an in-game lore card:

| shot | place | Knox |
|---|---|---|
| 1 | Reedy River Falls from the east overlook (`falls_district.json` V02) | a four-lane highway bridge over the falls for more than forty years (Camperdown Bridge, 1960–2002) |
| 2 | the Liberty Bridge and falls from the lower pool (V05 / V06) | taken down in 2002; Falls Park and the Liberty Bridge, a bridge just for people |
| 3 | S Main St on its centerline, tree-lined | four lanes cut to two in the 1970s, with trees and wide sidewalks |
| 4 | the Peace Center from Broad St | opened in 1990 on old factory land by the river |
| 5 | the Auro Bridge from its trail approach | the Swamp Rabbit Trail: an old railroad, about 22 miles |
| 6 | Unity Park aerial: the river, Honor Tower and the skyline | opened in 2022, took in Mayberry Park (1925), a long-promised park made whole |
| 7 | the **Unity Park splash pad**, with 6 kids running and hopping round the jets | "the best sound in Greenville" |
| 8 | the Hughes Main Library on Heritage Green | free and open to everyone, with museums next door |
| 9–10 | the Falls from above the downstream bank, then up close from the rocks below the Liberty Bridge | "Greenville is special because it builds for people…" / "Thank you for helping build it, neighbor." |

- The splash pad is the real Unity Park one. Falls Park has none. The jet timer is reset so the jets run during the
  shot. The kids are spawned `npc_body` child stand-ins and are freed afterwards.
- Credits over the dimmed falls: "Swamp Rabbit Surfers · Thanks for playing." and "Keep exploring · … Rabbit Bucks
  gigs … Swamp Rabbit ears still hidden out there."
- Hold Esc, B or the pill to skip. Confirm, a tap or A moves to the next shot. Back is never paused.
- Shots were found with the new `tools/render_b35_finale.gd` (`--shots=… --t=0,1`). The candidate sheets are in
  `build/b35-story/shots1/`, `shots2/` and `shots3/` (`--rider=` stands the rider at Knox's site, as in play).

## Rabbit Bucks gigs (community missions)

- Every quest outside the chain is a gig, including the World Missions. `content.gig_locked()` keeps a gig closed in
  a Story slot until `story_complete()`.
  - A gig that is already in progress or finished in an old save is kept.
  - Free Play is not gated.
  - Locked reason: "Opens after the final chapter with Knox White."
- Before Knox:
  - A gig giver shows no tag.
  - The giver's opening line adds "Once the Community Opening wraps up, come back and see me: I'll have a paying gig
    for you."
  - No button hands out a locked gig.
  - The World Missions board marks them "After the final chapter" and explains why.
- After Knox:
  - Tags show "$ Rabbit Bucks gig" and the prompt says "F to talk · Rabbit Bucks gig".
  - The mission card names the nearest gig and its pay: "Rabbit Bucks gigs · optional / June Okafor has a gig: “First
    Wheels” for 100 Rabbit Bucks. Or just explore."
  - The journal has a "Rabbit Bucks gigs" section (GIGS n / 36) with "+N Rabbit Bucks" on each open gig.
- There is no new currency: the gigs pay the existing `reward_bucks`.

## Ears and the story_state API

- `content.advance()` calls `get_tree().call_group("rabbit_ears", "grant", quest_id)` on the first completion of each
  chapter. The card shows a "★ Swamp Rabbit ear" chip.
  - The post scene mentions the ear: Mike's "for luck… you'll hop again in midair", then Steve, Shannon, Mary (from
    Santa), Tina (from the sandbox) and Knox (from all of us).
  - The wording stays vague ("more spring"), because EXPLORE owns the hop rule.
- The content node is in the group `story_state`:
  - `is_free_exploration()`. `free_roam_block()` returns the reason when it is false. It is false for:
    - no rider, a title screen, a menu or panel (`ControllerUI`), a conversation, a cutscene, the director, or the
      victory card;
    - being inside a building, the concert or parade set, a mission round, an activity panel or a running route;
    - an accepted story chapter, photo mode, or a selected explore minigame.
    - An accepted side gig with no round running counts as free roam.
  - `story_complete()`.
  - `active_mission_summary()`: the `ui/mission_guide.gd` keys `{id, title, giver, objective, step_text, progress,
    progress_label, state}` plus `chapter`, `final` and `gig`. `step_text` reads "Chapter 2 · Step 1 of 2" or "Final
    chapter · Step 3 of 6".

## Files

- **Data:**
  - `data/activities/quests.json`, `data/activities/cutscenes.json`, `data/npc/npcs.json` and
    `data/npc/dialogue.json`, plus their `game/data/content/` copies.
  - `tools/content/patch_b35_story.py` is new.
- **Code:**
  - `game/content/content.gd`, `cutscenes.gd`, `lifestyle.gd`, `world_missions.gd`, `mission_briefing.gd` and
    `story_concert.gd`.
  - `game/ui/cutscene_player.gd` (the `voice` flag and `set_dim`), `journal.gd` and `mission_complete.gd`.
  - No shared-file edits: main.gd is untouched.
- **Checks:**
  - New: `tools/check_b35_story.gd`, `tools/render_b35_finale.gd` and `tools/b35_parse.gd` (a compile probe with
    autoloads).
  - Updated for the intended changes: `check_b27_activity_data.py` (Knox has 6 steps and 5 requirements),
    `check_b27_story_guidance.gd` (order; Knox straight after Tina; gigs after the final chapter),
    `check_b30_games.gd` (4 hops; Knox's build is step 2) and `check_b32_lore.gd` (gigs need a finished story).
  - `check_first_five.gd`: its giver pick now uses `quest_available`. It still fails to compile under `-s`, a
    PerfTelemetry problem from before this round.

## Verification

Linux headless, each run with its own `XDG_DATA_HOME`:

| check | result |
|---|---|
| `check_b35_story.gd` (new) | 70 passed, 0 failed |
| `check_b33_missions.gd` | 90 / 0 |
| `check_b34_cutscenes.gd` | 39 / 0 |
| `check_b27_story_guidance.gd` | 24 / 0 |
| `check_b30_games.gd` | 62 / 0 |
| `check_b32_lore.gd`, `check_b32_progression.gd` | 0 FAIL |
| `check_content.py`, `check_b27_activity_data.py`, `check_world_missions.py`, `check_b32_lore.py` | pass |

`check_b35_story.gd` covers:
- **Data:** the order and requires, Knox's stages, and no "Tima".
- **Gating on a fresh story:** gigs locked with a reason, the giver line, no locked button, and World Missions
  locked.
- **The chain:** all six chapters in order, with Tina waiting for Mary and Knox waiting for Tina. One ear per
  chapter, all six in order. Knox's card shows the kicker, the ear and the gigs pointer.
- **After the story:** gigs open with the $ tag, the mission card and journal show them, a gig plays with its card,
  and the `story_state` gating and summaries are checked.
- **Legacy saves:** the Tina-before-Mary save, kept gigs, and the mid-Knox migration.
- **Knox played stage by stage:** the timed ride ridden checkpoint by checkpoint, the pickup at the daycare and the
  delivery, the bunting climb collected, Use near Steve starting opening night, and the concert passed.
- **The finale:** every shot then the credits, the kids spawned and freed, the rider unmoved and riding again, the
  camera restored, and the finale recorded.
- **The real chain:** card → post scene with 7 actors → finale in black → skip → story-complete panel.

**Mac (M1, Metal, Forward+)**: `-- --render`. Stills are in `build/b35-story/stills/`:
- Knox's chapter: `knox_00_start_marker`, `knox_pre_00/01/06/09` (the crew gathered, facing the camera),
  `knox_02_commons_build`, `knox_03_bunting_climb` and `knox_opening_night`.
- The finale: `finale_01_falls` … `finale_10_falls_close` and `finale_11_credits`.

## Cache rebake

None. No world or asset data changed.

## Open issues

- **The timed crew ride is tuned on paper:** about 1.4 km at bike speed is roughly 150 s, against a 300 s Bronze.
  Silver and Gold need a real ride on the Deck to confirm.
- **The bunting climb's gaps** (edge gaps under 2 m, a 0.6 m rise against a 1.2 m jump) are checked by data only. The
  headless check collects the strings directly, so a hand play is worth doing.
- **Name tags in the stills:** the stills come from a check that drives the steps directly, so the name tags of
  resident NPCs show in the stage stills. The pre-scene stills were taken before the tag fix. Tags hide in scenes now.
- **World Missions are gated as gigs, following "all non-story quests".** If Bennett wants the district stories
  available mid-story, the fix is one line: `is_gig` returns false for `world_mission`.
- **Ear wording:** EXPLORE owns the hop rule. The lines say ears "add a little spring" and that gathering enough of
  them lets you "hop again in midair".
- **A pre-existing warning:** `ground_ray.gd intersect` "Vector3 cannot be normalized" from `content._wander` shows in
  long headless runs. It is not from this round.
