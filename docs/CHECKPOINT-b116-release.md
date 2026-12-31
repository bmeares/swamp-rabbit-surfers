# Swamp Rabbit Surfers 2.74.0 (b116)

## Falls Park Conference District

The last chapter runs on the rider’s calendar and weather. The camera tour holds the current light and restores the previous clock setting at the end. The library shot has been removed from both copies of the tour. Its time is distributed across the remaining shots to keep the closing sequence in sync.

The worksite changes as the crew clears the two blocks and closes Webster Street. The crane carries a rigged floor plate with a visible cable, and the cab view looks down over the target. The excavator camera stays steady during a dump. Local lighting keeps the machinery visible after dark.

The new terraces, café, park pavilion and overlook connect to the rider’s paths. The green ring marks where to start or resume a route. Returning from one flag no longer draws an unintended line back across the park. Completed saves missing the park recover the landscaping without replacing custom paths or medals.

## Main Street

Festival walkers start on their routes and make rounded turns. Nearby actors keep their places when the camera moves. Ice on Main has a level deck with two entrances, spectators beside the boards and fourteen skaters on two circuits.

## Release verification

Godot 4.8 stable passed all 22 smoke modules in 236 seconds and all 84 district checks. The latter include rays against the driveway, both side walls and the gate. The standalone route exercise passed 42 checks on Easy and Hard without assists. An earlier end-to-end finale playthrough passed 234 checks, using 30 navigation assists and three path assists before the route fix. The packed Linux finale went from the park to the falls, held 22:00 through the closing festival shot, then reopened Main Street when the event ended.

The real-time tour check measured 147.7 seconds. The longest black gap between shots was 0.09 seconds. Both world checks passed. High estimated 3.77 million triangles against the 4 million budget near Liberty Bridge. The headless ride with 277 pedestrians and 29 cars averaged 2.58 ms of script work over 1,800 frames. Low peaked at 872 MB static and 1,041 MB resident, within the 900 MB and 1,120 MB budgets.

The event and church festival checks passed in the source tree and the exported game. The High and Ultra city data checks passed 692 and 223 assertions respectively. The separate full Mac app matched all 14,530 game files in the Mac update. It is ad hoc signed and does not have Apple notarization. The deployment targets are macOS 11 for Intel and macOS 13 for Apple silicon.

The ABI 7 launcher sources match 2.73.0. Its Linux launcher opened the signed 2.74.0 data with both isolated slot files unchanged. Story and Free Play retained their respective modes, winter, the bike and the same Rabbit Bucks after the initial Unity Park discovery award. The game patcher reconstructed all three full updates from 2.73.0 and the results matched their signed hashes.

| In-game download | From 2.73.0 | Full content |
| --- | ---: | ---: |
| Linux and Steam Deck | 1,229,605 bytes | 771,361,296 bytes |
| Mac | 1,229,420 bytes | 737,031,240 bytes |
| Android | 6,964,997 bytes | 414,163,807 bytes |

Use **Settings → World → Game updates** and restart. Windows uses the full ZIP from the [download page](https://swamprabbitsurfers.com/).

Software-rendered Story captures covered the worksite, terrace, garage, river park by day and night, Ice on Main and Fall for Greenville. A short grass strip remains past the garage paving beside the closed part of Calvin Street. A small patch of grass also shows through by the overlook. The terrain remains rideable. The Linux checks do not measure frame rates on Steam Deck or replace playtests on Windows, Mac or Android hardware.

## Publication on December 31, 2026

The [main release](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/update-2.74.0) and [full Mac app](https://github.com/bmeares/swamp-rabbit-surfers/releases/tag/installers-2.74.0-mac1) were built from [d3938010](https://github.com/bmeares/swamp-rabbit-surfers/commit/d3938010d3af26a8ed9dcc8d4f7b087f8a18b3c6). Bennett requested the push and release in the development chat and received the rollout and rollback notice at 00:47 EST. All three council reviewers signed off.

The release commit passed 19 hosting tests, 16 proxy tests and 41 pipeline tests. The US locale check passed across 668 files. The GitHub-only 2.38.0 Linux canary passed the full checksum and byte-range checks. The existing active GitHub releases verified, and all 16 newly published files passed anonymous full-download SHA-256 verification. The existing nginx configuration passed its syntax check. There was no web game or nginx deployment.

The signed feeds and download page went live at 01:56 EST. Before promotion all six public feeds matched the previous archive and all 125 URLs passed. After promotion the six feeds matched the new archive and all 128 URLs returned HEAD 200 and Range 206 with the expected lengths and no redirects. The homepage and the Windows and Mac short links matched the staged site. The multiplayer relay health check returned 200. The update host retained 8.2 GiB free.

A fresh Linux launcher fetched the signed channel byte for byte. The exported Linux game passed the live HTTPS check, downloaded 771,361,296 bytes, verified the SHA-256 and selected the new pack atomically in an isolated profile. The source-tree check initially timed out during startup. After allowing a frame to finish before making the request, it passed the full download in 33 seconds with the original eight-second manifest timeout. This timing change affects only the test harness.

The previous channels are in `/srv/swamp-rabbit-surfers/release-meta/channels-20261231T065608Z/` on the update host. The [release runbook](../deploy/RELEASES.md) covers rollback. Restoring the previous feeds stops distribution to more players. Clients already on 2.74.0 keep their installed version.
