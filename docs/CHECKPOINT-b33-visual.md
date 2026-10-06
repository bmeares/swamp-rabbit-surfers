# CHECKPOINT b33 — visual: calm night windows, calm guide arrows (and a Mac load deadlock)

Bennett: "At night, the lights in windows are flickering and static-noise filled; fix this." / "the blue direction
arrows keep glitching and moving, fix them to be smooth and calm."

## Night windows

Root causes (old `world/windows.gdshader`, an additive `material_overlay` on every building / kit while `night` > 0):
1. **Per-pixel seed = static.** It was seeded with `UV.x * 17`. On the kit MultiMeshes (storefront / house / mill) UV.x
   is the texture coordinate, which is interpolated across each face, so the "per window" hash changed on every
   pixel. That produced static noise that crawled as the camera moved.
2. **Pattern re-rolled on LOD change.** It was also seeded with `INSTANCE_ID`, which changes when a kit moves to another
   LOD-tier MultiMesh.
3. **Axis flips.** The grid ran on world x or z, picked by the dominant axis of a normal taken from screen-space
   derivatives. Walls near 45° (much of the street grid) flipped axis from pixel to pixel, and large world
   coordinates made that derivative normal noisy.
4. **Misaligned second grid.** On the box / downtown buildings (`building.gdshader`, which draws its own window grid
   centred on each wall) the overlay drew a different, world-aligned 3 m grid, so the glow patches sat across frames
   and walls.
5. `sin(big) * 43758` hash (imprecise on Metal / mobile); the additive pass could z-fight its base surface; Falls Tower
   (`hero_glass.gdshader`) used per-cell `step()` lights with no distance fade (sparkle at range).

Fixes:
- New `world/night_windows.gdshaderinc`. It decides one lit state per window cell from small stable integers (a
  sin-free hash13). About 60% of windows are lit, in warm tones from 2400 K to 3200 K, with the odd cool steady one.
  Each window has its own switch-on point as `night` rises, so streets fill in gradually through dusk: nothing pops,
  and nothing is driven by `TIME`. The glow inside each pane is soft (brighter toward the ceiling). In the distance
  the windows fade to a stable average.
- `building.gdshader` now lights its own drawn windows (EMISSION, plus a per-building lit shopfront band). These meshes
  no longer get the overlay, which also removes a whole additive pass over every building (a GPU win on Deck and
  mobile).
- `windows.gdshader` now serves the kits only. Its grid runs in instance-local, scale-corrected space, where kit walls
  are axis-aligned and the numbers are small. The seed comes from the instance's position, so it stays stable across
  LOD tiers. The pass is pulled 0.05% toward the camera in view space (`skip_vertex_transform`), so it can't z-fight.
  Window edges are box-filtered.
- `hero_glass.gdshader` (Falls Tower) uses the same include and has a distance fade for the lights and the pane tint.
- `night` itself (env.gd) is a smooth function of sun elevation. No per-frame random writes were found.

## Guide arrows (`ui/mission_guide.gd`, `content/road_guidance.gd`, new `ui/guide_arrow.gdshader`)

Root causes:
- The route was re-solved with A* from the nearest graph node every second once the player had moved more than 8 m.
  Each solve could start at a different node or flip to a parallel street (and caused a hitch on the 48k-node graph).
- Every 0.3 s the arrows were re-placed on raw path vertices starting at the current segment, with a "skip < 5 m /
  < 12 m from the last arrow" rule. As the player moved, the whole set jumped to different vertices.
- Headings came from single short segments, so they snapped at every vertex.
- They were hard-edged polygons with no AA, so they shimmered.

Fixes:
- **Route hysteresis.** The route is kept while the player is on it. It is re-solved only when the goal moves, or when
  the player has been more than 22 m off the route for 1.5 s and the road node nearest them is not on the route (no
  churn in a park). The player's place on the route is an arc length (`progress`) found by searching a window around
  the last segment, so it can't jump to a later leg that passes nearby. `sample(s, smooth)` gives a point and a heading
  smoothed over ±3 m.
- **Arrows pinned to the route.** An arrow sits at every 10 m of arc length (slot k), so arrows stay still as you
  travel. They fade in and out (~0.5 s) by distance along the route, so nothing pops. Ground height (and slope tilt,
  when both ends agree) is measured once per placed arrow, so there's no height flicker. After a re-route, an old
  arrow within 7 m of a new slot glides to it with critically damped easing. Arrows are updated every frame (at most
  16), and the MultiMesh AABB is kept tight.
- **Shader.** Each arrow is a distance-field chevron with fwidth anti-aliasing, a soft halo, a lighter core, and a slow
  brightness wave that flows toward the goal. It is drawn 0.14 m above the surface with no depth write.
- The on-screen waypoint arrow eases its position and rotation. Label sizes were raised to 15 dp (UI agent request).
- The API used elsewhere is unchanged (`road.ready/path/update/remaining/instruction/destination`, `guide.target`).

## Verification

- `tools/check_b33_guide.gd` (headless, real `story_routes.json`): walk with a 3 m sideways wobble, a 18 m/s ride, a
  45 m detour, a wrong turn and onward. Result: OK. No re-route on the route, arrows on an unchanged route moved
  0.0000 m/frame, opacity step ≤ 0.03/frame, 1 re-solve for the wrong turn, 2 solves in total.
- `tools/check_b33_shaders.gd` (Mac, Metal) compiles and draws all four shaders: `build/b33-visual/shaders.png`.
- `tools/render_b33_visual.gd` (Mac, Metal, fall 21:15), before and after: `build/b33-visual/{before,after}_*.png`. Mac
  copies are in `~/projects/srs-b33/renders/`.
  - `cmp_tower.png`: the same tower over 4 frames, 0.1 s apart, with the camera dollying. Before: glow patches offset
    from the drawn windows. After: every lit cell is a drawn window, and the pattern is identical frame to frame.
  - `after_downtown_high.png`: downtown from 45 m up, with clean cells near and a smooth average far away.
  - `cmp_arrows.png`: arrows frames 0.25 s apart while walking, plus a top view. After these captures the chevron was
    enlarged to 3.2 m with a thicker stroke, and the halo fades before the quad edge.
  - `after_dusk.png` came out at `night = 0` (18:36 is still day in fall). It is not a dusk-ramp still.
- **Cache:** no launch-cache rebake is needed. The tile cache stores meshes only, and materials and overlays are
  assigned at runtime. world_builder.gd is in `CACHE_DATA`, so players' tile caches rebuild once.

## The Mac load deadlock (found while capturing)

Symptom: on the Mac (Metal), `main.begin` (Continue) sometimes hangs for good after "CONTENT bus stops". The main thread
and all 8 WorkerThreadPool threads were blocked on one recursive mutex (macOS `sample`). Main: GDScript → add_child →
GDScript `_ready` → native call → lock. Workers: ResourceLoader load tasks (.glb / .scn, PS2 tree LOD scenes in the
`--verbose` log) → lock, one of them nested inside `wait_for_task_completion`. No owner was visible, which is the
pattern of WorkerThreadPool starvation: the holder is waiting on a pool task that can't get a thread.

Bisect (Forward+, which hangs most often):
- Hung: 4 of 4 runs with the default 8 pool threads, including runs with `--b32-off` (so not `_pre_inst`) and with the
  new terrain region-map worker disabled.
- Loaded: 3 of 3 runs once `threading/worker_pool/max_threads` was raised to 32. Load took 13 s (the run seen at 111 s
  was an Ultra run).
- Mobile renderer runs hung less often (3 of 8), and Linux headless never hangs (resource threads are off there).

Fix: superseded. The `max_threads=32` line was reverted (project.godot is hashed into the updater ABI boundary). The
real fix is a cap on in-flight threaded loads, `game/world/load_gate.gd`: see `docs/CHECKPOINT-b33-deadlock.md`.
Follow-up: work out which task holds the lock while waiting. The candidates are `BaseMaterial3D` / shader updates
during threaded scene loads, or nested loads. Then cap the threaded glb requests in flight (`_glb_req`, `_mm_pf`,
`_pre_inst`) to a few, so the pool can never fill with waiting loads.

## Files

Mine: `game/world/night_windows.gdshaderinc` (new), `game/world/windows.gdshader`, `game/world/building.gdshader`,
`game/world/hero_glass.gdshader`, `game/ui/guide_arrow.gdshader` (new), `game/ui/mission_guide.gd`,
`game/content/road_guidance.gd`, `tools/check_b33_guide.gd`, `tools/check_b33_shaders.gd`, `tools/render_b33_visual.gd`.
Surgical edits elsewhere:
- `world/world_builder.gd` `_win_ok()`: `and not (_bmat != null and g.get("material_override") == _bmat)`.
- `world/world_builder.gd` `_dt_meshes`: `if night_on and _win_ok(m):`.
- `world/far_field.gd` `_make_boxes`: `... and m.mesh and w._win_ok(m):`.
- `project.godot`: `[threading] worker_pool/max_threads=32` (reverted; see `CHECKPOINT-b33-deadlock.md`).
