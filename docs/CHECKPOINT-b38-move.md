# b38 MOVE checkpoint

## Changes
1. **Knockdown only from a moving vehicle's front** (`game/player/vehicle_contact.gd`). The old rule also knocked on any hit closing
   faster than 6.5 m/s; that is removed. A knock now needs all of: the rider is inside the front arc (ahead of the nose, `l.y > half.y - 0.15`
   and within the width + 0.6 r), the vehicle drives forward along its own forward vector faster than `FRONT_MIN_SPEED` 1.5 m/s
   (a reversing, stopped, crawling or parked car never qualifies), and the relative velocity along the front normal closes faster than
   `FRONT_MIN_CLOSING` 1.8 m/s. Side, rear and roof contacts and stopped/slow cars never knock; they stay the gentle `Crowd.push_out`.
   Buses and the trolley use the same rule. (Parked cars placed by world_builder are not in `traffic.cars` and have no contact at all;
   a stopped traffic car is covered by the speed threshold.)
2. **Higher hops** (`game/player/player.gd`): `JUMP_H` 1.2 -> 1.9 m (on foot), `HOP_H` (ground bunny hop on every wheeled vehicle)
   0.5 -> 1.8 m, `WHEEL_HOP_H` (midair ear hop base on wheels) 1.0 -> 1.5 m. One hop clears and lands on a 1.55 m car roof. Ear hops
   still add per hop with `HOP_DECAY` 0.93; gravity, jetpack, plane, stairs/step-up code untouched. Note `check_b35_explore.gd`
   uses `reach_height` from the same constants, so its model follows automatically.
   Measured apex (headless): walk 0 ears 2.0 m, bike 0 ears 1.9 m, walk 3 ears 7.1 m (model 6.84), walk 14 ears 18.5 m (model 18.0).

## Verification
- `game/player/tests/check_b37_move.gd -- --cam` headless: **52 passed, 0 failed**. New cases: rear, side, left side contact = no
  knock; front of a stopped (0 m/s) and crawling (0.8 m/s) car = no knock; fast side collision = no knock; reversing car = no knock;
  front of a moving car = knock; one hop from beside a car lands on its roof (walk 1.91 m peak, bike 1.81 m peak, both `on_roof`);
  apex checks per 0/3/14 ears against `reach_height` (+ slack for per-frame sampling).
- `game/camera/tests/check_b36_camera.gd -- --cam` headless: 87 passed, 0 failed (the `store_string` null errors are the test's
  own log write, unrelated). NB it needs `-- --cam`, without it the first check fails.
- `tools/check_rider.gd`: PASS.
- Mac render run (check_b37_move + check_b36_camera `--render`): camera 85/2 (trolley zoom keys, right-mouse reading drag: the same
  real-time timing flakes as b37). Move render run 48/4: beads relit on landing (walk 14), the two hop-onto-roof checks and
  `bike single hop 1.65 m`: all timing flakes under real-time rendering (they pass headless at fixed fps).

## Stills (`build/b38-move/`)
- `bus_0..2.png`: bus orbit near trees, verified now (b37 open item): lens is outside the crowns, only crown edges frame the shot.
- `bike_hops.png`, `on_car_roof.png`, `knock_off.png`, `bench_*`, `read_*`.
- `hop_onto_car_roof.png` / `hop_over_car_midair.png: NOT USABLE`. The test car happened to sit under a red maple and the follow camera
  ended up inside the crown (mid-air shot is black). Hop-onto-roof is proven by the headless test instead.

## Rebake
None.

## Open issues
- The ordinary third-person follow camera has no canopy avoidance (only the bus/trolley orbit does). Hopping up beside a tree can put
  the lens inside a crown, as seen in the hop stills. Worth a follow-up (reuse `camera/canopy.gd`).
- Rider hopping from higher up onto a bus (3.1 m) needs ear hops; one hop clears cars only.
- Mac copy left at `~/projects/srs-b38-move` (can be deleted); the Mac userdata dir was restored. Lock released.
