# b37 MOVE checkpoint

## Changes
1. **Ear hops on every vehicle** (`game/player/player.gd`): midair hops work in all ground modes (`HOP_MODES`: walk, bike, ebike,
   cargo_bike, scooter, skates, trishaw), not only on foot. Same `HOP_DECAY` weakening per hop; wheel hops start from
   `WHEEL_HOP_H` = 1.0 m (on foot `JUMP_H`). Wheels get a small nose-up pop (`_hop_pulse`) instead of the jump clip. Gold puff,
   sound and the helmet beads come from `explore/rabbit_ears.gd` unchanged (dim per hop, relight on landing). Small fix there:
   the bead list is cleared when the ears go away (stale freed beads after a 0-ear mode switch).
2. **Vehicles are solid** (new `game/player/vehicle_contact.gd`, hooked into `player.gd`; cars, Greenlink buses, trolley):
   - Roofs: falling onto a vehicle lands the rider (`on_roof`, `grounded()`), who can walk, jump and ear-hop from it. The rider is
     carried with the vehicle (position and yaw) until stepping off the edge / the vehicle despawns. Cars ignore a rider on a roof.
   - Knock: the FRONT of a moving vehicle (>1.2 m/s, closing >1.8 m/s) or any hit closing >6.5 m/s knocks the rider down for
     1.9 s (`player.knock`): on foot / skates / scooter she tips onto her back, on bikes the bike goes over sideways with the
     rider; soft low chime, a small shove away, quick get-up, 3 s immunity afterwards. No damage, no penalty. Side or back bumps
     at low speed stay the existing push-out.
   - Traffic (`crowd/traffic.gd`): `player_down(xz, secs)` holds every car within 9 m still (and the hitting car stops), so no
     car drives through a downed rider. Cars skip the rider as a lane obstacle while she stands on a roof.
3. **Canopy** (new `game/camera/canopy.gd`, static `is_in_canopy(pos)` and `occluded_by_canopy(from, to)`): uses the world's
   `tree_spots` / `tree_species` (street trees and the aerial forest) with the real `crown_radius_m` / `height_m` from
   `tree_meta.json` (x1.25 planting scale). `passive_cam.gd` (bus / trolley orbit) walks the arm in toward the vehicle until
   outside all crowns (eases back out at 3 m/s), and if even `min_arm` is inside one, tries the smallest pitch change that clears
   it. `content/framing.gd` (STORY) now rejects camera spots inside foliage or with foliage between lens and head.
   `PassiveCam.canopy_avoid` can be switched off (the pitch-clamp test does, to measure the raw orbit).

## Verification
- `game/player/tests/check_b37_move.gd` (headless, `-- --cam`): **36 passed, 0 failed**. Hop counts on foot and bike with 0 / 3 / 14
  ears (exactly N midair hops, beads all dim when spent, all relit on landing), 3 ears on ebike, skates, scooter, cargo bike and
  trishaw, decay ratio; land on a car roof and be carried 13 m; front knock (walk and bike), car stops, no explosion (peak 5.7 m/s),
  upright again, controls work; slow side bump does not knock.
- `game/camera/tests/check_b36_camera.gd` headless: **87 passed, 0 failed** (pitch test sets `canopy_avoid=false`).
  Mac render run: 85/2 (trolley zoom keys, right-mouse reading drag: the known real-time timing flakes, pass headless).
- `tools/check_rider.gd`: PASS. `tools/check_b37_framing.gd`: 39 passes, 0 failures with the canopy check in.

## Stills (`build/b37-move/`)
`bike_hops.png` (bike with ears mid-hop series), `on_car_roof.png`, `knock_off.png` (bike over on a car's front), `bus_0..2.png`
(bus orbit, shot BEFORE the crown-radius fix: bus_1 is still inside foliage), bench_/read_ orbit stills.

## Rebake
None needed.

## Open issues
- **Re-shoot needed**: the bus stills predate the crown-radius fix (real `crown_radius_m` from tree_meta; red maples are 8.8 m). The re-shoot
  on the Mac could not run: `game/world/world_builder.gd` (another agent's mid-edit) had a parse error (`var q` declared twice) at the
  time. Headless data check near a bus showed the fixed test hits crowns (52 of 121 sample points inside a crown near trees). Re-run
  `game/camera/tests/mac_stills.sh`-style render of `check_b36_camera.gd --render` once world_builder parses, and confirm bus_1/2.
  A tile's trees only enter `tree_spots` once built.
- The pitch dip under a crown steps (no easing); only when even `min_arm` is inside a crown.
- Only cars, buses and the trolley have roofs; Bike Taxis keep the old push-out.
- Touch: knock/roof need no new input.
