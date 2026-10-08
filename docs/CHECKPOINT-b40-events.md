# b40 EVENTS checkpoint

Owner: EVENTS (game/events/*, game/content/story_parade.gd, events data in game/data/content + data/events). Nothing committed. Schedule for Bennett: `docs/B40-EVENTS-SCHEDULE.md` (main confirmed it and the runtime-only Main St dressing).

## What changed

### Calendar and data (real dates and streets)
- `events.gd match_when`: new rule `mothers_weekend {month, n}` (Fri-Sun ending on the n-th Sunday). New `except: [ids]` per event: an event steps aside on a day another one runs (`_excepted`, `day_match`).
- `events.json` (game/data/content and data/events, byte-identical):
  - Fall for Greenville: Main St **Augusta St to North St** (the real closures; was Hyatt to Fluor Field).
  - Artisphere: **Mother's Day weekend**, **Wardlaw St to Court St** (the real closure; was Broad-Court on the 2nd-Saturday weekend), plus 6 street performers.
  - Saturday Market: farm stalls (`produce_stall`) instead of artist booths, clear of world_builder's 8 market counters; steps aside on the Fall for Greenville Saturday.
  - Poinsettia Christmas Parade: **1st Saturday of December**, street closed 17-21, floats and band roll 18:30-21 **north from Augusta St to North St**; the crowd now **stands on both curbs, up to three deep, facing the street** (`crowd.stand`). The procession is spread along the whole route (6 floats, each followed by a 6-member band, `units`), looping north at walking pace, so anyone on Main St during the window sees it pass (it used to be one 180 m train on an 18-minute loop, usually out of sight).
  - The four events' `attend` rows and their `events_content.json` activities are retired; display name "Poinsettia Christmas Parade".
- `seasonal.json`: exactly one calm, self-led activity per event (no giver): FFG **Taste tour** (linger at 3 food tents), Artisphere **Visit three artist tents**, new **Saturday Market** entry with **A basket for a friend** (3 farm stalls → a bag of peaches in the gift bag, `seasonal.complete` grants `gift` via the friends group), new **Poinsettia Christmas Parade** entry with **Curbside for Santa** (15 s on Main St while it rolls). FFG/Artisphere seasonal decor follow the new footprints.

### Dressing, crowds, sound (runtime only, game/events)
- `festival_props.gd`: `produce_stall` (crates of peaches, tomatoes, greens, flowers, squash; crates under the counter, chalkboard).
- `events.gd`: Artisphere `performer` props (busker with guitar and open case, juggler with turning balls, silver living statue on a box, fiddler), dressed through the city NPC kit (`_light_cast`).
- FFG grill steam: a pool of 6 CPU emitters (10 quads each) hops to the food tents nearest the camera (daytime/evening).
- **Closure lead**: a street festival closes Main St 1 game hour (~45 real s) before it opens (`Events.closing_soon`, `CLOSE_LEAD_H`), so cars, buses and the trolley caught on it (traffic lets them drive out, 30 s max) are gone before tents and crowds appear. The first Mac pass showed a car leaving Main St just after the Dec parade opened, and the trolley during FFG; both came from the instant date jump.
- **Instant closures** (free-play festival pick, a date jump, a story hold): `Events.closure_instant()` is true for 2.5 s after a closure starts without the lead, and `crowd/traffic.gd _closure_sweep` (unowned, main approved) then drops the cars inside at once instead of letting them drive out. check_b40_events: 0 of 6 / 10 / 30 / 27 cars left inside the closed street 2.5 s after each event starts.
- Title card and HUD banner prefer the street festival over season-long events (the Dec parade card used to say "Now open: Ice on Main").
- Festival crowd bed: one AudioStreamPlayer3D on the nearest point of the closed street (market murmur / people murmur / parade cheer), within 160 m.

### Perf
- `events._batch_props`: all static festival furniture is drawn as **one MultiMesh per mesh per 96 m cell** instead of a MeshInstance per prop: FFG 310 props → 51 batches, Artisphere 473 → 61, market 28 → 6, parade 88 → 18 (the prop Node3Ds stay, empty, for activities/signs/stage cast).
- Festival walkers more than 260 m from the camera stand still (no path or ground work for them; shader speed 0), `main_st_path` is memoised.
- Crowds stay one MultiMesh per event (Basic cap 180, mobile 450); the parade's standing curb crowd uses the walking-LOD mesh at speed 0 (no per-frame CPU).

### Mary's parade on the real Main St (`content/story_parade.gd` rewritten)
- Route: Main St from McBee Ave (Court Square) to North St, 339 m, the last stretch of the real parade route; the rider's position follows the trick show's own clock (`ui/parade_track.gd` DURATION 60 s), so the finish line comes as the show ends.
- World stays up (build() restores World from lifestyle's hidden list); `Events.hold_closure("story_parade", Broad St..Beattie Pl)` closes Main St (traffic, parked bays, buses, trolley) and `release_closure` reopens it on exit.
- Hour set to evening for the run (winter 18.6 / fall 19.4 / spring 20.2 / summer 20.8) and restored on exit; snow only if the world season is winter.
- 72 dressed spectators behind the real kerb (stepped clear of lamp posts and street trees), 2 (Basic/Low/mobile) or 3 (High/Ultra) standing rows behind them in the CROWD_SHADER MultiMesh (now distance-to-rider in xz), wreaths + bows on the real Main St lamp posts (74 along the route), light-wrapped street trees (42), bunting with bulbs every 30 m, curbside confetti 7 m ahead. Camera behind and above the rider over the middle of the street (the first pass's side camera ran into curb trees and a signal arm on the real street).
- Rider carried along the route with physics off (as before): cannot be blocked or fall out. Trick show, tiers, goals, quest steps unchanged, so old saves mid-mission start the same way.

### Parade audio (Bennett: no ballpark sounds at the parade)
- The story parade's cheer bed was `crowd_stadium.ogg`, the Drive/Fluor Field bed with the ballpark organ "charge" riff. Replaced by new files from `tools/audio/b40_parade_audio.py --write` in `game/assets/audio/parade/` (all synthesised, deterministic): `parade_street_cheer.ogg` (40 s stereo loop, -22 LUFS: murmur along both curbs, clapping and gentle swells of cheering, kids' "woo!"s, passing sleigh bells, a distant marching drumline), `parade_sting_bells.ogg` (sleigh-bell shake + glockenspiel arpeggio, on big tricks, at most one per 1.5 s), `parade_sting_brass.ogg` (snare roll + light brass/glockenspiel fanfare, on each cheer level-up).
- story_parade.gd plays them; the ambient December parade bed (events.gd) uses the street cheer at -12 dB. Shared sounds are untouched: crowd_stadium stays for the Drive games, parade_crowd_cheer (b37, a street crowd, no organ) stays for Audio.music's December parade cheer. parade_track.gd (UX) still calls `coin_pickup` / `quest_complete` for requests and the goal (not baseball sounds).

### Mary's meeting spot (Bennett)
- `story_places.json parade_start` moved from (194, -580), 8 m inside the Main St carriageway at Washington St, to **(-641.4, 213.3)**: the West End sidewalk on the storefront (north) side of S Main, across from Fluor Field's Main St frontage, with `face_xz` toward the street. Everything (npc home/schedule, the parade quest steps, the b35 "Tell Mary" step, map marker, guide arrow, the civic start radius) resolves through `story:parade_start`; story_places has no data/ twin. The parade itself still plays on Main St (McBee to North St).
- content.gd (no active owner; main approved): a story NPC faces its place's `face_xz` when spawned.
- `tools/check_b40_mary_spot.gd`: Mary stands on walkable_sidewalk, 6.8 m clear of the S Main road edge, no collider within a 0.45 m capsule or on 8 rays out to 1 m (building hulls, bollards, parked cars, trunks), no tree within 1.2 m. The other givers checked the same way: Mike 9.4 m clear, Steve 62.6, Shannon 10.4 (sidewalk), Tina 66.7, Knox 41.9, Cameron 7.9 (sidewalk), Shanna 15.1: none in a carriageway.
- The first Mac still showed the earlier spot (-645.2, 214.6) right behind a brick tree planter in the grass verge; moved 4 m east along the same sidewalk.
- tools/check_b21_polish.gd goal updated to the new spot.

### What's on (UX hook, sent to main)
`Events.whats_on_line()`, `Events.next_line()`, `Events.upcoming(n)`; examples in the schedule doc.

## Verification
- `tools/check_b40_events.gd` (new, world boot, ~2 min): each event on its date is active, closed (no parked cars at both ends and the middle, closure test true), batched, crowded, with what's-on/next lines; each activity completes by lingering at 3 stalls/tents (peaches land in the gift bag); the parade at Easy/Medium/Hard: world up, street closed, hour set, 72/72 spectators behind the kerb, rider ≤ 1.8 m from the route and on the ground, tricks unlock, world/closure/hour/rider restored. **0 failures.**
- `tools/check_events.gd` (updated for the new footprints, batching, parade Saturday, Mother's Day, market exception, 36 band members, far walkers standing): **PASS**.
- `tools/check_b40_mary_spot.gd` (new): **0 failures**.
- `tools/run_check.sh check_b39_rhythm`: **PASS**. `tools/run_check.sh check_traffic`: **PASS** (0 overlapping pairs) after the traffic change. main.tscn headless load: no script errors.
- `tools/check_content.py`: ALL OK (rule updated: the 4 street festivals have no events_content activities and exactly one seasonal.json activity).
- Smoke: one assertion added to `tools/smoke/mod_rhythm.gd` (parade on the real Main St: world up, street closed, rider on the route).
- Stills and timing: see below.

## Stills and timing (Mac, Metal, 1280x800, High, `tools/mac_b40_events.sh`)
- Pass 1 `build/b40/events/`: saturday_market_{street,stall}, artisphere_{street,performer,tents}, fall_for_greenville_{street,grill,night_street}, christmas_parade_{curbs,floats}, mary_spot_{street,wide} (old spot), story_parade_{bike,skates}_{combo,roaring} (side camera).
- Pass 2 `build/b40/events/pass2/`: fall_for_greenville_*, christmas_parade_{curbs,floats} (procession spread along the route), mary_spot_{street,wide} (new spot, Mary on the sidewalk facing S Main), story_parade_* (behind camera). Before: the bounded set, `build/b39/rhythm/parade_*`.
- Timing, event on vs the same camera on a plain day (mean / p95 ms over 150 frames). The Mac had swap in use (~0.9-1.1 GB of 2 GB) and runs High on an M1 at 1280x800, so absolute numbers are slow and noisy; read the deltas only:

| scene | on | off | delta | prims on / off |
|---|---|---|---|---|
| Saturday Market (pass 1) | 97.2 / 111 | 95.0 / 104 | +2.2 | 1.77 M / 1.68 M |
| Artisphere (pass 1, before far-walker freeze) | 142.9 / 196 | 120.8 / 146 | +22 | 2.20 M / 2.04 M |
| Fall for Greenville day (pass 2) | 113.2 / 135 | 100.0 / 120 | +13 | 3.11 M / 2.12 M |
| Fall for Greenville night (pass 1) | 154.2 / 194 | 148.4 / 194 | +6 | 3.89 M / 2.80 M |
| Christmas Parade (pass 2) | 129.5 / 223 | 114.3 / 229 | +15 | 2.31 M / 1.52 M |
| Story parade on Main St, bike / skates (pass 2) | 81.7 / 111, 72.7 / 99 | | | 2.61 M, 2.55 M |

  The extra primitives are mostly the dressed near cast (24 at High, 8 at Low, 0 at Basic; ~8k tris each), the stage performers and the band (36 dressed marchers): the furniture itself is a few dozen batched draws (draw calls +35 to +100). No Deck or Android timing was taken; on Low the near cast is 8 and crowds cap at 450 (mobile) / 180 (Basic). Suggested follow-up for PERF: time FFG and the parade on the Deck.

## Files touched
game/events/{events.gd, festival_props.gd, seasonal.gd, seasonal.json}, game/content/story_parade.gd (rewritten), game/content/content.gd (face_xz, 4 lines), game/crowd/traffic.gd (closure_instant, 3 lines), game/data/content/{events.json, events_content.json, story_places.json} + data/events/{events.json, events_content.json} (byte-identical), new game/assets/audio/parade/*.ogg (+ .import), tools/audio/b40_parade_audio.py, tools/{check_b40_events.gd, check_b40_mary_spot.gd, render_b40_events.gd, mac_b40_events.sh} (new), tools/{check_events.gd, check_content.py, check_b21_polish.gd, smoke/mod_rhythm.gd} (updated), docs/B40-EVENTS-SCHEDULE.md.

## Files needing a rebake
None (no game/world or launch-cache inputs changed).

## Invented mechanics / simplifications (flag to Bennett)
- The Saturday Market does not set up on the Fall for Greenville Saturday (not a verified fact).
- The market basket gives a bag of peaches for the gift bag.
- The story parade covers the last 339 m (McBee Ave → North St) of the real route, at evening, with the hour put back afterwards.
- Street performers are generic (busker, juggler, living statue, fiddler), no names.
- Only three FFG stages (six in reality).

## Open issues
- An autosave during the 60 s parade would store the evening hour (restored on exit).
- Real Main St half width is a constant 8.5 m in the world's core; Artisphere's south end (past Augusta) uses the same default.

## FESTPERF (b40 perf follow-up)

Owner: FESTPERF. Files: `game/events/events.gd` only, plus the new tool `tools/b40_festperf_inventory.gd`. Nothing committed, no rebake.

### Root cause (measured headless, not guessed)
`tools/b40_festperf_inventory.gd` boots main.tscn and puts each festival at the render_b40_events timing camera, once per tier. It times `Events._process_body` per frame (mean of 240) and lists what the festival adds near the camera. Sub-step timing showed:
- `World.ground_y` costs **30-40 us per call** on this box (it handles bridge decks, ribbons and lifts). The festival walkers called it for every figure every 0.25 s: **15-17 ms spikes** at Artisphere/FFG (668/716 walkers), roughly 3x that on the Deck. On the Mac at ~100 ms frames that update ran about every 3rd frame, so most of the Mac's +13-22 ms delta was probably this CPU cost, not the GPU.
- The parade's 42 floats/marchers called `ground` + `path_len` + a linear `path_at` **every frame**: ~3.4 ms.
- The per-frame prop loop walked every festival prop (310-473), evaluating visibility rules even for static furniture.
- GPU side is modest: festival triangles near the camera are 50-300k, the dressed band's 36 bodies are ~1 mesh each, and the crowd MultiMeshes cast no shadows.

### Changes
- `_gy()`: a 0.5 m grid cache of ground height for the moving festival population (walkers, floats, marchers), cleared when the active set changes.
- `_path_at_fast()` + `cum_len()`: binary search over cumulative lengths (cached per walker route and in each parade prop's meta).
- Walkers: freeze radius by tier (Basic 120 m, Low 170 m, High/Ultra 260 m as before). Walkers past 70 m are resampled every 3rd tick (0.75 s; the crowd shader keeps them gliding for up to 0.9 s, so there is no visible stall).
- Per-frame prop loop only visits the props that can change (parade, `when`, `night_only`, fireworks; `_dyn_props`), with one `match_when` per prop definition per frame.
- Parade floats/marchers more than 80 m from the camera move on every 4th frame (staggered).
- Band HLOD (`BAND_RANGE`): dressed band members are drawn out to 40 m (Basic) / 60 m (Low) / 120 m (High/Ultra), then the existing low-poly marcher art takes over (no shadow), so the band still reads down the street. One shared brass material (was one per marcher); instruments are culled at the same range.
- Look at the player position is unchanged on every tier: crowd counts, near cast (24 High / 8 Low / 0 Basic), stage performers and furniture are as before.

### Before / after: Events CPU per frame (headless, this Linux box, us; Deck is roughly 2-3x)
| event | Basic before -> after | Low before -> after | High before -> after |
|---|---|---|---|
| Saturday Market | 387 -> 261 | 397 -> 221 | 392 -> 230 |
| Artisphere | 1115 -> 191 | 1745 -> 394 | 1838 -> 508 |
| Fall for Greenville | 870 -> 181 | 1735 -> 487 | 1586 -> 486 |
| Christmas Parade | 3358 -> 601 | 3644 -> 807 | 3655 -> 579 |

Walker-update spike (one 0.25 s tick): Artisphere 17.7 ms -> ~1.3-1.5 ms, FFG 15.3 ms -> ~1.3 ms, market 4.4 ms -> ~0.5 ms. ~200 us of the remainder is the shared calendar/closure refresh (present with no festival).
GPU proxy (parade at the timing camera, dressed-cast tris near the camera): Low 18.4k -> 10.4k, Basic 8.0k -> 0 (band shown as low-poly marchers); High unchanged.

### Verification
check_b40_events PASS (0 failures), check_events PASS (walking crowd 90 moving near camera; 36 band members with instruments), check_b39_rhythm PASS, check_traffic PASS; main.tscn headless load: no script errors after every save.

### Still to do
- **Mac and Steam Deck frame timing were not run.** Main skipped the Mac because it is overloaded (swap, load ~30). Re-run `tools/mac_b40_events.sh` (High and `--quality=Low`) once the Mac is rebooted, and time FFG/parade on the Deck.
- Possible next GPU step if the Deck still shows a festival cost: split the parade's static standing crowd MultiMesh into ~96 m chunks with a visibility range, so the part behind the camera or far away is culled. Walkers can't be chunked because they travel the whole street.
- No new invented mechanics; no art change at High (the Low/Basic band hand-over to the existing marcher art past 60/40 m is the only look change).
