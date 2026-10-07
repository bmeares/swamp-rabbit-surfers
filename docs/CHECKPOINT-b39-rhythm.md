# b39 RHYTHM: difficulty lanes for Steve's concert, trick-show parade for Mary

Bennett asked for two things. Story difficulty should set the input count for both rhythm missions (Easy 2, Medium 3, Hard 4). Mary's Christmas parade should become a flashy combo/points show instead of a Guitar Hero timing track.

## Concert (game/ui/concert_track.gd, game/content/story_concert.gd)

- **Lane count:** comes from `DIFF.lanes(main)`. The guard is `ResourceLoader.exists("res://content/difficulty.gd")`, falling back to 2 lanes.
- **Easy is unchanged:** `chart_for(source, 2)` returns `gentle_chart` unchanged. The check compares it with a verbatim copy of the 2.17 algorithm: 156 notes, identical JSON. The Easy keys, pad buttons, colours and shapes are also unchanged. D-pad left/right were added as extra pad aliases.
- **Medium (3 lanes):** uses the same 156 song-synced notes, one every two beats.
- **Hard (4 lanes):** has 213 notes. It adds an authored passing note between those in the second half of every 16-beat phrase. The smallest gap is 0.63 s.
- **Lane assignment:** follows per-phrase melodic contours (`CONTOURS`): runs, mirrored runs and call-and-answer pairs. Each lane gets a balanced share of notes, and a lane never repeats more than 3 times in a row. Holds stay every 8th note, and each releases at least 0.4 s before the next note.
- **Lanes, left to right:**

| Lanes | Colour and shape | Keys | Pad |
|---|---|---|---|
| 2 | Amber circle, Sky diamond (2.17) | D J | A X |
| 3 | Amber circle, Mint square, Sky diamond | D F J (K = J) | X A B (Y = A) |
| 4 | Amber circle, Mint square, Rose triangle, Sky diamond | D F J K | X A B Y |

  - On 3 and 4 lanes the pad order follows the face-button diamond, and the D-pad mirrors it. Arrow keys run Left, Down, (Up,) Right.
  - Touch has one button per lane.
  - Every lane has its own shape, so the lanes read without colour.
- **Layout:**
  - The highway widens to 560 / 640 / 720 dp, and the rings and notes scale with lane width.
  - Rings sit 18 px higher, clear of the lane buttons. This applies to every tier, including Easy.
  - The "STEVE EAGER · live at the TD Stage" banner fades out 5-7 s into the song.
  - The encore box reads "Encore charging N%", then "Encore ready! · LB/Space".
- **Pass threshold:** `DIFF.concert_pass_ratio(main)`, which is 0.40 / 0.42 / 0.45, read through `concert_track.goal_ratio(main)`.
  - It drives the on-track goal and lifestyle.gd's `finish_story_concert` pass check (main assigned me that line).
  - The retry text now shows the live percentage.
  - `PASS_RATIO` stays as the Easy constant for check_b25.

## Parade (game/ui/parade_track.gd rewritten, game/content/story_parade.gd, lifestyle.gd parade functions)

### How it plays

- **No timing and no misses:** every press performs a trick and scores.
- **Combos:**
  - Different tricks back to back raise the multiplier by x0.25 each. The cap is x4 / x4.5 / x5 by tier.
  - Repeating one trick three times running gives half points ("Mix it up!").
  - A press made mid-trick is buffered, so it chains as soon as the current trick lands.
  - The chain lapses 2.2 s after the last trick lands. Chains of 4 or more pay a bonus.
- **Cheer meter (0-100):** four hype levels: Warming up, Clapping, Cheering, ROARING.
  - Each level-up is a cheer burst: big call-out, 2D confetti, curbside 3D confetti, the crowd hops down the street, and the cheer swells.
  - At ROARING, tricks score x1.5.
  - The meter drains slowly when you idle.
- **Crowd requests:** every 7-12 s a bubble asks for a trick ("Crowd wants: TWIRL! (X)") for 7 s. The matching button gets a gold outline. Doing the trick pays +400 x the multiplier. When a request expires, nothing is lost.
- **FULL SET:** on 3 or 4 tricks, using every trick within one chain pays +150 per trick.

### Tricks

| Ride | Easy | Medium | Hard |
|---|---|---|---|
| Bike | wheelie, hop | + superman | + tabletop |
| Skates | twirl, backwards | + hop | + superman |

The rider does an exaggerated parade pose for each trick, applied by `story_parade.perform()` to the rider's visual (player.gd is untouched):

- wheelie: nose up 49°
- hop: 1.25 m airborne
- superman: 1.4 m, body pitched, with the rider's "fly" clip
- tabletop: 1.2 m with a sideways throw
- twirl: double spin with arms-up "wave"
- backwards: 180° turn and hold

Each trick also gets an additive soft-glint burst at take-off and landing, plus a landing ring flash.

### Goal and inputs

- **Goal:** points by the end of the 60 s route.
  - Base goals are 10,000 / 13,000 / 16,000, scaled by `DIFF.parade_pass_ratio / 0.55`. That gives 10,000 / 13,000 / 16,850.
  - Calibration (check output, points over the route):

| Rider style | Points |
|---|---|
| Spamming one trick | 3,955 (fails) |
| Casual, alternating every 2.5 s | 20-28k |
| Relaxed, every 1.5 s | 30-45k |
| Engaged, chasing requests | 40-60k |

  - Generous by design.
- **Passing:** unchanged path through `finish_story_parade(10)`. It sets the `bwg_tricks` flag and advances the q_mary_parade parade steps, so `actions.tricks_unlocked()` turns true. The check verifies this on every tier, for both rides.
- **Inputs:** the same maps as the concert (`CONCERT.key_slot_for` / `pad_slot_for`), plus Space for the first trick and L for the second (the old 2.17 key). Touch buttons show the trick name and shape. Pad B is a trick, not Leave (verified). Esc or Start leaves.

### HUD and performance

- **HUD:**
  - Canopy-style score plate with the multiplier badge, chain count and goal bar.
  - Centred cheer meter with hype notches and Santa's route progress.
  - Request bubble, then one big call-out at a time with one points sub-line. Level-ups show only the call-out line.
  - Secondary bonuses (FULL SET, Goal reached!, chain bonus, "ROARING · tricks x1.5") are small chips that slide in under the score plate.
  - 2D confetti is paper sheets in bursts only: fewer and larger, shooting up, then fluttering down turning and flipping.
  - On narrow and portrait screens the plate, meter and request stack vertically.
- **Scene (story_parade.gd):**
  - `hype` sets crowd sway and the cheer-bed level; `hype_level` sets how many spectators wave (every 5th, then 4th, 3rd, every other one).
  - Hops ripple out from the rider after each trick.
  - Two one-shot CPUParticles3D confetti emitters fire on every big moment, placed ahead of the rider so no quad fills the lens.
  - Standing crowd: two deep on both curbs behind the 72 NPC spectators, about 360 figures in one MultiMesh. CROWD_SHADER drives all of it from 6 uniforms:
    - more arms go up, waving, as the level climbs
    - bouncing from Clapping up
    - jumps localized to the rider on each trick, and street-wide on bursts
    - hand-held signs pop up at ROARING
  - December night dressing (all MultiMeshes with shared materials):
    - Environment glow on warm windows, with mullion crosses
    - glowing display windows
    - wreaths with bows on 20 storefronts and 20 lamp posts
    - awning garlands with coloured bulbs
    - 20 light-wrapped street trees
    - 8 high bunting strings with bulbs
    - snow caps on the barriers
    The old 104 single-material bulb MeshInstances are gone.
  - The glow Environment lives on the parade's own camera. The camera, the MultiMeshes and the particles are all children of the parade node, which lifestyle frees on exit.
  - Spectators (and Steve's concert audience) exclude story NPCs (CAST request).
  - Music is now holiday_parade.ogg (the b37 Christmas parade track), with parade_roll as the fallback.
  - Sound: the existing crowd_stadium bed swells with the meter. `Audio.play_event` plays coin_pickup for a request and quest_complete for the goal. No audio files were changed.
- **Performance:**
  - Particle and floater pools are fixed rings in packed arrays, and styleboxes are cached. `_process`/`step` builds no arrays.
  - 3D work adds three one-shot CPUParticles3D (2 x 150 confetti, 40 glints) and transform writes on the existing 72 spectators.
  - Roughly 10 extra MultiMesh draws: the crowd mesh is about 250 verts x 360, and the bulbs about 1,300 instances.
  - One glow pass on the parade camera.
  - No Deck or Android timing was taken for the parade; PERF may want to look.
- **Panels (lifestyle.gd `choose_story_parade` / `finish_story_parade`):**
  - The intro shows the tier, the trick count, the per-ride trick lists and the live goal.
  - The result shows points/goal, tricks, best chain and requests met.
  - The fail text gives combo tips.

## Text routed to other owners (via main, all sent)

- **quests.json (DIFFICULTY):** new descriptions for q_mary_parade and q_steve_concert.
- **mission_briefing.gd (DIFFICULTY):** lines 73/74 (step text) and 138/139 (help, now with per-tier keys and pads).
- **cutscenes.json:241:** Mary's line, now "Ride with Santa, chain your best tricks...".
- **npcs.json:1503:** Steve's "half the cues" line.
- **input_prompts.gd:** no change needed, because both tracks draw their own per-device labels.

## Verification

- **`tools/check_b39_rhythm.gd`: 114 PASS, 0 failures.** Run it with `cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless -s res://../tools/check_b39_rhythm.gd`.
  - **Charts:** Easy is identical to 2.17. Each tier passes lane balance, authored timestamps, spacing, holds, same-lane runs and density.
  - **Concert, each tier:** lane, button, colour and shape counts; DIFF goal ratio; every lane through real keyboard and pad events; touch on the last lane; a scripted perfect run passes and advances the quest; both sides of the threshold boundary.
  - **Parade, each tier and both rides:**
    - Calibration styles and an engaged rider reaching ROARING with requests met.
    - Real scene: trick count, confetti, the 72-strong crowd and the two-deep crowd MultiMesh (over 300); a pad face button does a trick without leaving; the rider strikes the pose and lands back upright.
    - A scripted run passes: the cheer burst fires, tricks unlock, the parade steps advance and the world is restored.
- **`tools/check_b25_concert.gd`:** 0 failures. This is the Easy regression: chart, 40 % goal, pad aliases, holds, Start exits.
- **Stills:** `tools/render_b39_rhythm.gd`, Mac, Metal, 1280x800, full world boot. Saved under `build/b39/rhythm/`:
  - concert_2lanes_pad, concert_3lanes_pad (first session)
  - concert_4lanes_pad, concert_4lanes_keys (after the concert fixes)
  - parade_bike_2tricks_{combo,late,result}, parade_bike_3tricks_{combo,late,result}, parade_skates_4tricks_{combo,roaring,result}
  - Main accepted the final parade look. The last two tweaks were not re-shot: soft round glints instead of square sparkles, and the bunting raised to 7.9 m so its bulbs no longer float in front of the camera.
  - `--quick` (no world boot) renders no 3D; use the full boot. Flags: `--retake` shoots the 4-lane concert plus the parades; `--parade-only` shoots just the parades.

## Rebake

No world geometry changed and nothing needs a rebake.

## Open issues and invented details (flag to Bennett)

- **Mechanics I added within the brief's combo/points/cheer direction:**
  - "Mix it up" half points.
  - FULL SET bonus.
  - ROARING x1.5.
  - Chain-length bonus.
  - Superman and tabletop as parade tricks on Medium/Hard. They are existing player.gd tricks from the arena missions. Superman and tabletop are not unlocked in free roam by the parade; the unlock is still the original four.
- **Easy skates now has 2 inputs (twirl, backwards).** In 2.17 it had 3: twirl, backwards and hop.
- **The parade still runs on the b22 bounded Main Street set** at y=5000, not the live Main St with the festival lights. Moving it onto the real street would be a larger job.
- **Not tested:** physical Deck, Android and touch play. Touch and portrait layout paths are coded but have no stills.
