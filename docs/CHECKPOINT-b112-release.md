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

## Release verification

The source for both GitHub tags is [46e9b95](https://github.com/bmeares/swamp-rabbit-surfers/commit/46e9b9561df448cff24f6d14f7f2ba2f63f8c252). The full release suite passed all 22 modules.

- The parcel test ran 14,006 exterior approaches over 342 tiles. The original builder let 1,934 approaches cross a wall. The new builder stopped all of them. The storefront bake measured 1,644 wall spans across 66 buildings. The route check sampled 11,206 segments. Its one apparent sidewalk gap was below pavement on a slope. The detailed mesh matched at rider height.
- All 27 local Party runs passed at 2, 8 and 12 players. Duck Derby and Big Ball each passed a host and guest round through the local relay. The exported Linux content also completed 12-player Duck Derby, Big Ball and Falls Park Plunge runs in the stable engine. Duck Derby was inspected with both Mobile and Forward+ using software Vulkan.
- The Linux pack passed 690 High and 220 Ultra tile checks, plus the building, water and sound regressions. Both the old and new Linux launchers started the signed update. The two 2.69.0 test slots loaded in Story and Free Play with their original balances, bikes and winter season.
- Android and Windows passed package and resource checks. All 14,375 entries matched between the standard Mac pack and the full Mac app. The Deck seed suite passed 41 checks. The three graphics files in the installed pack matched the previous recording. No physical Deck, Windows, Mac or Android gameplay session was used for this release.
- Godot logged cleanup warnings when the headless tools exited. The smoke harness also logged the same two missing current-scene messages during simulated slot changes as the previous release. The separate upgrade tests set the current scene and exercised the actual saved slots.

An in-game Linux or Steam Deck update downloads 762.3 MB. The Android patch from 2.69.0 is 45.5 MB. Use **Settings → Game updates** and restart to load the new version.

## Publication on December 26, 2026

The [main release](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/update-2.70.0) and [full Mac app](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/installers-2.70.0-mac1) are available from the [download page](https://swamprabbitsurfers.com/). The native update went live at 6:19 pm EST.

Publication was authorized in the development chat. Notice at 5:26 pm EST covered GitHub, the download page, the signed feeds and rollback. All 18 hosting and 14 proxy tests passed at the release commit. The GitHub canary and all 14 new files passed anonymous full-download verification. The host had 10 GiB available before promotion. No nginx change was needed.

Six signed channels matched the archive before and after promotion. All 125 previous URLs and all 126 URLs in the new feeds passed the public length and byte-range checks. The previous feeds are in `/srv/swamp-rabbit-surfers/release-meta/channels-20261226T231830Z/` on the update host. See [channel rollback](../deploy/RELEASES.md#routine-release-after-the-transition) to stop further installation.

After publication the in-game HTTPS updater in an isolated Linux profile reported 2.70.0 as current, downloaded the full 762,328,692-byte content pack from the public service, verified it and selected it for the next start.
