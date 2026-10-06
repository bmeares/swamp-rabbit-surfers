# Checkpoint b33: missions end when they are done

Bennett: "The first mission keeps repeating, but it should end after the first pizza is delivered. After first pizza
is delivered and player comes back to Main St Mike, make it clear the mission is accomplished (victory animation) and
prevent player from starting it again. Make dialog clear that mission is over. Do same for all missions."

## Root cause

`q_mike_pizza` was `"repeatable": true`. `content.gd quest_available()` offered completed repeatable quests by default
(`include_replays := true`), and `start_quest()` erased the id from `save.done` before restarting it. The last step is
"talk to Mike". Talking to him completed the shift, and the same conversation then showed his opening again, with
"Let's work on the project" still offered. It was the only repeatable quest, but the engine path was generic.

## What changed

**Quest data** (`tools/content/patch_b33_missions.py`, idempotent; writes `data/` sources and `game/data/content/` copies)
- `q_mike_pizza`: the shift is now pick up one pizza at Mike's, deliver it to 5 McHan St (`story:pizza_5`), then return
  to Mike. `repeatable: false`, no `batch_size`. The bike (`unlock` + `vehicle_reward`) and 400 bucks are unchanged.
  The description no longer says "come back for another shift".
- Lore: step 0 keeps "Two lanes and a canopy" (`lore_main_trees`). The return step carries "Nine bronze mice" with
  `lore_mice` + `lore_hyatt`, so every card the old four-step shift awarded can still be earned. The Hyatt card is
  also awarded elsewhere. "Not just willow oaks" had no card and was dropped.
- `completed_line` on all 16 story and World Mission quests. This is what the giver says once the mission is over.
  Side quests use a generic line built from the title.
- Mike's dialogue: one pizza; the brief has a `completed:` variant; no "more shifts". His greetings were updated too.
- `tools/build_b32_lore.py`: Mike's lore map now matches the two steps, so a re-run does not assert.

**Engine** (`game/content/content.gd`)
- `quest_available()` never offers a completed quest. `include_replays` is kept for callers and does nothing now.
  `start_quest()` refuses a finished mission and says "“X” is already complete." It never erases `done` any more.
- Legacy saves (`_repair_quests`, once per loaded save in `st()`): a mission that is both completed and active (an old
  replay) is closed. A step index past a shortened quest goes to its last step, so an old mid-shift Mike save goes back
  to Mike. Duplicate `done` entries collapse.
- Dialogue:
  - A giver whose missions are all finished opens with the completed line.
  - Any node that offers, briefs or pitches only finished missions says the completed line instead.
  - Choices that would hand out a finished mission are hidden.
  - `give_quest` never restarts a finished mission.
  - "What should I do next?" after a mission says "That mission is complete. Next up: “…” with …".
  - Dialogue `give_bucks` gifts pay once per node. June's "on the house for a first-timer" coffee could be farmed.
- NPC name tags show "! New mission" or "✓ Mission complete" under a giver's name (`npc_tag_text`, refreshed on start
  and completion).
- `npc_prompt()`: "F to talk with X", "F to talk · new mission with X", or "F to talk · mission complete with X".
- `advance()` on completion: the toast says "Mission accomplished: …". The victory card plays, and a story chapter's
  director scene (`lifestyle.celebrate`) runs after the card leaves instead of competing with it.

**Victory moment** (new `game/ui/mission_complete.gd`, CanvasLayer 9: under pause, over HUD, dialogue and lore notes)
- The card uses the menus theme: a "★ Mission accomplished ★" small-caps kicker, a gold rule and the quest title in
  Fraunces 40 px.
- Reward chips: +N Rabbit Bucks with the HUD coin, vehicle, keepsake and store unlocks, and up to 3 lore cards.
- The giver's thanks. A "Next · <story mission> · meet <giver>" pointer, or "Mission over · free to explore".
- A turning gold starburst over a light scrim, and a CPUParticles2D confetti burst.
- A confirm glyph that follows the last device: pad A, an Enter key cap, or a fingertip. It reuses
  `ui/input_prompts.gd`.
- Timing: 2.8 s, fading by itself. Confirm (A / Enter / Space / Use / click / tap) skips it after 0.4 s. Confirm presses
  are swallowed while the card is up, so the dialogue button under it is never pressed by accident. Completions queue,
  and pause freezes the card.
- Sound: Audio already plays `quest_complete` when `save.done` grows. The card adds a `coin_pickup` chime for the bucks.
  `audio.gd` is not changed.
- Rider (`player.gd celebrate()`, additive): on foot, a double hop with a full spin while the arms wave (the rider's
  `wave` clip as `hold_clip`); on wheels, a double hop. It is visual only, like the tricks. Walking off ends it early.
  It never sets `parked`, because conversations, benches and the director restore their own parked state.

**Journal** (`game/ui/journal.gd`): a new Missions section above Activities lists the main story in order:
- ✓ Complete
- → In progress with step x/y and the current task
- ! Ready · meet …
- ○ locked, with what to finish first

It also shows World Mission and side-mission counts and the side missions in progress or available.
`journal.gd mission_rows(content)` is static, so checks can read it.

## Hooks in files I don't own

- `game/main.gd`, one surgical `if` before the community prompt:
  `if p and content and not photo and content.npc_prompt(p) != "": extra = "\n" + content.npc_prompt(p)`.

## Checks

| check | result |
|---|---|
| `tools/check_b33_missions.gd` (new) | 90 / 0 |
| `check_b30_games.gd` | 62 / 0 |
| `check_b32_progression.gd` | 105 / 0 |
| `check_b32_lore.gd` | 49 / 0 |
| `check_b27_story_guidance.gd` | 22 / 0 (updated, see below) |
| `check_content.py` · `check_world_missions.py` · `check_b27_activity_data.py` · `check_b32_lore.py` | all pass |

`check_b33_missions.gd` covers:
- The Mike data.
- Accepting the job through dialogue, picking up one pizza, delivering at 5 McHan, and returning to Mike: the
  quest completes, pays 400 bucks and the bike, and the victory card is up with title, bucks, bike, lore and the next
  pointer. The rider celebrates.
- Mike's line is the completed line and the job is no longer offered. Confirm dismisses the card without clicking the
  dialogue away, and the chapter scene follows.
- `start_quest` refuses, the tags and prompt say mission complete, and guidance moves on.
- Legacy replay and mid-shift saves are repaired.
- Each of the 42 quests completes with a victory card and cannot restart.
- With everything finished, a walk of every reachable node of every giver's conversation never restarts a mission,
  and every giver's opening says it is over.
- Gifts pay once, and the journal mission log works.

Run it with `XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b33_missions.gd`.

Updated expectations (the old behaviour is what Bennett asked to remove):
- `check_b27_activity_data.py`: Mike's step count is now 2 (was 4).
- `check_b27_story_guidance.gd`: "Mike remains replayable" became "Mike's finished pizza run is not offered again" and
  "his dialogue no longer offers the finished job".

These older checks fail on stale expectations unrelated to this round (I did not run them before my changes):
- `check_story_overhaul.gd` reads the quiz `correct` key that b30 removed.
- `check_first_five.gd` fails to compile: PerfTelemetry is not available to a `-s` script at load.
- `check_b27_missions.gd` expects Tima's tabletop layout activity, which b30 removed; the run then hangs until the timeout.

## Open items

- No rendered still yet. The Mac lock (`/tmp/srs-mac.lock`) was held by another agent for the whole round. The new
  check writes `build/b33-qa/b33_mission_accomplished.png` with `-- --render` (1280x800) on a machine that can draw.
- The card's 2.8 s and the following chapter scene (about 6 s plus the reward panel) are long together on story
  chapters. If it feels slow, shorten the director scene for chapters that already had the card.
- Practice runs (World Missions → Practice, district clubs) stay replayable by design. They say "Practice complete ·
  story rewards stay unchanged" and never show the victory card.
