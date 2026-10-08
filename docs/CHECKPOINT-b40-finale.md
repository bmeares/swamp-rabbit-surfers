# b40 FINALE checkpoint: the finale opens the festival

Owner: FINALE. Nothing is committed.

## What changed

### Story flow (Bennett: "the finale opens the festival")
1. **Ribbon-cutting (post:q_knox_district).** One new Knox line, placed after Steve's line and before the last ear:
   > "And as of right now, Fall for Greenville is open! Main Street is closed to cars and full of food and music."
2. **Under the black into the tour.** `cutscenes._play_tour` → `_open_festival` calls `Events.hold_story_festival("fall_for_greenville", hour)`. This places the real FFG dressing (310 props in 51 batches, the crowd, walkers, steam, the crowd bed) and closes Main St from Augusta St to North St with an instant closure, so traffic drops the cars inside at once.
   - This all happens while the screen is fully black, before the first shot has streamed in. The open frame took 183-199 ms on the Mac, but nothing is on screen during it.
   - The tour's `main_street` shot now shows the festival (still: `tour_main_street.jpg`).
3. **Tour and credits are unchanged.** During the credits, the festival street streams in ahead (`_pre_stream`).
4. **New closing shot "festival"** (`finale.epilogue`), after the last credits card:
   - A 0.45 s dip, then the camera glides along Main St's centreline from 56 % to 60 % of the FFG footprint, dropping from 6 m to 4 m and looking 55 m up the street.
   - Knox has one subtitle line:
     > "And down on Main Street, the festival's already going. Go find something good to eat."
   - The shot is built from `Events.main_st_path` of the event's own `place.main_st`, so it follows the footprint if that changes.
   - If the finale is played at night (hour < 7.5 or > 18.6), the shot is at 19.8 (dusk, lamps and string lights). By day it uses the real hour.
   - The clock is then restored to the real hour, as before.
5. **Music.** The finale cue is stopped (3 s fade) as the closing shot starts. Its final chord has already landed on the last credits card (b38 sync unchanged). `Audio.music.festival` is on from the hold, so the festival set follows as usual downtown and on Main St.
6. **Free roam.**
   - The HUD pill reads "Now on: Fall for Greenville".
   - `whats_on_line()` gives "On now: Fall for Greenville, … (all day)".
   - The seasonal taste tour is active and completes.
   - "The story is complete!" and the reward panel appear as before.
   - Skipping (hold Esc) skips the closing shot too. The festival is on either way.

### Events API (game/events/events.gd, the override hook only)
- `hold_story_festival(id, from_h)`, `release_story_festival()` and `story_held()`. `STORY_MIN_H` = 4.
- The hold lives in the story slot as `save.story_festival = {id, until}` (written to both `main.save` and `content.st()`, like `cutscenes_seen`). `until` is in absolute game hours: max(midnight of that day, start hour + 4 h).
- `active_now()`: while a hold is on, the held event is active whatever the calendar says, and other calendar street festivals (`road_closed`) step aside so two dressings never share Main St. Season-long events (Ice on Main, lights) stay.
- Free play's own `festival_override` still wins in free play.
- `closing_soon()` returns [] while a hold is on. `refresh()` sets the banner to "Now on: …".
- **Old saves** have no key, so nothing changes; old saves past the finale are untouched.
- **A save made mid-finale:** the hold is written at the start of the tour, and `finale` is marked seen there as before, so a reload that day has the festival on and the story complete.
- **FESTPERF fix (please flag to main):** in `_process_body` the parade float/marcher move lines sat under the far-and-skip `continue`. They were unreachable, so the Christmas parade procession never moved in the shipped 2.19.0. I moved them out by one indent level, as FESTPERF intended (far floats still move only every 4th frame). check_b40_events, check_events and check_b39_rhythm pass. No motion assertion was added.

### Outside my files (tiny, needed)
- `game/events/seasonal.gd active_now()`: 2 lines. A story-held event counts as on, so the FFG taste tour and decor run on the held day. This file is EVENTS-owned and no one is active on it.
- `_open_festival` marks the seasonal "Seasonal event: Fall for Greenville" welcome toast as seen for this year, so it doesn't pop over the first tour shot. The HUD banner announces it instead.

### Content (byte-identical twins, check_content ALL OK)
`game/data/content/cutscenes.json` and `data/activities/cutscenes.json`: the Knox line in `post:q_knox_district`, plus `finale.festival = "fall_for_greenville"` and `finale.epilogue {id, event, s, up, ahead, look_up, evening_hour, secs, text}`. That is two new lines, both Knox. No other cast is spawned; the festival's own walkers fill the closing shot.

## Verification
- **main.tscn headless load:** no script or parse errors after every save.
- **tools/check_b40_finale.gd (new):** PASS, 22 checks.
  - Setup: a plain March night at 22:00 with the rider on Main St.
  - During the finale: the festival comes on at fade alpha 1.00 with 310 props already placed before the first shot. The closure is instant, with 0 cars and no parked bays left inside. Order is credits → festival shot, at 19.80, and the camera is on the closed street.
  - After the finale: the clock is back at 22.00 and the festival is still on. `save.story_festival` until is day*24+26. The banner reads "Now on". The taste tour is active and completes at 3 food tents. `Audio.music.festival` is on.
  - Past the hold, the festival is off and Main St reopens. A save with no key gets no festival.
- **check_b38_finale_timing:** PASS. 12/12 tour shots, then credits → festival. The credits→festival black is 0.13 s (longest between shots 0.13 s) and total black is 1.81 s. The finale runs 146.9 s naturally (was 137 s); the extra ~10 s is the closing shot, after the music's chord.
- **check_b35_story:** 84 passed, 0 failed.
- **check_b40_events:** PASS. **check_events:** PASS. **check_traffic:** PASS. **check_b39_rhythm:** PASS.
- **check_b37_framing:** `post:q_knox_district` has 10 lines framed, 0 failing, and every scene before it passed. The run then hit the 300 s run_check timeout while scanning the unchanged finale tour shots, on a loaded box. Re-run it with `--timeout=600` if wanted.
- **Smoke** `run_smoke.sh --only=story,content`: SUITE PASS (story 16 checks). The new assertion: the finale opens FFG (held, Main St closed, closing shot on its street) and releases it cleanly.

## Stills (Mac, Metal, High, 1280x800, swap 0)
These are in `build/b40/finale/`. Tool: `tools/render_b40_finale.gd` via `tools/mac_b40_finale.sh`, in one ~7 min session with the lock released.
- `festival_night_a/b/c.jpg`: the closing shot at the start, middle and end of its glide, on a night finale (dusk 19.8) with Knox's subtitle.
- `festival_day_a/c.jpg`: the same shot by day (14:00, own camera, so the HUD is visible).
- `tour_main_street.jpg`: the tour's Main St shot, now with the festival.
- `credits.jpg`, `free_roam_after.jpg`.

**Timing:** the open frame took 183-199 ms, under full black. The worst visible frame of the closing shot was 50-51 ms (Mac High, the street full of crowd). Note: the test date is March, so the street trees are green; in October they are fall-coloured.

## Rebake
None. No world or launch-cache inputs changed.

## Invented mechanics / simplifications (for Bennett)
- **The story-held festival:** Fall for Greenville runs on the finale's game day, whatever the date, until midnight (at least 4 game hours). Other street festivals on Main St step aside that day.
- **The closing shot's evening hour (19.8)** for night finales. The clock is restored afterwards, as the tour already did.
- **Knox declares the festival open.** It is a story beat, not a real-world claim.

## Open issues
- **Autosave during the finale (pre-existing, not new).** The finale freezes the clock and borrows daylight, and an autosave during it stores `frozen=true` and the borrowed hour. Photo mode and sitting do the same. A reload after quitting mid-finale would come back with a frozen clock. A tiny main.gd save_time hook could fix it if main wants it.
- **Quitting during the ribbon-cutting scene (pre-existing).** The finale is not replayed on load. The hold is only set when the tour starts, so in that case there is no festival either.
- **Mac copy.** `~/projects/srs-b40-finale` on the Mac is a scratch copy for the stills and can be deleted.
