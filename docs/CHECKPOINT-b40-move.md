# CHECKPOINT b40 MOVE: faster skates, skating poses, skates on the feet, stronger perks, store locks, ear-hop icons

Agent MOVE, 2026-10-07. Nothing is committed. Flags to flip back: `player.gd` `SKATE_POSE_ON` / `SKATE_FIT_ON` (static vars), `explore/rabbit_ears.gd` `HEAD_EARS` (static var, `false`).

## 1. Skates go faster
| | b39 | b40 |
|---|---|---|
| cruise | 7.0 m/s | **10.0 m/s** |
| sprint | ×1.35 = 9.45 m/s | ×1.4 (`SPRINT_SKATES`) = **14.0 m/s** |
| accel | 5 m/s² | 7 m/s² (turn unchanged, 150°/s) |

- The order holds: skates cruise (10) < cargo bike (12) < bike (14); skate sprint (14) < bike sprint (18.9).
- `player.gd` `sprint_mult(mode)` is now the one place for the sprint factor.
- Missions that use skates still work:
  - Mike's 2 km skate errand is a distance, so it's just quicker.
  - The trick arena caps speed at 0.72 × cruise, so skates get 7.2 m/s there.
  - The parade float follows the rider; parade scoring is trick-based.
  - Time limits only get easier.
  - The rhythm smoke runs a skates parade.

## 2. Skate stance and speed-skater sprint (`player/locomotion.gd`)
Three new IK clips are baked on the rider's own rig at load: `motion/skate_stand`, `motion/skate` and `motion/skate_sprint`. They use the same construction as the b39 walk clips, on the kit skeleton, and the LOD1 rider gets them too. The parameters are in the `SKATE` table.

- **Stand** (stopped or airborne): knees bent, hips −9 cm, torso 9° forward, feet apart and toes out.
- **Cruise**: hips −14 cm, torso 20° forward, gentle side-back pushes (22 cm out, 13 cm back), relaxed arms. 1.2 s cycle.
- **Sprint**: a deep crouch (hips −32 cm), torso 54° forward, long strides (42 cm to the side, 24 cm back, toes splayed 29°, recovery lift 15 cm), hips swaying over the gliding leg. Arms swing side to side: the push-side arm sweeps back and up while the other comes forward across the chest. 1.0 s cycle.
- Per leg: glide under the body, push out sideways and back on its edge, lift and swing back in. The legs are half a cycle apart, so one skate is always down.
- The playback rate follows the speed (cruise 1× at 9 m/s, sprint 1× at 13 m/s).
- The sprint pose is chosen when sprinting or above 1.12 × cruise, so co-op peers show it too.
- Reduce motion doesn't touch the pose. Only FEEL's camera effects respect it.

## 3. Skates stay on the feet (Bennett's item 5)
**Cause.** The kit reused the Codex skeleton, but its shoe is bigger:
- toe at z −0.305, where the skates.glb boot ends at −0.235;
- the sole sat in the skate's wheel frame.

The boots were also copied in `_physics_process`, which reads the previous frame's pose. That's a one-frame lag, visible in a fast stride.

**Fix (`player.gd`):**
- `skate_fit(side)` scales the skate ×1.12 about its footbed and puts the footbed on the kit shoe sole (`SKATE_BED`, `SKATE_SOLE`).
- The boot bone is set to `foot pose · rest⁻¹ · fit · rest`.
- This happens in the rider skeleton's `skeleton_updated` signal (`_skate_feet`), right after the pose is applied, so there's no lag.
- A Codex rider (kit off) keeps the 1:1 copy.

**Verified (`check_b40_move`):**
- All 12 outfits in both builds share one shoe, so one fit covers every outfit.
- Shoe sole on the footbed: gap 0.0 mm.
- The toe and heel are inside the boot.
- Wheels on the ground: 1.6 mm.
- Both builds × stand/cruise/sprint/jump, 96 frames at 1.35× speed: the boot matches the foot plus the fit to 0.01 mm.

## 4. Perks you can feel (`content/progression.gd`, `data/lifestyle.json`)
- The store detail now shows before → after lines (`progression.effect_lines`), computed from the base game, e.g. "Sprint on wheels: 8.0 s → 12.3 s".
- Old saves keep what they own. The values are data, so they apply on load.
- Easy/Medium/Hard don't scale stamina or speed; the caps keep stacks bounded.

| item | b39 | b40 | felt as |
|---|---|---|---|
| BWG Smooth-Roll Bearings (perk) | wheel drain ×0.8 | **×0.65** | wheel sprint 8.0 → 12.3 s |
| Trail Flask (perk) | regen ×1.2 | **×1.5** | refill 4.0 → 2.7 s |
| Swamp Tank (perk) | fuel ×0.8 | **×0.65** | flight 6.3 → 9.6 s |
| Reedy Lens / Falls Tripod / Rabbit Radar | unchanged | | text: 70 → 120 mm, 46 → 72 ft, hints within 500 ft |
| Climber's Lungs (upg_paris_lungs) | −20 % | **−35 %** | foot sprint 6.0 → 9.2 s |
| Second Wind (earned) | +10 % | **+30 %** | refill 4.0 → 3.1 s |
| Swim Fins | −30 % | **−45 %** | sprint-swim 8.0 → 14.5 s |
| Spring Soles | +15 % | **+25 %** | jump 1.9 → 2.4 m, wheel hop 1.8 → 2.3 m |
| Trick Wax | +10 % | **+25 %** | ×1.25 points |
| Photo Club | +15 | **+25** bucks / postcard | |
| Foodie Card, Token Magnet | unchanged (+50 %, 6 m) | | |
| straw hat / sling / basket | +5 / +6 / +4 % regen | **+15 / +15 / +12 %** | |
| daypack / sunset wheels | −8 / −6 % drain | **−15 / −15 %** | |
| explorer hat / trail medal | +4 / +2 % speed | **+8 / +5 %** | walk 4.8 → 5.2 m/s |
| liberty gold paint / grip deck | +3 % | **+8 %** | bike 14 → 15.1 m/s |
| glow skate wheels | +3 % | **+10 %** | skates 10 → 11 m/s |
| paddle | −15 % swim | **−25 %** | |
| snacks: speed 4/6/7 % | | **8/10/12 %** | |
| snacks: regen 30/35/40 % | | **50/50/60 %** | |
| snacks: endurance 12/20 % | | **20/30 %** | |
| snacks: jump 12/15 %, swim 25/35 %, fuel 20 %, tricks 15 % | | **15/20, 35/50, 30, 25 %** | |
| caps: speed / regen / endurance / walk_end / swim / jump / tricks / fuel | .15 / 1.0 / .45 / .45 / .6 / .35 / .3 / .35 | **.25 / 1.5 / .55 / .6 / .75 / .45 / .5 / .5** | |

**Worst case, everything stacked:**
- e-bike sprint 18 × 1.35 × 1.25 = 30 m/s (b39 allowed 27.9);
- wheel sprint about 27 s.

## 5. Store: padlocks and vehicle-gated perks (Bennett's item 6)
- **The rule** (`progression.vehicle_lock`, called from `lock_reason`): a perk with `needs_vehicle`, or ride kit with `modes`, can't be bought until one of those vehicles is unlocked.
  - The swamp tank needs the jetpack.
  - The bearings need any ride with wheels.
  - Ride kit needs its listed rides.
  - "Unlocked" is the same test main.gd uses: owned, the B-cycle e-bike, Mike's bike after q_mike_pizza, or Free play.
- **Server side:** `lifestyle.purchase_item` already refuses anything with a `lock_reason`, so the rule is enforced in the purchase code (checked in check_b32_progression).
- **UI (`ride_store.gd`):**
  - A locked item's preview is dimmed, with a drawn padlock over it.
  - Buy is disabled and reads the reason ("Unlock the jetpack first").
  - The reason also heads the detail text.
  - It works with keyboard, controller and touch, since it's the same disabled Button.

## 6. Swamp Rabbit Ears: icons instead of the head model
- `rabbit_ears.gd`: the head ears and beads are gone (`HEAD_EARS = false`). Hop sound, puffs and pickups are unchanged.
- `hud.gd`: `EarHops`, a row of small drawn rabbit-ear pairs (cream with pink insides and a gold rim) in a gentle arc on a soft pill, one per hop owned.
  - Spent hops dim from the right; the hop just spent pops.
  - It fades in on the first midair hop and out on landing. It keeps the last state while fading, then resets.
  - No number is drawn anywhere (the check greps `_draw_hops`).
- **Placement:** the b39 arbiter, region "bc", priority 2. It sits above the prompt and toast and never overlaps them, and touch buttons and the stick are obstacles.
  - check_b40_move places it at 1280x800 with the prompt and toast up.

## Verification (headless)
- `check_b40_move` (new, 4 s): **all PASS**. Skate speeds, clips, feet fit, perks and locks, hop icons (1280x800, plus touch phone portrait with the stick and buttons as obstacles).
- `check_b37_move` PASS. Its bead asserts now read the HUD icons: N icons, 0 lit when all spent, faded out after landing.
- `check_b40_feel` PASS. `check_player` PASS (skates 10.0 m/s, `motion/skate`).
- `check_b32_progression` PASS (111). It covers the new values, the vehicle lock and refused purchase, and the before → after line. Its pause step accepts UX's Scrapbook.
- `check_lifestyle` fails on a stale harness (no `title_ui`, `ground` on its fake host). That predates MOVE.
- `render_b40_move` headless dry run PASS (44 shots, store states logged).

## Stills (Mac, Metal, 1280x800)
Two sessions: 2026-10-07 ~17:40 and the feet/hops reshoot ~18:10. Swap was 1.0–1.2 GB in use; no timings were taken.

**Small finals** in `build/b40/move/`:
- `cam_stance_stride_before_after.jpg`, follow camera. Rows: cruise before/after, sprint before/after, then two more sprint phases.
  - Cruise: knees bent, slight crouch.
  - Sprint: deep crouch, a leg pushed out to the side, arms swinging.
- `cam_cruise_after.jpg`, `cam_sprint_after_1.jpg`.
- `feet_female_before_after.jpg` and `feet_male_before_after.jpg`. Columns 1 and 3 are before, 2 and 4 after; rows are stand, sprint push, then cruise/sprint after.
  - Before: the kit's white shoe sole pokes out under the skate frame.
  - After: the shoe sits on the frame, the boot cuff is behind the heel and the wheels are under the foot, in every pose.
- `hops_midair_walk.jpg`, `hops_midair_skates.jpg`, `hop_icons_crop.png`: the ear row mid-air (4 lit, 2 spent), at the bottom centre above the toast.
- `store_perk_swamp_tank.jpg`, `store_wheels_glow.jpg` (padlock, dimmed model, "Unlock the jetpack first" / "Unlock skates first") and `store_perk_trail_flask.jpg` (before → after line).

**All raw PNGs:** `/mnt/data_pool/srs-scratch/b40/move/stills/` (44) and `stills2/` (32, the reshoot).

**Tools:**
- `game/player/tests/render_b40_move.gd` (`--only=cam,hops,feet,store`).
- `tools/mac_b40_move.sh <dir>` (`ONLY=feet,hops` for a subset).
- The Mac copy `~/projects/srs-b40-move` is kept for reshoots; delete it at b40 close.

## Files needing a rebake
None. `crown_profiles.json` is read at runtime; CANOPY should re-run `tools/build_crown_profiles.gd --write` if the canopy meshes change.

## 7. Follow cam vs the Falls bank tree crowns (main's follow-up item)
**Before.** `camera/canopy.gd` modelled every crown as a cylinder from 0.28 h, with its foot on the terrain raster. Two problems:
- At the Falls the raster is the old surface metres above the banks.
- 0.28 h is wrong for most canopy trees. Measured: oaks 0.42 h, pines 0.67 h, birches 0.45 h, magnolia 0.07 h, crepe myrtle 0.26 h, with skirts that hang to 1.2 m.

**Now:**
- Each crown is its canopy mesh's measured radial profile: the lowest and highest leaf per 0.5 m ring. These are in `game/camera/crown_profiles.json`, built by `tools/build_crown_profiles.gd --write`.
- Each tree's real foot and planting scale come from the world's planted transforms (`world.nature`), indexed once by position.

**Follow cam (`player.gd`):**
- The dip now goes deeper: up to 24° (was 16°), down to −10° (was −2°).
- It tilts in faster: 1.5 rad/s (out stays 0.3).
- It looks 0.9 s ahead along the rider's velocity.
- Under a crown that hangs just over the head, the pivot also ducks by up to 0.85 m (`CANOPY_DUCK`), bringing the lens under the leaves at eye level.
- "Head in a crown" now tests the head (1.6 m), not the pivot (2.35 m).

**Cost:** 22.3 µs per lens test (b39 model 22.4 µs, measured in the check).

**Verified by `game/camera/tests/check_b40_canopy_cam.gd`** (new; `tools/run_check.sh --fps --timeout=560 game/camera/tests/check_b40_canopy_cam.gd -- --cam --metres=300`):
- It walks the rider for real, both ways, along the 7 Falls Park paths nearest the gorge that pass trees (617 m, 4015 frames).
- Lens inside a true crown: **0 frames**.
- Separately counted:
  - 16 frames where the rider's head itself is in a crown;
  - 28 frames where, at the lens, the crown hangs to head height. No lens above the path can clear those.
- Also checked: no NaN-heightmap warnings from the rider's move or camera while walking. About 40 come from `main.gd recover_stuck`, which isn't mine.
- `render_b40_feel --cam` PASS: every Falls and Unity canopy spot keeps a clear lens at a 6 m arm.

**Planting note for HERO/CANOPY:** crepe myrtles beside the bank walks hang to the rider's head height over the path, at about (−76.6, 65.8), (−68.0, 65.2) and (−22.5, 16).

## 8. NaN-heightmap warnings (main's urgent item)
**Cause.** Terrain3D marks the Falls holes (and other cut holes) with NaN heights. A NaN vertex poisons the faces round it, and GodotPhysics warns for each poisoned face its queries touch, up to about 9 m from the hole vertex. The b36 exception only dropped the terrain body while the rider's centre was over a hole.

**Fix (`player.gd`):**
- `_near_hole`: any hole lattice vertex within 10.5 m, memoised per 8 m cell, at most 64 control-map reads on the first visit and then one lookup a tick.
- `_supported_without`: the terrain body is dropped near a hole only while an authored collider is under the rider and the terrain can't be what holds them. Either the authored surface is at or above the raster, or the rider is already below the raster. Ordinary terrain at a hole's edge still holds.
- The follow-cam ray shares the exclusion.

**Verified:**
- An idle, walk and full stream-route probe: 2983 → **0** warnings, never below the ground.
- The bank-walk check: 0 from the rider.
- Residue: `check_b37_move` still logs 213 (vs 1953 at 14:09) during its high ear-hop runs beside the Falls, and a teleport straight onto a fresh spot can log some for its first frames.

## Invented mechanics
- The sprint pose also shows above 1.12 × cruise without the sprint input, so co-op peers' sprints read the same.
- Vehicle-gated perks: Bennett asked for this; which perks need which vehicle is my mapping. The bearings take any ride with wheels; ride kit uses its `modes`.
- Skate playback rate follows speed (a pose detail).
- New numbers on every perk, upgrade, gear item and snack (table above). Bennett asked for stronger perks; the exact values are mine.
- The camera ducks (pivot down by up to 0.85 m) and tilts lower (to −10°) under low crowns. It's a camera behaviour, not gameplay.

## Open issues
- `helmet_rabbit_ears` (an earned helmet accessory, "Showpiece: soft rabbit ears") still exists as an optional cosmetic. I read Bennett's request as the hop-ears on the head. Ask him if the showpiece should go too.
- Smoke has no MOVE module. `check_b40_move` is 4 s and could be a smoke module if main wants (needs a smoke.gd registration).
