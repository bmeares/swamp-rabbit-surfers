# CHECKPOINT b40 FEEL: game feel, camera, audio, music directions

Agent FEEL, 2026-10-07. Nothing is committed. Everything new sits behind `player.gd` `FEEL_ON` (a static var, `true`; Bennett approved the feel goals). Set it to `false` to get b39 behaviour back, except the audio changes, which are data and tuning.

## Parameter table

| What | Value | Where | Off with Reduce motion |
|---|---|---|---|
| Bike lean into a turn | atan(v·ω/g), capped: bike 16°, ebike 15°, cargo 11°, scooter 11°, skates 9°, trishaw 2.5° | `LEAN_MAX` | no (it's the rider's body) |
| Lean ease | 5 /s (~0.2 s), then the existing 5 /s visual ease | `LEAN_RATE` | |
| Camera roll | 0.18 × lean (≈3° at full bike lean) | `CAM_ROLL` | yes |
| Sprint FOV kick | +6° at full sprint speed (65 → 71°), eased 2.5 /s | `FOV_KICK`, `FOV_RATE` | yes |
| Speed lines | 18 faint 2D streaks in the outer ring, alpha ≤ 0.16; from 6 m/s on foot, 10 m/s on wheels, while sprinting | `camera/speed_lines.gd` | yes |
| Landing squash | from a 3 m/s fall, full at 12 m/s: height −14 %, width +7 %, springs back through a small stretch in 0.32 s | `SQUASH_*` | yes |
| Landing dust | tan ring of puffs when the fall is faster than 7 m/s | `player/hop_puff.gd` | no |
| Ear-hop puff | pale ring of 6–12 soft billboards on every midair hop (0.6 s, no shadows) | `player/hop_puff.gd` | no |
| Coyote time | 0.12 s after walking or riding off an edge (not on the jetpack) | `COYOTE` | |
| Jump buffer | 0.15 s, only when no ear hop is left (a press with a hop left is the hop) | `JUMP_BUFFER` | |
| Toggle sprint | Settings key `sprint_toggle`: a tap starts, the next tap ends it, as do 0.35 s without forward or running out of stamina | `TOGGLE_SPRINT_IDLE`, `player/feel_prefs.gd` | |
| Canopy camera dip | under crowns the view first tilts down (≤ 16°, never below −2°) so the lens slips under the crown; the arm shortening is the fallback; decided at 10 Hz, eased 17°/s | `CANOPY_DIP*` | |
| Canopy, head inside a crown | no avoidance (pulling in can't clear a bank tree whose crown model reaches the trail) | `canopy.gd in_crown` | |
| Camera over Falls control holes | the terrain-height floor clamp is skipped (that heightmap is the old surface above the gorge colliders) | `_follow_cam` | |

## Changes

- `game/player/player.gd`:
  - Lean (`_lean_step`, also for remote riders, from the synced yaw).
  - Landing, squash and speed-line state (`_feel_tick`, `_squash_step`, signal `landed(impact)`).
  - Coyote time and the jump buffer in `_drive`.
  - Toggle sprint (`_sprint_input`).
  - FOV kick and camera roll in `_follow_cam`.
  - Canopy dip (`_canopy_dip_step`), plus the head-in-crown skip in `_canopy_arm`.
  - The hole-aware terrain clamp.
  - The hop pulse no longer zeroes the lean.
- New: `game/player/feel_prefs.gd`. Settings `sprint_toggle` and `reduce_motion` in user://settings.json. They're cached and take effect live.
- New: `game/player/hop_puff.gd`. A one-shot CPUParticles3D puff with a shared mesh and material.
- New: `game/camera/speed_lines.gd`. CanvasLayer −1, under every HUD. It's hidden and draws nothing unless sprinting fast, and only over the follow camera.
- `game/camera/canopy.gd`: `in_crown(pos)`.
- `game/audio/audio.gd`:
  - Brick footsteps (`SURFACES` + `STEP.brick`). Mulch and leaf litter now crunch (gravel steps).
  - `ground_surface()` gives plain terrain a surface from the world's road data:
    - a drawn carriageway is asphalt;
    - the walks beside it are brick downtown and asphalt elsewhere (the SRT is asphalt);
    - open ground is grass, or crunchy leaf litter under trees in the fall.
  - Falls far roar now starts at 160 m (`FALLS_FAR_M`, was 100 m), so it swells over a longer walk in.
  - Unity Park birdsong: `bird_boost` 0..1 inside 260→90 m of Unity. Shorter call periods and one more bird, still under the global BIRD_CAP of 2 per 10 s, with unseen tree birds when no perched bird is near.
  - Main St daytime chatter: a soft murmur (weight 0.3) 14 m up the street when no group is close. Downtown only, 09:00–21:30, not in rain, never during quiet hours.
  - Crickets, peepers, cicadas, rain and seasons were already driven by day, season and weather. Unchanged.
- `tools/audio/synth.py`: a `brick` footstep (`step_brick_1..4.ogg` rendered with `--write`, plus manifest entries). `godot --import` was run on this box, which also imported other agents' new assets.
- New: `tools/audio/music_directions.py`. The three music samples, below.
- Tests:
  - New: `game/player/tests/check_b40_feel.gd` (4 s, bare floor).
  - New: `game/camera/tests/render_b40_feel.gd`. Headless asserts, or Mac stills with `--render`.
  - New: `tools/smoke/mod_feel.gd`. Main registered it in smoke.gd after "charts".
  - `tools/check_audio.gd`: the falls-silence distance now reads `FALLS_FAR_M`.
  - `game/player/tests/check_b37_move.gd`: one test fix. It mashed Jump after the last ear hop, and with the buffer that's a second take-off on landing, which is by design.

## Verification

- `check_b40_feel` PASS (13/13): coyote, buffer, lean 15.4° and back upright, squash 0.908 then 1, FOV 65 → 70.9° and back, speed lines, Reduce motion (no FOV, no lines, no squash), toggle sprint.
- `check_b37_move` PASS (after the test fix), `check_player` PASS, `check_audio` PASS. mod_feel passes in a harness.
- `check_movement` fails, but on stale thresholds unrelated to b40: it asserts a 1.0–1.4 m jump, and JUMP_H has been 1.9 since b38.
- `render_b40_feel` headless PASS:
  - Canopy along the SRT: at Falls Park spot 2 the arm went from 4.0 m (b38) to 6.0 m (b40 dip), and at Unity spot 3 from 5.5 to 6.0 m.
  - Falls spot 1 stays at 1.8 m in both: the crown model reaches the camera height on the gorge banks.
  - Falls spot 3: the head is "inside" a crown, so b40 keeps the full arm where b38 collapsed to 1.8 m.
  - Under the S Main St deck over the trail, the lens has clear sight and is in open air.

## Stills (Mac)

Mac session 2026-10-07 14:54–15:01, 1600x900, Metal, High quality, 16:30 fall light. Swap was 0.7–1.2 GB in use. No timing was taken, since the swap makes it unreliable.

Raw PNGs: `/mnt/data_pool/srs-scratch/b40/feel/stills/`. Small JPGs: `build/b40/feel/stills/`.
- `sheet_move.jpg`, rows top to bottom:
  - Bike lean, before and after. The rider and bike lean into the turn and the view rolls a little.
  - Landing, before and after. Squash plus the tan dust ring.
  - Sprint on foot, before and after. FOV 65 → 71°; speed lines at the edges.
  - The ear-hop puff, then the trail under the S Main St deck (the camera stays under it).
- `sheet_canopy_falls.jpg` and `sheet_canopy_unity.jpg`, columns:
  - **b38**: the avoidance as shipped, walking the arm in.
  - **b40**: dip first, and no avoidance when the head is inside a crown.
  - **plain**: the plain spring arm.
- Findings:
  - b38's pull-in to 1.8 m gave a cramped over-the-shoulder view, with the rider filling the frame (falls 1 and 3, unity 2 and 4). In unity 4 the crown still filled half the frame anyway.
  - b40 keeps the 6 m view: unity 2 by tilting down 4°, falls 3 and unity 4 because the head is "in" a crown. The crown then sits overhead at the top of the frame, which reads naturally.
  - The plain arm is usually as good as b40. The crown model in `camera/canopy.gd` is too generous for CANOPY's new crowns.
- `bridge_on_liberty.jpg`: walking on the Liberty Bridge deck. `bridge_under_1.jpg`: the trail under the S Main St deck.
- The speed lines were too faint at alpha 0.16, so they're now 0.22 (not re-shot).

The Mac run also caught a bug, now fixed: puffs spawned beside the rider under `main.players`, where `interact/field.gd` reads `.mode` from every child (111 script errors). Puffs now go on the tree root.

## Music: the b40 score (Bennett picked "A + C layered")

- **Tracks.** `tools/audio/music_directions.py --score --write` renders four seamless loops into `game/assets/v2/audio/music_b40/`, plus a `manifest.json`. They're Vorbis q2 (~80 kbps), 5.3 MB in total.
  - **porch_day**: A, Front Porch. G major, 84 bpm, 68 bars, 3:14, −20.5 LUFS.
  - **porch_soft**: A for night and rain. 70 bpm, 48 bars, 2:45, −25.5 LUFS. Guitar harmonics, soft piano, pad; no drums.
  - **keys_day**: C, Main St Keys. A minor, 76 bpm, 60 bars, 3:09, −20.5 LUFS.
  - **keys_soft**: C for night and rain. 66 bpm, 36 bars, 2:11, −25.5 LUFS. Keys, bass, piano and vibes; no drums.
- **Variation.** Each track is a chain of 8-bar sections that change the lead, the progression, the accompaniment and the density:
  - the theme on glockenspiel, then ukulele, then both;
  - generated piano, vibes and glockenspiel melodies;
  - a "breathe" section of pad and guitar harmonics (porch), and a breakdown of keys and shaker (keys).
  The tail is folded onto the start, so the loop point is seamless.
- **`game/audio/music.gd`** (`SCORE_B40 := true`; false brings back the fragment pool):
  - Which track plays (`score_track`):
    - title screen: porch_day;
    - pause menu: keys_day;
    - inside Audio's downtown outline (Main St, Falls Park, West End): keys;
    - everywhere else (trail, parks, home, mountain): porch;
    - the `_soft` versions from 21:30 to 05:30 and in rain, storm or overcast weather.
  - Changing track crossfades over 5 s. The track you leave remembers its position and resumes there when you come back.
  - After each full pass there's a 50 % chance of a 25–60 s rest, to keep the ambience nature-first. A resting track keeps time silently.
  - Hammock: silent.
  - Festival-on-Main and the December music box fall back to the old sets.
  - Story, cutscene, parade and mission music duck the score exactly as before, through the same `duck_db` path.
  - Levels (`SCORE_DB`): porch −7, keys −9, soft −5 / −7 dB. That puts them where the old trail and downtown fragments sat.
- **Verified.**
  - `check_audio` PASS, with 2 new assertions: the track rules for place, hour, weather, title and menu; the four loops load; porch_day plays at noon on the trail.
  - `check_b37_audio` PASS (one music source; story ducking).
  - `render_b40_feel` PASS. In the real game, Falls Park gives keys_day and Unity gives porch_day, and the gains swap over the crossfade.
- **Android.** The new loops add 5.3 MB. If Bennett keeps A + C, main could also exclude the old trail, downtown, night, dawn, rain, night_city and winter fragments from every export (in `export_presets.cfg`). Only `festival_*` and `layer_*` are still used.
- **Not done.** I couldn't listen to the tracks, so I checked them by spectrogram and loudness only; Bennett should listen. `tools/check_audio.py` (the file checker) wasn't run on the new folder.

## Music directions (the 30 s samples Bennett chose from)

`build/b40/feel/music/` holds three 30 s samples, each at −20 LUFS. Descriptions are in `README.txt` beside them.
- **A_front_porch.ogg (Front Porch):** folk in the style of *A Short Hike*. G major, 84 bpm. Fingerpicked nylon guitar and ukulele under a whistleable "Swamp Rabbit" theme on glockenspiel, then ukulele, with light cajon. The closest to today's score, but built on a recurring theme.
- **B_reedy_glass.ogg (Reedy Glass):** ambient in the style of *Sable* / *Firewatch*. D with a Lydian lift, 60 bpm, no percussion. Organ pad, bowed vibraphone swells, a slow rolling piano figure like water on rocks. Leaves the most room for the nature ambience.
- **C_main_st_keys.ogg (Main St Keys):** a lo-fi warm groove. Am7–Fmaj7–G7–Em7, 76 bpm, swung. Electric piano, round bass, soft kick, cajon and shaker, a small piano melody, a touch of tape wobble. Best for downtown and menus; it could be the downtown layer under A or B.

## Frame cost

Not timed: the Mac has swap in use. By construction:
- Lean, squash and FOV are a few float ops per frame.
- The canopy dip costs at most 4 canopy segment tests at 10 Hz, on the CPU, and only near trees.
- The speed lines are 18 2D lines, drawn only while sprinting fast. Hidden otherwise.
- Puffs are 6–12 small unshaded alpha quads for 0.6 s, only on a hop or a hard landing.
- Audio adds one `in_carriageway` lookup at 10 Hz.

No per-frame GPU cost while riding normally.

## Files needing a rebake

None. No world or launch-cache data changed.

## Open issues

- The canopy model (`camera/canopy.gd` crown ellipses) is coarse on the Falls gorge banks. Once CANOPY's new crowns land, the crown height and radius metadata should match them.
- Surface audio has no gravel or boardwalk data for plain terrain. Boards still come from collider names (bridge, deck, boardwalk), and gravel only from collider names and fall leaf litter.
- Lean is visual only. Cornering speed and handling are unchanged on purpose.
- The two Settings toggles need UX's UI line (routed by main to wave 2, `docs/B40-ROUTING.md`).

- Mac copy `~/projects/srs-b40-feel` (an APFS clone of srs-b39-cast) is left for reshoots: `mac_feel.sh <outdir>` there runs the import and the stills. Delete it when b40 closes.

## Invented mechanics

- Coyote time and a jump buffer: standard platformer forgiveness, invisible to the player.
- Toggle sprint ends on its own after 0.35 s without forward input, or when stamina runs out.
- Leaf litter: off-path ground under trees crunches in the fall.
- Main St daytime chatter floor and the Unity birdsong boost: ambience rules, not gameplay.
