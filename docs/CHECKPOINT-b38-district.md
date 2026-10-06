# b38 DISTRICT checkpoint

Bennett: "The fence is between Tina Belge and the player during conversation before the trees and park mission."

## Cause
All four district crew scenes (groundbreaking, plan review, workers' lunch, first trees = Knox steps 1-4) play where the rider stands
at the "Future home" sign, and the crew is cast 2-4 m in front of the rider. The site hoarding (3.4 m collider wall) runs right through that line,
so Tina and Knox stood on the lot side of the fence with the rider outside (probe: rider->Tina ray hit the hoarding collider 0.3 m ahead).
The b37 framing check never caught it: it staged district scenes at Knox's spot with the "before" presentation (no fence), and it only
raycast camera->head (the crane camera looks over a 2.4 m fence).

## Changes
- game/district/district_kit.gd: `hoarding()` takes an open site gate (`gate`, `gate_r`); new `hoarding_runs()`; yellow gate posts at the opening.
- game/district/district_view.gd: gate picked on the fence line 11 m along from the sign (GATE_R 7.5 m each way, so the sign board is never in the opening); no panels or colliders in it; colliders are now one per standing run; `fence_between(a,b)` analytic sight-line test (stored fence_segs).
- game/district/district.gd: `scene_stage()`, `stage_scene_rider()` (rider to the gate mouth, 3 m outside, facing in), `sight_blocked(a,b)`.
- game/content/world_missions.gd (one line, approved by main): `district_use` calls `d.stage_scene_rider()` before `cs.play(scene, ...)`.
- game/content/framing.gd: `check()` now also tests a chest ray (camera->chest), the district fence between camera and head/chest, and the district fence between the rider's eye and the speaker. Shots failing this are re-angled by `best()`.
- New probe game/district/tests/probe_b38_scenes.gd: stages each district scene at the site (site presentation, correct stage), reports what stands between camera / rider / each actor; `--stage` mirrors the hook, `--render --out=` for stills.

## Verification
- probe_b38_scenes.gd --stage (headless, and Mac render): 16/16 lines pass, all four scenes, 0 fails. Unstaged (rider where it stands at the sign): groundbreaking can still have the sign board between rider and Knox (4 fails), which is why the hook exists.
- tools/check_b37_framing.gd: passes=39 failures=0. game/district/tests/check_b36_district.gd: 130 passed, 0 failed.
- Mac stills (M1 Metal): /home/bmeares/projects/swamp-rabbit-surfers/build/b38-district/ (also /tmp/b38_district/staged), e.g. district_tree_planting_00_tima_belge.png, _02_tima_belge.png: Tina and Knox in clear view, open gate and gate post visible, no fence.

## Audit of other scenes
groundbreaking, plan_review, workers_lunch, tree_planting: all fixed by the gate + staging (same spot). pre/post:q_knox_district (Knox's own talk) are not at the site and have no hoarding. The ribbon-cutting (post:q_knox_district) plays in the finished ("built") district: the hoarding is gone.

## Rebake / open issues
- No rebake needed (district view is runtime-generated).
- Unstaged groundbreaking would still have the sign between the rider and Knox if some other path plays it without district_use (none known).
- The ribbon-cutting is not rendered in the probe (built presentation has no fence); not checked visually this round.
