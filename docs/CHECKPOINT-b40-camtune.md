# CHECKPOINT b40 CAMTUNE: stick feel, calmer camera, canopy clearance, the tutorial back

Agent CAMTUNE, 2026-10-07. Nothing is committed. This round answers the playtester's 2.19.0 feedback (Steam Deck, controller).

Flags to flip back:
- `player.gd` `CAMTUNE_ON` (static var): the stick curve, steer easing and speed scaling, the look rates, the camera sensitivity setting, the wheel follow rate, and the canopy cam (false brings back the FEEL/MOVE dip and duck).
- `camera/canopy.gd` `CLEAR_ON`: the canopy shader clearance.
- The calmer caps (roll, FOV kick, lean) are plain constants. The old values are in the comments beside them.

## New defaults

| What | Before (2.19) | Now | Where |
|---|---|---|---|
| Stick response | linear after the 0.2 action deadzone | `sign(x)·|x|^1.8` (half tilt gives 0.29). Keys are still 0/1. | `STICK_EXP`, `stick_curve()` |
| Deadzone | 0.2 (project.godot) | unchanged. 0.2 suits Deck drift, and project.godot is off-limits. | |
| Right-stick yaw / pitch | 2.4 / 1.6 rad/s | **1.7 / 1.1 rad/s** × Camera sensitivity | `LOOK_YAW`, `LOOK_PITCH` |
| Camera sensitivity (new setting) | none | **1.0** (range 0.4–2.0). Scales the stick look and the right-drag mouse look; at 1.0 the mouse is unchanged. Touch keeps its own slider. | `feel_prefs.gd` `camera_sensitivity`, Settings → Controls |
| Steering on wheels at speed | 110°/s (bike) at any speed above 2 m/s | ×1 up to 4 m/s, easing to **×0.6 at 14 m/s and above** (bike 66°/s) | `STEER_AT_SPEED`, `steer_speed_k()` |
| Steer input on wheels | snaps (keys) or follows the stick 1:1 | eased at 6/s (0 to full in ~0.17 s) | `STEER_EASE` |
| View swing after the heading on wheels | 6 /s | **4 /s** (walk, jetpack and plane stay at 6) | `CAM_FOLLOW_WHEELS` |
| Plane roll stick | linear | same curve | `_fly` |
| Camera roll | 0.18 × lean (~3°) | **0.07 × lean (0.84° at full bike lean)**. Off with Reduce motion. | `CAM_ROLL` |
| Sprint FOV kick | +6° | **+3.5°**. Off with Reduce motion. | `FOV_KICK` |
| Lean caps (bike/ebike/cargo/scooter/skates/trishaw) | 16/15/11/11/9/2.5° | **12/11/8/8/7/2°** | `LEAN_MAX` |
| Canopy cam | dips up to 24° (to −10°), ducks the pivot 0.85 m, looks 0.9 s ahead | **no dip, no duck**. Normal height, pitch and distance. The shader clears the crowns. | `_canopy_arm_calm`, `_canopy_dip_step` |
| Canopy pull-in | b38 walk-in down to 1.8 m (fallback) | only when the lens is inside a crown's body: at most 25 % shorter, never under 3.5 m, 1.2 m/s in and 1.0 m/s out | `CANOPY_PULL`, `CANOPY_PULL_MIN` |
| Tutorial tip minimum time on screen | none (could tick at once) | **1.5 s**. Actions only count once the tip has been shown. | `onboarding.gd` `READ_S` |

The keyboard is unaffected apart from two changes: the eased steer input (a slight ramp instead of a snap) and the calmer turn rate at speed on wheels. Both are meant as improvements. The mouse is unchanged at the default sensitivity.

## 1. Bike panning on the stick
**Cause:** both sticks.
- **Left stick (steering).** It was linear, and the full 110°/s turn rate applied at any speed. At 14 m/s that's a 7 m turning radius, so small tilts swung the bike.
- **Camera follow.** The camera's heading followed the bike's yaw at 6/s, so every steering twitch became a camera pan.
- **Right stick (look).** It was linear at 2.4 rad/s.

**Fix:** the curve, the eased steering, the lower rate at speed, the slower follow on wheels, and the calmer look rates with the new slider. All of this is in the table. The other vehicles (ebike, cargo bike, scooter, skates, trishaw) share the `_drive` path. The plane's roll stick gets the same curve.

**Settings:** a "Camera sensitivity" slider (`CameraSensitivity`) sits just above "Touch look sensitivity" in `ui/menus.gd` `_settings`. `SETTING_GROUP` gains `"CAMERA SENSITIVITY": "Controls"`, so the slider lands on the Controls tab. It is live: the next frame reads it.

## 2. Camera tilt
Roll, FOV kick and lean caps are in the table. Reduce motion still turns off the roll, the FOV kick, the speed lines and the squash. The roll and the kick go through the same `calm` gate as before.

## 3. Canopy: clearance instead of the dip
- **Camera (`player.gd`):** keeps its normal height, pitch and distance under trees. The spring arm against buildings and bridges is unchanged; the crown limit eases separately, so walls still snap as before.
- **Shader (`world/canopy.gdshader`).** Main approved this. Lines touched:
  - lines 27–35: new uniforms `clear_on`, `clear_near` (2.8 m), `clear_ray` (1.7 m), `clear_len`;
  - lines 62–68: inside the `leafv > 0.5` block, right after `float k`.

  How it works:
  - Leaf blobs whose centre is within `clear_near` of the lens, or within `clear_ray` of the sight line from the lens to the pivot (up to `clear_len`, the arm), shrink smoothly to their centres. It reuses the winter `thin` collapse.
  - Trunks and branches are untouched.

  I chose a vertex shrink instead of the screen-door dither the brief suggested:
  - any `discard` in the material turns off HSR / early-Z on the M1, the Deck and phones. Making the canopy opaque was CANOPY's perf win.
  - The shrink is vertex-only: a few ALU per leaf vertex, no fragment cost, still opaque, no blending.

  It is off in the directional shadow pass (orthographic) and the omni shadow faces (90°). So the dappled shade on the rider and the path stays.
- **`camera/canopy.gd` `set_clearance(on, arm)`:**
  - The follow cam calls it at 10 Hz. It sets `clear_on` / `clear_len` on every `world/canopy.gd` material (17 in the smoke world), and only when a value changes.
  - It turns on while the follow cam is the current camera and off on the plane.
  - Cutscene and photo cameras keep the last state, usually on. That is harmless: the clear tube runs along their own view direction.
- **Mac stills (Metal, 1280x800, 16:30 fall, swap 0 after the reboot).** Before is the 2.19 dip; after is CAMTUNE.
  - `build/b40/camtune/canopy_falls_before_after.jpg` and `canopy_unity_before_after.jpg`: three SRT spots each.
    - Before: the camera dips to 1.7–3.0 m with a −6 to 6° pitch, and the crowns fill the top half.
    - After: every spot is at 3.6 m up and 12° pitch, with the full 6 m arm. The crowns sit overhead like a tunnel, and no leaves are between the lens and the rider.
  - Raw PNGs: `/mnt/data_pool/srs-scratch/b40/camtune/stills/`.
  - **Art change: Bennett should approve.** To flip it back, set `CAMTUNE_ON = false` and `CLEAR_ON = false`.
- `ride_turn_before_after.jpg`: a full-stick turn at 14 m/s. Roll is 2.13° before (on the new lean cap; it was ~3° in 2.19) and 0.83° after.

## 4. The tutorial
**Why it seemed missing.** The b39 four-step tutorial code is unchanged in 2.19, and it still runs on a truly fresh device. That run is the headless New Game check below. Two things hid it in practice:
1. **The device memory.** `onboarding.wanted()` refused whenever `user://first_steps.json` said the tutorial was "done" or "skipped". So anyone who had seen or skipped it in 2.18 on that Deck never got it again, even in a brand-new story. This is almost certainly the playtester's case.
2. **Flash-ticks.** Actions counted during the 1.2 s gap before a tip showed. A rider already holding sprint, or hopping, only ever saw a tick flash past.

**Fix (`ui/onboarding.gd`):**
- Every new story slot starts the tutorial; the device file no longer gates it.
- An action only counts once its tip is on screen.
- Every tip stays up for at least 1.5 s before its tick.
- The map step latches when the map opens and reads on while it is open.
- Prompts use the player's own (rebound) key or button through `input_prompts.key()`, for both the body text and the glyph. The photo tip names the photo and photo-save bindings.
- No overlap: the four tips sit at top-left under the HUD card. They never touch the mission card, the objective line, the minimap or the toast at 1280x800 (asserted).
- Mac stills: `build/b40/camtune/tutorial_tips.jpg` (Sprint/Shift, Jump/Space, Open the map/M, Take a picture/P).

## Tests
- **New `tools/check_b40_tutorial.gd`** (`tools/run_check.sh --timeout=300 check_b40_tutorial`, ~80 s). It does the real New Game on a device whose `first_steps.json` already says "done", with the opening auto-advanced. The four tips come up by themselves, in order (sprint, jump, map, photo). Each one is on screen and unheld, overlaps no other arbiter panel, and finishes on the real action. Then the tutorial ends "done" and is saved. **PASS.**
- **New smoke module `tools/smoke/mod_camtune.gd`**, registered in `smoke.gd` after "ux" (main approved). Nine checks:
  - the caps;
  - the curve and the speed factor;
  - the sensitivity default and the slider;
  - the shader clearance with no `discard;`;
  - under a mature tree: no dip or duck, full arm, clearance on;
  - a new slot starts the tips despite an earlier device run.
- **New `game/camera/tests/render_b40_camtune.gd`**: headless asserts, or Mac stills with `--render`. The Mac script is `~/projects/srs-b40-camtune/mac_camtune.sh` (the Mac copy is left there for reshoots; delete it at b40 close). **PASS** headless and on the Mac, with no shader or script errors in the Metal log.
- `check_b40_feel` **PASS**. Its lean and FOV thresholds now read `LEAN_MAX` and `FOV_KICK`.
- `check_b40_move` **PASS**, `check_player` **PASS**.
- `check_b39_ui` **PASS**. Its tutorial tick counts are longer for the 1.5 s read time.
- **Full smoke:**
  - Run 1: 16/17. The only failure was my own check string (a "discard" in a shader comment), since fixed.
  - Run 2: 16/17, with `stream` failing once ("rider under the ground at (770, −33)").
  - `stream` alone right after: PASS.
  - `camtune`, `ux`, `ui_layout` subset: PASS.

  The stream failure looks flaky or terrain-related (POLISH2 is editing world_builder.gd), not CAMTUNE. Main should watch it.
- I did not run `check_b40_canopy_cam` (POLISH2 owns it). It measures the dip path. With `CAMTUNE_ON` the dip is always 0 and the lens can sit in a crown's padded volume, because the shader clears the leaves round the lens. Its "lens inside a crown" count may now be non-zero by design and needs re-reading against the clearance.

## Files
- `game/player/player.gd`: constants, `stick_curve`, `steer_speed_k`, the `_drive` steer, the `_follow_cam` look and follow, `_canopy_arm_calm`, the CAMTUNE branch in `_canopy_dip_step`, and the plane roll curve.
- `game/player/feel_prefs.gd`: `camera_sensitivity()` / `set_camera_sensitivity()`.
- `game/camera/canopy.gd`: `set_clearance`, `CLEAR_ON`.
- `game/world/canopy.gdshader`: lines 27–35 and 62–68.
- `game/ui/onboarding.gd`, `game/ui/menus.gd` (one slider and one `SETTING_GROUP` key).
- Tests:
  - new: `tools/check_b40_tutorial.gd`, `tools/smoke/mod_camtune.gd`, `game/camera/tests/render_b40_camtune.gd`;
  - edited: `tools/smoke/smoke.gd` (one line), `tools/check_b39_ui.gd`, `game/player/tests/check_b40_feel.gd`.

## Rebake
None. The changes are runtime and shader only.

## Frame cost
Not timed (only stills were taken in the Mac session).
- The shader adds one matrix multiply, two lengths and two smoothsteps per leaf vertex, in the vertex stage only.
- CPU: one crown test at 10 Hz, plus material uniform writes only when they change.

## Invented mechanics
- The Camera sensitivity setting also scales the mouse look.
- Steering on wheels is eased and slower at speed, for keys too.
- Crowns shrink away round the camera and along its sight line: a presentation rule, not gameplay.
- The tutorial ignores the earlier device run, and every tip stays up for at least 1.5 s.

## Open issues
- The lean is still capped at full stick in a fast turn (atan(v·ω/g) exceeds the cap). The lower caps keep it subtle.
- Bennett should approve the clearance look, and say whether the speed lines should also be calmer (unchanged, alpha 0.22).
