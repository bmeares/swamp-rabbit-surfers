# CHECKPOINT b34: flicker of guide arrows and street lights while biking

Bennett (2.12.0): "When biking on street, the blue navigation arrows flicker" and "When biking, the street lights flash
and flicker (just like navigation arrows)."

Scope was cut mid-round, so this pass was short. These fixes come from reading the code. There were no Mac frame
sequences and no full-game ride probe.

## Root causes

What the two share is fast movement combined with objects that are re-placed from `_process`, plus physics
interpolation. Interpolation is on for the Deck and the Low/Basic tiers (`main._apply_physics_tier`: 30 Hz ticks with
interpolation).

1. **Arrows (`ui/mission_guide.gd`).** Every frame `_tick_arrows` re-sorted the live arrows by opacity before writing
   the MultiMesh. Instance *i* therefore changed which arrow it drew each time one fade crossed another, and
   `visible_instance_count` jumped with it. At bike speed an arrow fades in at the front and out at the back about
   once a second, so the re-sorting was almost constant. Under physics interpolation, the renderer draws a re-assigned
   instance between its old and new arrow's positions for a frame, which reads as flicker and jumping. The b33 stub
   check never caught this because it checks the arrow dictionaries, not the MultiMesh slot each arrow lands in.
2. **Street lights (`world/world_builder.gd` lamp pool).** Every 0.25 s `_retarget` gave pool light *i* to the *i*-th
   nearest lamp and hard-switched the rest. On a moving bike the distance order changes constantly, so:
   - lit lights jumped between lamps. Under interpolation, a jumped light was drawn sliding across the street.
   - lamps at the edge of the set popped on and off.
   - on the Mobile renderer, with a cap of 8 nearest, the pool edge is only about 30 to 60 m away, so pools popped
     near the rider.
3. **Mobile renderer light budget (High tier and phones are on Mobile).** The pool capped itself at 8 omni lights
   (fewer when hero lights are in range) and 8 cobra spot lights. It did not count the bike's own lights: the
   `CycleTaillight` omni and the `CycleHeadlight` spot, which exist only on bike or e-bike after sunset, plus the
   helmet-lamp spot. Those pushed the street piece under a cyclist past 8. The world_builder comment notes that past the
   limit, Mobile lights a mesh with none of its lights, so the pieces flashed as light pairing changed. This is the
   cause that is specific to biking.

## Fixes

- **`game/ui/mission_guide.gd`:**
  - Each arrow owns one MultiMesh slot (`slot`, from `_free_slot()`) for its whole life, and the instances are no
    longer sorted.
  - Unused slots are written at zero opacity. `visible_instance_count` is a constant `ARROW_MAX` (0 when there is no
    route).
  - `road_arrows.physics_interpolation_mode = OFF`, because the arrows are placed from `_process`.
  - If all 16 slots are busy (old arrows still fading out), a new arrow waits a moment for a slot.
- **`game/world/world_builder.gd`:**
  - `_retarget(near, pool, energy, cap)` now uses stable assignment. A lamp keeps its light while it stays in the set,
    and a light moves to another lamp only after it has faded to dark.
  - `_keep_served` gives lamps that are already lit a 10 m preference (hysteresis), so the edge of the set does not
    churn.
  - The new `_fade_pools` runs every frame and fades lights in and out in about 0.35 s (`LAMP_FADE` 3/s). Energy is
    `base × night × level`.
  - Pool lights are set to `PHYSICS_INTERPOLATION_MODE_OFF`.
  - On Mobile, a pool never shows more lights than its budget. That includes lights that are still fading out, and
    porch lights take what the lamps leave.
  - The new `_rider_lights(cam)` subtracts the riders' own lamps from the omni and spot budgets. It counts lamps
    within 80 m in groups `srs_rider_lamp` and `srs_gear_lamp`, capped at 2 each.
- **`game/player/player.gd`:** the bike head and tail lights join the group `srs_rider_lamp`.

## Checks

| check | result |
|---|---|
| `tools/check_b33_guide.gd` (Linux headless) | OK, 0 fails (still 0.0000 m/frame, opacity step 0.030) |
| `tools/check_b34_lamp_pool.gd` (new: riding past a lamp every 25 m at 9 m/s, cap 6) | OK: 0 light jumps, at most 6 visible, energy step 0.070/frame (a fade, not a pop) |
| 600-frame boot (`--quit-after 600`, isolated XDG) | exit 0, 0 script errors (run twice, the second after the last edit) |

`tools/check_b34_flicker.gd` is a full-game night bike ride up S Main St. It measures MultiMesh slot remaps, the
interpolated draw error for arrows and lamps, the number of lights per street piece, and camera step judder. It is
written but **was not run** because of the time cut, so treat it as unverified.

## Open

- There are no Mac frames or before/after numbers from the real game. The next QA pass should ride a bike at night on
  S Main St (Deck tier, and High on Mobile) and look at the arrows and lamp pools. Running
  `check_b34_flicker.gd -- --cam [--deck]` would give numbers.
- Desktop High runs 60 Hz physics with no interpolation, and the camera updates on the physics tick. On a display
  faster than 60 Hz, or when the frame rate dips, bright small objects (lamp heads, chevrons) can strobe at speed. If
  Bennett still sees flicker on desktop, the hook is `main.gd` `_apply_physics_tier`:
  `get_tree().physics_interpolation = true` for all tiers. That is the cutscene agent's file, so it is not changed
  here, and it needs a check that nodes moved in `_process` (crowd, traffic) still look right.
- **Cache:** `world/world_builder.gd` is in `CACHE_DATA`, so players' tile caches rebuild once. The change touches
  runtime lights only, not cached meshes.
- `project.godot`, `main.gd`, `content.gd` and data json were not touched. Nothing is committed.
