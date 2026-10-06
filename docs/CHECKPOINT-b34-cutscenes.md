# Checkpoint b34: opening and story cutscenes

Bennett: "Add an opening animation explaining why you are here and welcoming you to Greenville (similar to Animal
Crossing). This cutscene plays out before fading and transitioning to the first mission (giving world time to load).
Need more cutscenes that progress the story before and after missions."

The scope was cut mid-round to ship quickly. This round has the opening and pre/post scenes for the six main story
chapters. It does not have Mac stills, journal replay, or scenes for the World Missions.

## Story

The arc is "the Community Opening", which already ran through the quests. You are a newcomer. June Bell is fictional
and was already the "neighborhood volunteer" giver. June welcomes you, and every chapter adds one piece to the
opening. Each scene's last line hands you to the next giver, matching that giver's existing greeting ("Mike says
you've got rhythm", "Shannon recommended you"). The finale brings June and Mike back: "Welcome home, neighbor."

| scene | where / when | beats |
|---|---|---|
| opening: cards | over the loading screen, on the painted Falls still with a slow drift | "Greenville, South Carolina: a city that grew up beside a waterfall on the Reedy River" · "Somebody new is moving to town" · a letter from June: the Community Opening, "meet me on Main Street, look for the clipboard" |
| opening: world | Main Street beside Mike, after loading. A crane shot down to June. | June welcomes you, jokes about being a welcome committee of one plus a clipboard, explains why you're here, and points to the falls down the hill. She introduces Mike. Mike hands you the bike and the 5 McHan pizza. June: "Welcome home!" |
| post:q_mike_pizza | after the victory card | Mike: "you met a whole street", Steve is rehearsing for the opening |
| pre/post:q_steve_concert | Steve | a song for the opening → Shannon has visitors coming |
| pre/post:q_shannon_tour | Shannon | lead visitors through Falls Park → Tina needs someone dependable |
| pre/post:q_tima_daycare | Tina | childcare so families can come → Mary needs a parade rider |
| pre/post:q_mary_parade | Mary | streets for everyone → the mayor has one last plan by the river |
| pre/post:q_knox_district | Knox and June / Knox, June and Mike | Falls Park came back because people believed in the river; the last line on June's clipboard → "the Community Opening is open", welcome home |

Real people (Steve Eager, Shannon Lavrine, Tina Belge, Mary McGowan, Knox White) speak only in the roles the game
already gives them. The scenes add no biography. The Greenville facts used are that the city grew up at the Reedy
River falls, and that Falls Park was a neglected stretch of river before it came back.

## How it's wired

- Data: `data/activities/cutscenes.json`, copied to `game/data/content/cutscenes.json`. Scenes are keyed `opening`,
  `pre:<quest>` and `post:<quest>`. Lines have `speaker` (an npcs.json id), `text`, and optional `anim`, `shot` and
  `story_only`. A scene can list extra `actors`.
- `game/content/cutscenes.gd` (`main.cutscenes`) sequences the scenes:
  - Records seen scenes in `save.cutscenes_seen`. Every scene plays once.
  - Casts each speaker as the resident already standing nearby, or as a stand-in body (`content.npc_body`, the same
    models) placed beside the rider and freed afterwards.
  - Uses its own Camera3D: over-the-shoulder shots with a wall ray, plus a crane opener. Restores the previous camera
    at the end.
  - Parks the rider.
  - While a scene plays in the world, it lends its root to the story director (`director.borrow/release`). Everything
    that already waits for a director scene waits for it too: HUD prompts, the guide, lore notes, events, onboarding
    and `ControllerUI.blocks_gameplay()`.
- `game/ui/cutscene_player.gd` handles presentation (CanvasLayer 30):
  - Letterbox, a dialogue box in the menus.gd theme with a gold name plate, typewriter text and a blinking caret.
  - A paper letter card, and a Ken Burns backdrop.
  - A procedural 70 ms "babble" blip, pitched per speaker, on the UI bus. It is generated in the script, so
    `audio.gd` is unchanged.
  - Fades, and a "Hold Esc / Hold B / Hold to skip" pill. It holds 0.9 s, and the pill fills as you hold. A mouse or
    finger can press and hold the pill.
  - Confirm advances, or finishes a line still typing. Confirm is A, Enter, Space, F, a click or a tap.
  - Esc, B and Start are consumed while a scene is up, so they never open pause or Back.
  - It also updates from `SceneTree.node_added` and the `loading_tick` group. The typewriter and drift keep moving
    while the world build blocks the main thread, and menus.gd's force_draw presents them.
- `main.gd`:
  - `begin()` starts the opening right after `show_loading()` when the save has `new_slot`. It does not start it for
    `--launch-smoke-test` or `--no-opening`. Loading a save never has `new_slot`.
  - `_ensure_cutscenes()` creates the node, and `_start()` calls it.
  - While a scene is active, `_process_body` hides the HUD and returns before the pause, map and use handling.
- Opening flow:
  1. The cards play. Each auto-advances after about 9 to 12 s, so they still move on under a blocked load.
  2. If the cards finish before the world is ready, "Greenville is getting ready" shows with the load bar.
  3. The world lines start when `world_ready and not begin_pending` and 3D is enabled. The backdrop dissolves into
     the live street.
  4. The final fade waits until `World.ring_progress(rider, 100 m, glbs)` reaches 1, or 12 s pass.
  5. `start_quest("q_mike_pizza")` runs, so the bike is lent and the guide points at the pickup. Then it fades in.
  - Skipping jumps to step 4, so a skip still never lands in a half-loaded street.
  - In a Free Play slot, the Mike lines and the quest are dropped.
- `content.gd`:
  - `open_talk` plays a due `pre:` scene first, then opens the giver's dialogue.
  - `start_quest` skips the director's 6 s intro caption when a scene already set the mission up.
  - In `advance`, a story chapter with an unseen `post:` scene runs: victory card → director queue
    (`enqueue_cutscene`) → scene → `lifestyle._show_reward`. Chapters without a post scene still use
    `lifestyle.celebrate`.
  - The director waits until the conversation is closed, so the giver's completed line is read first and the UI never
    overlaps.
- `story_director.gd`: adds `borrowed`, `borrow()`, `release()` and `enqueue_cutscene()`. A Back from ControllerUI on
  a borrowed panel aborts the scene.

## Checks (Linux headless, isolated XDG)

| check | result |
|---|---|
| `tools/check_b34_cutscenes.gd` (new) | 39 / 0 |
| `check_b33_missions.gd` | 92 passes, 0 FAIL, exit 0 |
| `check_b33_deck_ui.gd` | 0 FAIL, exit 0 |
| `check_b27_story_guidance.gd` | 0 FAIL, exit 0 |
| `check_content.py` | ALL OK |
| 600-frame boot | exit 0, 0 script errors |

`check_b34_cutscenes.gd` boots a new story slot through the real `start_slot` → `begin()` path. It covers:
- The opening starts before `world_ready`.
- Confirm finishes the typewriter, then advances.
- The world beats start only after loading.
- The scene has its own camera, the director holds the panel, and gameplay is blocked.
- June and Mike are cast.
- Holding Esc skips and never opens pause.
- The opening ends in `q_mike_pizza` accepted, with the camera, parking and director restored and the stand-in freed.
- Completing Mike shows the victory card, then the post scene, then the reward panel.
- Talking to Steve plays his pre scene, then his dialogue opens. The scene does not play a second time.
- The save file lists all three scenes.
- Rebooting that slot plays no opening.

Run it with `XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b34_cutscenes.gd`.

## Open items

- No Mac or Deck stills yet; they were dropped for time. Before release, judge on the Mac:
  - the card and letter over the loading still;
  - June's stand-in placement and facing (assumed +Z model forward) and the crane shot;
  - the box at 1280x800 with Large text.
- Journal replay is not built. `cutscenes.play(id, cb, true)` already replays a seen scene, so a Journal button is
  small to add.
- World Missions keep their existing intro and outro panels; there are no scenes for them.
- Stand-in actors are placed relative to the rider and are not checked against walls or water (`main.ground` only).
