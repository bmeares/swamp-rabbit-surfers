# b87 Astra gameplay review

Reviewed the current production scripts for Greenville racing, racing presentation, vehicle rules, player movement, party audio, party results, Bounce Blasters, and participant labels. Initial recommendations came from source inspection; the native visual follow-up is recorded below. No production files were edited by the reviewer.

The release should concentrate on readable competition. The continuous road, short slowdown, bounded projectiles, selectable vehicles, and controllable hops already provide enough decisions. The next improvement is to make those decisions and their consequences visible.

## 1. Make items tactically readable

**Problem:** `greenville_racing.gd::_shot_tick()` emits `tag` only for the victim, and `guard` means both shield activation and shield absorption. `racing_venue.gd` has no persistent shield visual. `racing_dashboard.gd::_view()` hides its own guard text while boosting because the two states use `if/elif`. Rivals cannot tell when a shot will be blocked, and the shooter has weak confirmation of success.

**Implement:** Keep the existing mechanics and durations. Add bounded semantic feedback for attacker, victim, and block: `TAGGED <name>`, `TRAIL POPPER HIT`, and `BLOCKED`. Show one short notice per affected local viewport, away from the road center, with a distinct hit/block sound. Include the attacker identity in the existing event record rather than introducing another RPC. A wall impact must not trigger the successful-hit notice. Keep shields readable while boosting: draw both status indicators independently, with a small remaining-duration bar. Add up to six round-owned, shadowless cyan shield outlines following the riders while `row.shield > 0`; use thin rings or a restrained rim, avoiding an opaque sphere over the model. This is the most important remaining tactical/model readability fix.

**Check:** A blocked shot consumes the guard but applies no slow; shooter and defender get the correct local feedback; a wall miss produces no success feedback; boost and guard can be visible together. Check in six-view split screen and reduced-motion mode.

## 2. Show the hop budget at the moment it matters

**Problem:** `vehicle_rules.gd::RACING` differentiates vehicles by one to three extra air hops, but the racing dashboard does not show the remaining charges. The new existing-rig hop pose makes the action legible; the player still cannot predict whether the next press will work.

**Implement:** Add one to three small outlined/filled hop pips beside the local speed readout, using `air_hops_max` and `air_hops_used`. Label them `AIR HOPS` at full size and use the jump binding in compact views. Filled pips represent remaining extra air hops, excluding the ground takeoff. Depletion and refill need only a brief bounded highlight; no screen shake. Keep pips visible in reduced-motion mode. During countdown show the selected vehicle name and its hop count, replacing vague extra instruction copy if space is tight.

**Check:** BMX shows three extra hops, E-bike one; each air hop consumes one; landing restores all; no negative count; six-view layout remains inside its viewport.

## 3. Make the race-to-Cup story explicit in results

**Problem:** `_recap()` changes from race order to Cup order via `_result_ranking()`, but still shows a generic `PLACE / RACER`, `TIME`, `CUP PTS` table. On the final screen the champion may have a slower displayed time than a lower-ranked racer, because those are last-race times. The player is not told how points produced that outcome. Practice also inherits Cup wording.

**Implement:** Preserve the current card/podium layout and use two table modes:

| Screen | Podium and rows | Columns |
| --- | --- | --- |
| Race 1 or 2 of a Cup | This race's finish order | `RACER`, `TIME`, `EARNED`, `CUP TOTAL` |
| Cup complete | Overall Cup order | `RACER`, `R1`, `R2`, `R3`, `TOTAL` |
| Practice | This race's finish order | `RACER`, `TIME` |

For the intermediate table, show earned points as `+12`, `+9`, etc. Read the authoritative latest `race_series.events[].points`, not a freshly inferred award. Display total points next to it. A short footer `12 · 9 · 7 · 5 · 3 · 1 points by place` makes the rule learnable.

For the final table, show the points earned in each of the three races, e.g. `12 | 7 | 9 | 28`, with course abbreviations in the headers or a compact legend. These values already exist in `state.race_series.events`. Omit last-race times on this overall table. Header: `GREENVILLE CUP · FINAL STANDINGS`; use `party.result_headline()` to name the champion or shared champions. A fastest-lap footer must name the current course, because the current roster retains only this race's lap times.

For practice, say `PRACTICE · RACE RECAP`, remove series fraction/points, and say `NEXT ROUND` rather than implying a three-race Cup. Make `NEXT` use the canonical route title from `ROUTES.TITLES`, including the updated Swamp Rabbit Trail Circuit name.

**Check:** Construct a Cup winner who finishes third in race 3; the final screen must make the 3-race victory obvious. Cover tied Cup totals, tied race finishes, unfinished racers, and practice.

## 4. Explain the finish grace period

**Problem:** The first finish abruptly changes `remaining` to at most 25 seconds. The dashboard displays that as the same unlabeled race clock. Slower players can interpret the jump as a timer bug or an arbitrary loss.

**Implement:** When `state.racing.finished_at >= 0`, label the existing timer `FINISH WINDOW` for unfinished local racers and show `Finish before 0:00` once. Finished racers retain their final place and a quiet `Waiting for racers` line. In results use `DNF · 87%` for incomplete races instead of placing a bare percentage under `TIME`. Keep all timing/ranking rules unchanged.

**Check:** First finish starts the existing grace once; all-finished still ends promptly; a last finisher at the deadline and a DNF produce understandable outcomes.

## 5. Make the enlarged Bounce arena useful space

**Problem:** The existing `arcade_games.gd` uses its old central `radius()` for spawns, target orbit, and CPU orbit, while `camera_points()` also derives from that radius. Increasing `bounce_arena.gd::layout()` alone creates a large set of unused outer trampolines. Shots travel at most about 54 meters and aim assist ends at 46 meters, so maximum arena width must not become the expected combat range.

**Implement with the Bounce owner:** Keep a busy inner encounter space and distribute some score balloons over reachable outer pads as optional reasons to travel. Give CPUs occasional nearby pad/balloon destinations, retaining their regular combat behavior. Derive camera bounds and scenery-lease bounds from the actual authored pads. Preserve short useful gaps between pads and maintain clear landing silhouettes. Do not compensate for the larger arena with unlimited-range homing or extra loose props. The requested removal of bouncing balls/crates is the right clarity improvement.

**Check:** A human can reach an outer scoring opportunity and return in a useful part of the 90-second round; CPUs visit more than the central trampoline; shared camera does not crop outer players or make them unreadably small; three air hops remain useful for corrections.

## Correctness issues to fix alongside the polish

- **Repeated lap celebration:** `racing_dashboard.gd::_process()` detects a lap by the current `ring`, so reversing across the lap line and crossing forward can retrigger `FINAL LAP`. Observe monotonic `race.lap_times.size()` or `furthest` instead.
- **Conflicting tied placements:** Dashboard `_place()` sorts and uses `index + 1`, while authoritative racing `_place()` and `series_awards()` use shared-rank tolerances. Use authoritative `race.place` for the race HUD. Nonfinal recap `_result_place()` currently reaches competition `_place()`, whose comparator includes the racing ID tie-break; make it use the racing shared-place result as well. A deterministic display order can coexist with equal displayed rank.
- **Naming/copy drift:** Lobby course options still contain `Unity Park River Circuit`; the racing summary still promises `ramps`, although current racing features are boost strips. Use canonical `ROUTES.TITLES` and truthful `hops, boost strips and items` copy.

## Release boundary

Do not add another item type, ragdoll layer, camera shake system, or vehicle model replacement in this pass. Finish the existing nine vehicle silhouettes, clear hop poses, recognizable rolling bell, restrained shield outline, and distinct original audio cues. Native captures should validate track visibility, shield outline, rider/vehicle separation, and compact HUD legibility before publication. The known city-corridor build stall remains a separate release blocker owned by the track work.

## Native visual follow-up

Inspected `build/b87-qa/native-first/six-local-dashboards.png` and `race-recap.png` at 1280×800. The six per-seat dashboards, maps, item silhouettes, and distinct vehicle silhouettes are readable. The recap has comfortable spacing and a clear hierarchy; retain its proportions while correcting its race/Cup semantics.

The giant floating start title obscures P1's road, and the dense white chainlink produces distracting fine-pattern noise across every viewport. The track owner already has both corrections assigned: remove the floating title and simplify the fence to calm guardrails/posts/upper rails.

One additional concrete fix: the lower-left speed and guard text loses contrast on P1's bright checkered start stripe. Place the speed/hop/status stack on a small dark translucent backing using the existing INK card style, sized to its contents. Check that compact hop pips and simultaneous boost/guard remain readable over white stripes and pale scenery. No new model replacement or camera redesign is warranted by these captures. Motion, final shield effects, and the other courses still need the next capture pass.


## Final interaction review

A second read-only GPT-6 Astra review endorsed the continuous race courses, quieter HUD and useful Bounce pad network. Its three source-grounded recommendations were implemented: resolve Bounce shot intent on the firing device using the actual overview camera; identify one-point ground versus two-point airborne tag/balloon scoring with brief per-player notices; and stop missed race projectiles from playing the successful-hit cue. The local and real ENet checks cover crossed camera preferences, automatic fallback, spoof/duplicate rejection, simultaneous scores and authoritative expiry. Native captures verify the notices and restoration.

The review also requested a physical check of held movement through automatic shared/split transitions. Actual Player/Competition/Arena/Coop reproduction showed held-right input stopping during fallback and restarting on overview return, with diagonal yaw snaps of 50–56 degrees. Movement now retains its gesture's interpretation until stick release; first-person and wheel controls reset it, and CPU steering retains immediate camera awareness. Forty-five actual-player checks, including real spread fallback and the 1,800 ms retry, verify continuity and neutral adoption.
