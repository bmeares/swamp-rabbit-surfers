# 2.70.0 (b112) • Ride the rapids

## Party Mode

- **Duck Derby** has a continuous current through the fork and over the falls. The ducks bob with the waves, riders stay seated and the paddles leave wakes. Watch for the logs as you line up a ramp. The camera follows the pack under the bridge and picks up the winner from the far bank. Even a slow duck clears the last shelf and splashes into the pool.
- **Big Ball** remembers where you aimed when you released a kick. Celebrations last 1.2 seconds and the clock keeps running. The side that gave up the goal gets the next kickoff. A five-goal lead wins early.
- **Market Rush** counts short throws that reach the counter. **After Dark** awards a contested firefly to the closest player in reach and counts fireflies already flying to a jar at the buzzer. **Fort Fight** and **Lily Pad Bump** handle rebounds and repeated contacts more consistently.
- **Greenville Cup** uses crossing time to order close finishes. Finished karts stay out of the way. Braking cancels a boost.
- Removed the looping crowd cheer from Party Mode. The goals, splashes, countdown, music and celebration animations remain. The short sound player also skips looping clips.

## Free Play

Building walls stop a rider approaching from either side. Downtown facades have collision while the detailed buildings load. Buses, pedestrians and moving car roofs respect walls when they move the rider. One sustained impact produces one bump. Steer away from a stop without backing up first.

The follow camera checks the path from your rider to the point it looks at and leaves room at the lens. It can pull in quickly at a tight corner. Switch views with D-pad left or V.

Find **Trick challenge** under **Scrapbook → Journal → Activities**. Hold R3, K or Trick for two seconds on a moving bike to start a streak. On a longboard the same input starts a manual with a separate personal record. Try a scooter trick or a skate twirl in the air, land cleanly and link the next move within three seconds. The Journal suggests a new goal based on your records.

## Build and check

Use Godot 4.8 stable and the [native release procedure](CHECKPOINT-b107-release.md#making-the-next-release). The updater stays on ABI 7. After changing downtown models, their footprints or terrain, regenerate the measured storefront spans after import and terrain preparation. The tool samples the detailed mesh at three heights above the street. It stores only the parts of the survey edge where the model has a wall. Omit `--write` to compare with the checked-in result.

```sh
godot --headless --path game -s ../tools/bake_storefront_walls.gd -- --write
```

Rebuild the launch caches, static detail and both tile seeds when the builder changes. Run the following from the project root with the stable engine on PATH. The passenger camera check requires `--cam`.

```sh
tools/run_check.sh check_building_walls
tools/run_check.sh --fps check_rider_walls
tools/run_check.sh --fps check_camera_walls
tools/run_check.sh --fps check_passenger_camera -- --cam
tools/run_check.sh --fps check_bike_tricks
tools/run_check.sh --fps check_soundtrack
tools/run_check.sh --fps tools/party/check_ducks.gd
tools/run_check.sh --fps game/games/tests/check_gameplay.gd
bash tools/party/play_check.sh
bash tools/party/net_check.sh ducks
bash tools/party/net_check.sh soccer
tools/run_check.sh --timeout=550 check_party_door -- --no-opening
tools/run_check.sh check_city_tile_seed -- --quality=High
tools/run_check.sh check_city_tile_seed -- --quality=Ultra
bash tools/smoke/run_smoke.sh
```

The native builds reuse the Deck graphics data from 2.69.0. An uncached shader can compile on first use. The browser edition ships separately.
