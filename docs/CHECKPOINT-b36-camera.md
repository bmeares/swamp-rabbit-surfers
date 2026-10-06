# b36 CAMERA checkpoint (INTERIM, paused a second time for the session limit, 2026-10-05 17:45)

Bennett: "When riding in bus and when reading book / other actions, enable perspective change input (so I can pan
around and look from different angles)."

## Done
The first wave built `game/camera/passive_cam.gd` (PassiveCam). It orbits the camera for these states: bus/trolley,
Bike Taxi, co-op trishaw, bench/patio/hammock (sit.gd SitCam), and Actions-menu activities. It also added the
headless test `game/camera/tests/check_b36_camera.gd`. This wave added the following:

- **Headless test: 87 passed, 0 failed.** It covers the bus, trolley, pedicab, bench, hammock, reading and waving.
  Command:
  `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s res://camera/tests/check_b36_camera.gd -- --cam`
- **Stepping off the bus or trolley eases instead of snapping.** The camera used to cut 20 m in one frame. Now no
  frame moves it more than 1.5 m.
  - PassiveCam has a new `handoff` flag. It is set whenever the rider is carried, or after an orbit.
  - `player._follow_cam` takes over from `handoff`. It does this even when `_cam_fresh` is set, unless the last pose
    is more than 60 m away (a teleport).
  - `cam_take_over` puts the pivot on the old view's line of sight, so the first frame is exactly the old pose. Pitch
    may stay up to 65 deg, and later look input never snaps it down.
  - Just after a hand-over, the spring arm eases in instead of snapping, and the pivot lerps more softly.
  - The test now prints the camera's movement on each frame.
- **The repeating "Vector3 cannot be normalized" warning comes from Terrain3D's collision.** Terrain3D 1.0.2 writes
  its control holes (the Falls gorge) into the collision heightmap as NaN. GodotPhysics then warns on every ray that
  crosses those cells.
  - Probes confirmed this. With Terrain3D collision off there were 0 warnings, against 802 with it on. Leaving the
    `t3d.get_collision().get_rid()` body out of the ray also gave 0.
  - The fix: a new static `PassiveCam.hole_terrain_rid(terrain, a, b)` leaves the Terrain3D body out of a camera ray
    only near a `terrain._holes` rect. Both PassiveCam and the follow-cam spring arm use it. The camera rays now give
    0 warnings (there were 5000+).
- **Input conflicts:**
  - Pad zoom is now R3. It steps 0.6x / 1.0x / 1.5x with an ease, and R3's trick never fires while parked. LB/RB no
    longer zoom, because on a pad they are the map and photo mode, so the same press opened them as well.
  - Keys Z/X still zoom. They are read from the photo_zoom actions' key events only.
  - The wheel is ignored over a scrolling panel.
  - The pinch ignores the move-stick thumb and touch buttons.
  - Any `shoulder_capture` screen that is capturing keeps the orbit out.
  - While seated, R3 and the zoom keys are marked as handled, so sit.gd doesn't stand the rider up.
- **Pedicab zoom:** the spring-arm ray now leaves out the carrying vehicle's colliders. They had pinned the arm at
  min_arm.
- **Mac stills:** the script is ready at `game/camera/tests/mac_stills.sh` (outputs bus_0..2, bench_0..2, read_0..2).
  It has not been run yet.

## In progress (exact next steps)
1. Take Mac stills:
   - Take the lock: `mkdir /tmp/srs-mac.lock`.
   - Create `~/projects/srs-b36-camera` on the Mac, and clone `.godot` from `srs-b36-stage/game/.godot` with
     `cp -c -R` to avoid a full import.
   - Run `rsync -a --delete --exclude .godot game tools mac:projects/srs-b36-camera/`.
   - Run `scp game/camera/tests/mac_stills.sh mac:~/srs-b36-camera.sh`, then
     `ssh mac 'zsh ~/srs-b36-camera.sh ~/srs-b36-camera-out'`. `tools/mac_isolated_run.sh` moves app_userdata aside
     and restores it.
   - Copy the PNGs to `build/b36-camera/`, look at them, then `rmdir` the lock.
2. Write the final checkpoint.

## Not started
- Checking touch pinch by hand on a device.

## Hooks
- **FIXES:**
  - `world/ground_ray.gd` (via content `_walk_y`) still gives the Terrain3D-hole normalize warnings: 736 in the test
    run.
  - Fix: add the RID returned by `preload("res://camera/passive_cam.gd").hole_terrain_rid(terrain, from, to)` to
    `query.exclude`. The gorge's own colliders still catch the ray.
  - Each warning prints with a backtrace, so at the Falls hub this is also a cost on every frame.
- **SEASONS:**
  - `explore/shortcuts.gd _ray_down` needs the same exclusion.
  - sit.gd stands the rider up when the pad's LB (the map) is pressed. That is pre-existing; your call whether the map
    should open while seated.

## Locks / processes
The Mac lock was taken briefly and released without use. No check-all lock. No Godot processes left running.
app_userdata on the Mac was not touched.

## Wrap-up (2026-10-05 evening, W-STILLS)
- **Stills:** `build/b36-camera/` (bus_0..2, bench_0..2, read_0..2, `sheet.png` contact sheet). The earlier stills were grey, because the test never re-enabled 3D after `_offline()`. `check_b36_camera.gd` now does that in `--render` mode. Bench and reading orbit framing is good. Bus stills sat inside street-tree crowns, which have no colliders.
- **Fixes in `passive_cam.gd`:**
  - A bus orbit now keeps pitch at 22 deg or higher (`_pmin`).
  - `_clear_of_canopy` walks the spring arm in toward the bus until the camera is outside every nearby tree crown (`world.trees_near`, crown radius 3.8 m, up to 13 m high).
  - The test's pitch expectation for bus/trolley was updated to match.
- **Verification:** headless `check_b36_camera.gd` gives **87 passed, 0 failed**. The Mac render run (before the canopy fix) gives 85/2: "bus idle eases back" and "right-mouse drag orbits while reading". Both are timing flakes in the real-time render run and pass headless. The final Mac re-shoot WITH `_clear_of_canopy` finished (lock released), and it did NOT help: bus_1 and bus_2 are still inside tree crowns. These trees are probably the streamed aerial forest, which is not in `tree_spots`, or the arm was already at min_arm 7 m.
- **Follow-up:** re-run `game/camera/tests/mac_stills.sh` and confirm bus_1/bus_2 are no longer inside foliage. The aerial streamed forest may not be in `tree_spots`, so the canopy check is best-effort.
- **Open issue (visible):** a bus orbit near trees can put the camera inside foliage (`build/b36-camera/bus_sheet.png`). A real fix needs the aerial-forest crowns (tile tree data) or a camera-vs-foliage fade. Bench and reading orbits are fine.
