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

## Release checks

The native release comes from `27d3ddc`. The three release commits include the gameplay and data changes, a guard for meshes that return to the pool during graphics preparation, and the Steam Deck recording.

- All 22 smoke modules, 18 hosting tests, 14 proxy tests and the US English check passed. The local Party run covered all nine events with two, eight and twelve players. The online relay round-trip also passed.
- The Linux pack passed 690 High and 220 Ultra city tile checks. Tests opened the compressed datasets in the engine and compared the three Deck graphics files against the originals byte for byte.
- An isolated 2.68.0 launcher mounted the signed 2.69.0 update. Story and Free Play test saves both kept their balances, winter season, bike and slot. The fresh 2.69.0 launcher also loaded the signed pack.
- The Deck replayed Main Street, Camperdown, Falls Park, West End, seasonal changes, split-screen delivery and the cottage. The new recording retained all 281 previous shader files and added 13. The refreshed Linux pack changed only those three prepared graphics entries out of 14,355. An isolated copy of the installed game upgraded from 2.68.0 and resumed play. The launcher installed 12 missing shaders and 16.1 MiB of pipelines on that device.
- The final Deck control test identified the built-in pad as device zero and read each simulated controller separately. Player 2 took the pizza, got delivery directions and walked 2.44 m in the cottage with Player 1 stationary. With two extra pads attached, the second simulated controller had device ID 2.
- Windows and Android passed package and resource checks. All 14,352 content entries matched between the two Mac editions. Those three platforms still need on-device playtesting. The browser edition is separate.
- Godot reported cleanup warnings on test exit. The graphics recording mode without the drawing thread also logged render-thread warnings. The signed Deck upgrade reached gameplay and reported zero failed starts after settling.

## Size

Measured in decimal MB. Installed sizes count extracted files and one active content pack, before runtime caches, saves or a retained previous version. The downloads below represent a fresh install. Existing ABI 7 launchers download the full content pack in this release.

| Edition | 2.68.0 | 2.69.0 | Saved |
| --- | ---: | ---: | ---: |
| Windows installed | 884.0 | 840.2 | 43.9 |
| Linux and Steam Deck installed | 926.9 | 853.5 | 73.4 |
| Mac universal installed | 931.1 | 887.2 | 43.9 |
| Windows download | 616.8 | 599.6 | 17.2 |
| Linux launcher and content download | 878.5 | 805.2 | 73.3 |
| Mac universal download | 639.1 | 621.9 | 17.2 |
| Android launcher and content download | 428.0 | 420.8 | 7.3 |

The new Linux launcher alone is 44.3 MB. An older installed launcher can keep its original loose graphics files. The Linux in-game download is 760.9 MB.

## Publication on December 26, 2026

The native update went live at about 12:03 pm EST. The [main release](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/update-2.69.0) and [portable Mac edition](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/installers-2.69.0-mac1) both point to the release commit.

Publication was authorized in the development chat. Advance notice at 11:25 am EST covered the release, update feeds, download page and rollback. Both hosting suites passed at the release commit. The 2.38.0 Linux canary matched the archived file by length and SHA-256 and served partial requests. The web server configuration did not change. The dry run found 10 GiB free with a maximum additional 258.4 MiB staged.

All 13 new GitHub assets passed anonymous full-download verification. Before and after the switch, six signed channels matched the archive and all 125 referenced URLs returned the signed lengths for full and partial requests. The home page, new split-screen picture and Windows and Mac pages were checked separately. For rollback, use the saved channel set `channels-20261226T170231Z` with [the hosting procedure](../deploy/RELEASES.md#routine-release-after-the-transition).
