# 2.69.0 (b111) • Ride together

Godot 4.8 stable, native ABI 7. Existing slots and launchers remain compatible.

## Playing together

Press Start on a second controller. In split screen each rider has a map in the upper right, an arrow in their partner’s color and a separate orange arrow to the current destination. The arrows turn with each camera. The host sees the most distant guest. Each guest follows the host and can press D-pad up for a reminder. Pause → Friends → Regroup brings everyone back together.

Player 1 starts chapters and handles conversations. The first six chapters now have work for a local partner.

- Finish the first bike lesson, then press X beside the pizza carrier to take the box. Either rider can bring it to Walt’s bell.
- Split up to hear the neighbors’ wishes, scout ahead of the trishaw and light the trail lamps.
- Share the concert chart. A second hit on the same note earns no extra points. The player who starts a hold can finish it.
- Pick up and deliver welcome bags, help at Bike Valet, round up the kits and hand out flyers.

Temporary jobs and assist counts clear on reload. The host keeps the story save. The finale and remote story roles are unchanged.

The cottage uses one overhead camera with independent movement. A guest can open the cottage when the host is nearby, use furniture and take everyone outside. Decorating stays with Player 1. The catalog prepares its first preview on entry.

With two local players choose **Team games → Together vs. computer** for Big Ball, Market Rush and Fort Fight. Party Mode remembers the preference, control hints, automatic acceleration and steering assistance. Online team assignment stays separate.

## A ride around town

- **Pause → Tonight** offers three outings appropriate to the season, weather and time of day. Directions preserve an active story route. Complete the ornaments, Santa’s garland, skating and bridge lights to unlock the Christmas on the Reedy postcard frame. Previous visits count.
- Chain bike tricks, land cleanly and beat your own wheelie record. Try stopping by the water or sitting quietly near the trail. Either local player can find secrets.
- Street paint, brickwork and crosswalks fade to their average color at a distance. Adjacent strips share the overlap. Washington Street storefronts meet the sidewalk, zoo planters follow the grade and Fluor Field’s scoreboard piers block riders.
- Winter branches retain their silhouettes farther away. The winter invitation starts loading the relevant tree cards in pairs while the player reads. Winter light, windows, shadows and dormant grass have a warmer palette.

## Sound

Settings → Sound cycles between the full soundtrack, artist recordings only and nature sounds only. Pause shows the current piece. The recordings setting alternates Ben Lord’s performances during a ride and keeps Steve Eager’s concert. With nature sounds only the concert clock can still advance. The four supplied recording files are unchanged.

Nine original riding pieces rotate with breaks for city sounds. The December music box visits one break in four. Each Party game or track has its own original theme. The final stretch adds brushes and shaker at the song tempo. The main recording stays at its original pitch.

## Rebuilding

Use the setup and bake order in [the native release procedure](CHECKPOINT-b107-release.md#making-the-next-release). Before importing a fresh asset tree, run these from the repository root with the project’s instrument samples available.

```sh
python3 tools/audio/river_band.py --write
python3 tools/texture_imports.py --tree-cards --write
```

The geometry, season and version inputs must be final before baking. Build both High and Ultra tile seeds in full. The desktop export calls `compact_release_data.stage_desktop` on a separate copy. It compresses the search index and story routes and stores identical entries only once across the two tile archives. Use the same staging step for the portable Mac app before replacing its terrain library, then compare all pack members with the Mac channel pack. Android uses ZIP compression.

The new Linux installer ships a small index into the content pack in place of a second copy of the Deck graphics data. Its first download screen can compile graphics normally. Once content is present the launcher can install the matching cache before gameplay. The game can also install it on an update from an earlier launcher. No prepared graphics were removed from the content pack.

## Focused checks

Use `tools/run_check.sh` with a Godot 4.8 stable executable for the following checks. Run the tile check after both new seeds exist.

```sh
tools/run_check.sh check_split_navigation
tools/run_check.sh --fps --timeout=460 check_cottage_coop -- --cam
tools/run_check.sh --fps --timeout=460 check_story_helpers -- --cam
tools/run_check.sh --timeout=460 check_b48_local_coop -- --cam
tools/run_check.sh --timeout=460 check_tonight
tools/run_check.sh --fps check_bike_tricks
tools/run_check.sh check_wildlife_encounters
tools/run_check.sh check_paving
tools/run_check.sh check_winter_canopy
tools/run_check.sh check_soundtrack
tools/run_check.sh check_music_volume
tools/run_check.sh check_b53_audio_assets.py
tools/run_check.sh check_b78_audio.py
tools/run_check.sh check_city_tile_seed
tools/run_check.sh check_pipeline_seed.py
bash tools/party/play_check.sh
bash tools/party/net_check.sh
bash tools/smoke/run_smoke.sh
```

The Cancer Survivors Park ledge did not reproduce over 1,413 samples and 24 walking and cycling runs. The park geometry is unchanged. The street audit still reports a small trunk road overlap near Academy and shallow sidewalk burial near the Reedy. The older world audit has separate memory and Liberty Bridge triangle budget findings.
