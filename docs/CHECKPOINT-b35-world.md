# b35 WORLD checkpoint (wave, no beards on women, parked cars / traffic, Falls Park stair voids)

## 1. Waving arm stays attached
Cause: the Codex `wave` clip raised the right upper arm about 120 degrees. On the stylised bodies the shoulder joint sits up to
7 cm outside the torso shell (slim, female and child builds). The sleeve dome is 5.5 cm down the bone, so it swung clear of the torso and the arm looked detached.
- New `assets-src/npc/wave_clip.py`, `bake_wave(arm, rig=...)`. It starts from the idle pose at the matching phase. The upper arm goes out to the side a little below shoulder height (about 78 degrees), and the elbow is bent so the forearm stands beside the head. The hand swings side to side from the elbow 3 times per 2 s loop, with a lagging wrist. There is a slight body lean and head tilt toward the hand. Only rotations are used, except that while the arm is up the arm root slides in under the torso's own shoulder (joint x -> torso half width - 0.4 arm radius; this is 0 on builds whose shoulders already cover it). Quaternions are kept sign-continuous so Godot's interpolation does not flip.
- `assets-src/npc/build_npc_stylised.py` calls it (`_bake_wave`) for the NPC libraries, the riders and the player wardrobe, so a full rebuild keeps it.
- Re-exported (CLI over the saved .blends, same export settings, then `tools/dedupe_textures.py` to restore the shared-ORM URIs, then `godot --import`): all 20 NPC library glbs (+LOD1), the 4 legacy bodies, rider casual/cycling/furman/jogger (+LOD1) and rider_wardrobe male/female (+LOD1). The riders and the wardrobe now have a `wave` clip, so the existing player code paths start using it: `player.celebrate()` (mission complete) and concert_track's `hold_clip = "wave"`. rider_skater is skipped (its baked clips have no `idle`; skaters never wave).
- **Not fixed (not my file):** the Actions menu "Wave hello" (`game/content/actions.gd make_clip`) still builds its own procedural both-arms swing from `idle`. Suggested one-line fix for its owner, at the top of `make_clip`: `if item[3] == "wave" and p.rider_anim.has_animation("wave"): p.hold_clip = "wave"; return`.
- Verified: Blender Cycles lineups before/after, and Mac Metal frames of the real glbs through content.npc_body / player.wardrobe_rider: 8 phases of the loop plus close-ups. Arms stay attached on every build, the child, the elder and the player.

## 2. Women never have beards
Only the male adult NPC glbs carry `face_beard`. content._dress picked face/hair at random when the dict had none, so a male rig in a sundress with a bob could get a beard, and so could two named "they/them" NPCs on male rigs with feminine names.
- `game/crowd/crowd.gd`: new static `pick_look(n)`. Every generated person gets an explicit, id-seeded hair and face: the beard only on male adults with short hair (crop/curls/afro/bald/cap), never with long/bob/ponytail/bun, and never in a sundress (the sundress is now women only; a male draw becomes casual). `npc_dict()` uses it, and so do `game/world/zoo.gd` (visitors) and `game/world/airport.gd` (ramp crew).
- **STORY's JSON, one field only:** `"face": "oval"` was added to `june_bell` and `coach_lena` in both `data/npc/npcs.json` and `game/data/content/npcs.json`. Both were bearded before. Nothing else in those files was touched. ("oval" is in check_content.py's FACES.)
- Verified headless: 480 generated people over 40 seeds through the real content.npc_body. 35 had beards, 0 of them women, sundress or long hair. LOD0 and LOD1 agree. All 61 named NPCs: the only beards are Carlos Mendez and Ellis Cho (men). Mac crowd lineup: `build/b35-world/wave/crowd_lineup.png`.
- Story/event bodies built in content-owned code (story_parade, events.gd) still go through content's random pick. Santa is male with a beard, as intended.

## 3. Parked cars and traffic
- `game/world/world_builder.gd _parked_cars`: a new `_parked_bay_ok()` keeps a Main St bay only if the car's nose, centre and tail stay out of every other carriageway, off Main's own lanes (3.2 m each side of its centre) and off bridge decks. Bays on a Main St bridge way are skipped. Lots: the nose, tail and both ends of a stall must be off every street. Before the fix, 21 cars sat on drawn carriageways (15 in the NOMA Square / Court Plaza pedestrian ribbons, 6 on an overlapping primary); now there are 0. In the headless world build, 0 parked cars come within a moving car's half width + 0.15 m of any traffic lane (`parked_stats.bays_dropped` = 21).
- `game/crowd/traffic.gd`: backstop. Parked-car centres (read once from world_builder `_parked`, which the build cache holds) count as obstacles in the 10 Hz obstacle scan, within 2.0 m of a car's line. Bays emptied by a festival closure are skipped. Main St closures themselves are unchanged and still empty the bays.
- `traffic.gd` stall rule: a car held by a non-player obstacle now counts as stalled. Before this change `tools/check_traffic.gd` FAILED (a car stood 108-116 s behind a person standing on a living street). It now passes: 0 overlaps, longest stand-still 14 s, mean 3.89 m/s. `check_traffic_spacing` passes, and `check_crowd` is ok through trolley/cabs. That run ends in a UI-owned player.gd / ControllerUI stub error, not mine.
- Mac still: `build/b35-world/poses_out/noma_sq_parking.png`. Cars sit in the angled bays; none are on the plaza.

## 4. Falls Park stairs / raised walks you could walk under
Cause: the GIS flat-path benches (`falls_district.gd _bench_emit`) and their bench stairs stand 2-6 m above the Terrain3D ground on the gorge banks, NW of the park (around -150..-180, 185..200), at RiverPlace and in the NE stretch (230..252, 396..442). Two problems:
(a) Where a walk ended raised (at a junction with another raised walk or stair), its two side walls left the cross-section open: a doorway under the treads. A headless probe found 13 such ends, all open.
(b) The side walls stopped at the DEM sample - 0.4 m, which can be metres above the drawn ground.
Fix:
- Side walls now go down to min(DEM, Terrain3D) - 0.4 m (`_ground_low`).
- Every walk end more than 0.35 m above the ground gets a stone end wall flush under the walk (103 caps; they share the existing retaining-wall mesh and its double-sided collider).
- Probe after the fix: 0 open raised ends (of 46). Walls are closed laterally under all but 20 of 445 raised samples; the rest are under the S Main St bridge approach at RiverPlace and one stretch at (247..252, 396..400). Both are deliberate wall gaps where a trail crosses, so they were left alone.
- The tier stairs (west SRT -> shelf) were already solid: no void over 1.3 m. The Eugenia Duke bridge is a bridge, so space under it is correct.
- Mac stills: `build/b35-world/poses_out/*.png` and contact sheets `build/b35-world/sheet_[0-3].jpg`. Several raised walks now read as tall stone retaining walls (solid).
- `check_falls_district` PASS. `check_falls_benches` FAILs the same 3 items with and without my change (Wyche Pavilion steps and cross-slope; already there).

## Cache rebake
- **Yes, the world/launch build cache.** The parked-car data (`_parked`, in the build cache / `data/bootstrap`) changed, and the falls district walls/caps are built at runtime (no cache). The release agent should rebake the launch caches so shipped builds drop the plaza/bridge bays.
- glb re-exports: the NPC library, riders and wardrobe (import cache refreshed on Linux and in the Mac copy `~/projects/srs-b35-world`). Exports need the reimport, which `--import` does.

## Files
- New: `assets-src/npc/wave_clip.py`
- Changed: `assets-src/npc/build_npc_stylised.py`, the npc/rider .blends and glbs (`game/assets/v2/npc/*.glb`, `game/assets/v2/rider/rider_{casual,cycling,furman,jogger,wardrobe_*}*.glb`)
- Changed: `game/crowd/crowd.gd`, `game/crowd/traffic.gd`, `game/world/world_builder.gd` (parked section only), `game/world/falls_district.gd` (bench walls/end caps), `game/world/zoo.gd`, `game/world/airport.gd`
- One field each in `data/npc/npcs.json` and `game/data/content/npcs.json` (see 2)
- No edits to game/player, game/content/*.gd, game/ui, main.gd, project.godot.

## Open
- actions.gd "Wave hello" (see 1).
- The raised GIS walks on the gorge banks stand metres above the Terrain3D ground, so they read as tall walls. Lowering the walks onto the ground (or raising the terrain under them) would be a bigger terrain/bench change.
