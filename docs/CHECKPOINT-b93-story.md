# b93 · Played Greenville · 2.61.0

Release status: **published and publicly verified on November 11, 2026.** The version is **2.61.0** (Android version code 84; native updater ABI 4 unchanged). Everything below describes the working tree as of November 11, 2026 (America/New_York). Party Mode has its own record in [the Party checkpoint](CHECKPOINT-b93-party.md).

## Story chapters that are now played

**Mike · Hot Pizza, Cool Ride.** The shift starts on foot, even if you arrive riding; local co-op riders are put on foot too. You walk to Mike for the pizza, he lends his delivery bike, and a card that cannot be skipped says "Hop on Mike's bike" with the control for the device in use (Tab on keyboard, Y on a pad or the player's own remapped binding, the Wheels button on touch). The delivery does not count until player 1 is on the bike; landing on another ride nudges you back. The game has no separate PlayStation labels.

**After every chapter.** The "Take my new ride out" choice and its code are gone. The reward panel's highlighted default is "Go to Reedy Rides · see your new ride", which uses the existing store trip and opens the store on that ride; with a gig or World Mission accepted it opens the store where you stand and says why there is no trip. "Ride there myself" closes the panel, and the mission text, waypoint, route and map card point at Reedy Rides until the store is opened. It never blocks the next chapter.

**Ty Houck and Calin Owens · One Trail, Many Lines / Connections for Everyone.** The two talk-only chapters are four ridden tasks; each lights its line on the Unity Park network board.
- Green, "Trail count": ride a marked stretch and tally people you pass politely (room to pass, at most 7 m/s, bell first). Streaks give x2 at 3 and x3 at 6; a buzz resets the streak. Ty stages six walkers so the count works at any hour.
- Orange, "Mind the gap": follow dashes off the trail and pick left, straight or right at three stakes; each blaze stays in the world. It is framed as the player's sketch of a link toward a nearby neighborhood; no proposed route is named.
- Blue, "A ride for everyone": carry a neighbor about 560 m by trishaw to the South Hudson Street trailhead with a comfort meter (1–3 stars). She boards only when you are on the loaned trishaw or on foot beside her, and speaks in a bubble over her seat while the camera eases to the side.
- Gold, "Beat the traffic": race Calin's car back to the board through four hoops while he waits at three red lights. Losing offers an instant retry or riding on.
- Finale: both in frame at the lit board, then Steve's concert unlocks.

*Note, 2026-11-11 (after 2.61.0, owner's playtest):* the two quests are now one chapter, **County and City, One Trail** (`q_ty_trail_connections`, Chapter 2 of 7; `q_community_ride` is retired). Ty (Greenville County) and Calin (City of Greenville) offer it together through one board scene and the same conversation shape as the other chapter givers. Steps: the county's half (Green count, Orange blazes), the city's half (Blue trishaw, Gold race), then one talk with either of them at the board. One victory card, post scene and reward panel: 360 Rabbit Bucks, the Unity Park Carving Longboard (an existing ride no chapter granted), one ear, the trail network pennant and both friendships. The halves join with a board cheer and captions, not a second card. Every step has a label, brief and sourced lore reused from existing cards; the World Mission fields (region, duration, outro, World Missions button) are gone. The JSON `chapter` fields now match the numbers the game shows (Mike 1, trail 2, Steve 3, Shannon 4, Mary 5, Tina 6, Knox 7). Old saves (`trail_network/rules.gd` migrate, keyed by quest id): a finished county half starts the chapter at the trishaw and pays only what it did not (360 minus the half's recorded pay), with no second ear or Ty heart; a county half in progress continues at the same task; an old city half in progress shifts past the county's two steps; saves that finished both keep everything and get the longboard once. `check_b93_trail_network` covers each case.

**Shannon Lavrin · A Greenville Welcome.** Six delegates follow you down the river path to the lawn below the Liberty Bridge; three or four wander off toward distractions and you call them back. At three stops a delegate asks a question and you point the camera at one of two or three pinned landmarks. Pennants then drift down from the bridge and you jump or climb a low festival stage to catch them; a short fade takes the group to Main Street, where you frame the group photo by the Joel Poinsett statue (saved to your postcards). Shannon phones and lends her e-bike for a dash with the welcome bags to the delegates' trolley; the countdown never fails. The old three hold-bar checkpoints and the floating "balloon stone" climb are gone for this quest; the generic `route`, `hop` and `photo` step types are untouched for other quests.

*Note, 2026-11-11 (after 2.61.0, owner's playtest: "now just confusing"; "acting like children"):* the chapter is rebuilt around one rule: a delegation from Harvard (six adult faculty and graduate researchers in professional clothes, never named) follows you; lead them stop to stop along a gold line on the ground. One beacon shows the next stop and one objective line (eight words or fewer) the next thing to do. They walk the line at their own pace (3.6 m/s); a single group indicator shows when you have pulled ahead. Stops: the Main Street bridge river walk, the falls overlook, below the Liberty Bridge, the Falls Park lawn, the photographer's spot on Main Street (one Use; the postcard is saved as before), then Shannon's e-bike (the switch-wheels card) along Main Street past City Hall's welcome bags to the trolley. Each stop: the group gathers, one delegate says one line, the stop's lore card is filed. One star card: finishing, together (70% or more), time (par 7:00, 6:30, 6:00). Strays, call-backs, the pointing quiz, pennants, festival stages, the viewfinder, blinks and the boost countdown are deleted. The four steps now end at the overlook, the bridge, the lawn and the trolley, each with that stop's lore card; a 2.61.0 save mid-chapter lands at the matching stop and its filed card keys are renamed with their cards (`greenville_welcome/rules.gd` migrate). Evidence: `build/b93/welcome-simplify/`.

**Mary McGowan · Bike Valet.** A shift is 12/14/16 riders on Easy/Medium/Hard, about 60–100 s after the untimed first bike, in three waves that speed up. Each bike's color matches a rack for a bonus; owners return with a claim tag and you find the bike yourself (the rack glows at once on Easy, after 3 s on Medium, 5 s on Hard). Wrong bikes are a mix-up, clean handoffs build a streak to x3, and Mary sets one random challenge per run. Nothing fails mid-shift; passing needs 4/5/6 returns. Y is now "Guide me" and no longer plays the timed shift for you.

**Tina Belge · Room to Grow.** Three beats: carry four pieces into a fenced yard that shows three live signals (caregivers can see play, a short path to the pickup desk, a quiet garden) with kids reacting, any finished yard accepted for 1–3 stars; ride six play kits about 790–830 m on Tina's cargo bike with a wobbling stack, spills you can scoop up and three waving families; hand each child the kit they show in a picture bubble. Opening day is now at a play space near each tier's yard (McDaniel Green in Cleveland Park, a Douthit Street corner, Thompson Gardner Park); the Hard yard moved to level ground inside McPherson Park. The player's yard stays at the Alta Vista house.

**Knox White · The Next Falls Park Chapter.** The 450 s checkpoint ride and the menu-driven district building are replaced by jobs the player performs: a 1.39 km rally loop where Ty, Calin, Mary, Steve, Shannon, Mike and Tina join and follow; a wrecking ball swung on timing; a bulldozer you drive, pushing rubble to friends' dump trucks in drainage order; an excavator dug on a beat; six tower-crane drops with a "gold fit" for a centered, square landing; turf unrolled by riding, trees planted where the daycare kids wave, and accessible paths drawn by riding (green at 1:12 or gentler, red when too steep). The ribbon cutting has the whole cast; an optional victory lap follows the credits. The plaque rebuild and the trick jam still work.

Chapters by Ty/Calin, Shannon, Tina and Knox are now untimed on Medium and Hard; difficulty scales the tasks and pay instead. All lore cards keep their text and sources and stay attached to matching steps. Lines newly attributed to real people are listed with file and line in `build/b93/review/fable-review-cup-story.md` for the owner's review; the Orange Line wording that named a specific route was reworded afterward.

## Music

Ben Lord's looping recording `Liebestraume_Looped.wav` (supplied November 10, 2026; 526.63 s) replaces the earlier 131.66 s recording at the shared -18 LUFS target with a constant -8.00 dB gain and no trimming, time stretch, limiting or compression; the runtime file is 7,503,743 bytes. It plays on Party team stages and now loops under One Trail, Many Lines; Connections for Everyone; Room to Grow; and The Next Falls Park Chapter. Bike Valet and A Greenville Welcome keep Gymnopedie. The mapping is the `MISSION_TRACKS` table in `game/audio/mission_music.gd`. The wrap from end to start has a small level step (about 0.06 of full scale) that was left as supplied.

## Menus and display

A capture pass covered 56–62 screens and states at 1280×800, 1920×1080 and a 1600×720 touch layout and logged 22 findings; 16 were fixed. Stars and other symbols no longer render as boxes (bundled OFL symbol subsets sit behind every UI font, with line heights unchanged); desktop toggles use the pill switch; the shared question panel has a heading, fits its content and shows one Close button; D-pad focus reaches footer buttons after a scrolled list; controller names are Xbox names throughout; rebinding shows stick and trigger bindings; the Reedy Rides store fits phone screens and starts focus on Buy; the Game updates screen is a centered card. A repeating script error after the trick jam is cancelled (present at 2.60.0) and an intermittent shutdown crash in the trolley code are guarded.

## World

A tour of 62 places and 74 trail samples plus a city-wide audit found 18 categories of visual or physical problems; 9 were fixed at the source in the generators.

| Measure | 2.60.0 | Now |
| --- | ---: | ---: |
| River dropped beyond street crossings | 483 m | 0 m |
| River water level with the grass | 4,402 m | 87 m |
| Trees standing in the river | 96 | 0 |
| Front-yard fence sections sunk / floating | 296 / 314 | 10 / 0 |
| Street props sunk / floating | 1,123 / 404 | 45 / 10 |

No tree stands within 4 m of a Story meeting or doorstep spot; a neighborhood playground on a slope is terraced; BCycle station plates stack on two lines and are readable. A second pass established that the terrain had no channel under the South Main Street arch or beside the Willard Street crossing and carved one in the raster that the terrain, the web heightmap and the colliders all read; water under the arch is now 0.40–0.45 over a 0.25 m bed, and Duck Derby's course was re-baked to that level. The Cup's race clearing now hides city trees beside its rooftop lanes (downtown 115, unity 1,212, falls 31) and restores the exact batch afterward. Missing ground in earlier tour images at far places was a capture artifact: a real fast travel to the same places gives drawn ground and a physics hit.

Prepared city, four launch caches, four cooked static-detail qualities and the High and Ultra Party tile seeds (nine venues, including Duck Derby and the three Cup courses) were rebuilt once after the last world change.

## Save compatibility

Quest ids, chapter numbers, the requires chain and every reward are unchanged and granted once. Completed chapters stay completed. A Ty or Calin chapter in progress (b92 conversations or the older errands) restarts at its first task; an active Tina, Shannon or Knox save lands in the matching new step with finished work kept (for Knox: finished district stages, layout and medals; a building placed off its pad is snapped onto it). A save mid-way through Mike's shift gets the bike at the pickup or the switch prompt, as fits. Older saves have no Reedy Rides errand and point at the next chapter as before. New save keys are ignored by 2.60.0. An independent read of the migrations found no path that loses or double-grants a reward.

## Validation

Evidence is under `build/b93/`. All runs are headless or use native Godot's Compatibility renderer on an isolated software display; fixtures never use real saves or settings.

| Area | Check | Result |
| --- | --- | --- |
| Story flow, Mike, Reedy Rides | `check_b93_story_flow` | 80/80; 34/34 with touch |
| Bike Valet | `check_valet_fun`, `check_b62_valet` | pass; strong bot returns 12/12, 14/14, 16/16 |
| Ty and Calin | `check_b93_trail_network`, `check_b92_story_city` | 78/78; pass |
| Shannon | `check_b93_greenville_welcome` | 181/181 |
| Tina | `check_b93_room_to_grow` | 144/144 |
| Knox | `check_b93_knox_finale`, district check | 177/0 on the last full run, 98/0 clumsy-only after the final bulldozer change; 79/0 |
| Difficulty | `check_b39_difficulty` | 57/0 |
| Content | `tools/check_content.py` | ALL OK against the shipped files |
| Menus | `check_b93_ui_polish` | 130/0, touch 100/0 |
| World | `check_b93_world_polish`, `check_b93_far_travel`, `check_b87_track_lease` | 11/11; 49/49; 28/28 headless, 31/31 rendered |
| Smoke modules run so far | story, content, rhythm, difficulty, title_ui, ui_layout, ux, scripts, geometry | pass |
| Bakes | prepared city 28 scenes; seed checks | 386 (High) and 110 (Ultra) assertions, 0 failures |

Scripted run times (game time): Ty/Calin 73 s and 214 s strong, 55 s and 312 s clumsy; Shannon 3.5 and 4.0 minutes; Tina 198 s and 244 s; Knox 6.8 and 11.2 minutes; a Valet shift 61–101 s.

Three independent code reviews were made of the new code (`build/b93/review/`); their findings were fixed with failing assertions first except where noted there. `tools/check_content.py` previously validated stale `data/` copies; it now validates the shipped files, and four old generator scripts refuse to write while those copies differ.

- Full smoke on the final tree: **21 modules pass in 310 seconds**, `build/smoke/20261111-172805`. After the late updater revert (below), scripts, title_ui, ui_layout and ux passed again (`build/b93/final/post-revert-smoke.log`).
- Whole Party check list on the final tree: 150 rows, **142 PASS, 8 SKIP (peer/fixture/input files), 0 FAIL** (`build/b93/final/party-truth.tsv`; `check_b88_party_ground` first failed because its hand-written reference sequence lacked the new deck-pad step, and passes with that step added to the check). Story chapter checks pass: story flow, trail network, Greenville Welcome (one "boosted and on time" miss while the Party suite ran alongside; clean on rerun), Room to Grow, Knox finale 182/0 (1,367 s alone; it times out at 900 s under load), UI polish, touch kinds, round flow. Audio profile check: 471 files.
- Exports: Linux, Windows, macOS and Android packages and checksums complete; small ABI 4 installers pass (Android 31,417,427 bytes; Linux bootstrap PCK 4,425,656 bytes). Full native content is 573,372,604 bytes, SHA-256 `1d3e62e0371e0dd7ee9bd434351e705d75f69456fddd4b8a47e62fba32cca51a`. Web: 4,630 generated files and 350 texture aliases present; isolated load covers 4,080 scene roots / 4,408 dependencies / 225 instances; PCK 343,841,912 bytes, SHA-256 `dfc313befaf488e1f7882685f7b97a56ec00c2212e02fc2f1e85dcd80da49232`. Chromium SwiftShader starts the exported browser build at 1280×800 with cross-origin isolation, no page or script errors and the 2.61.0 label (`build/b93/final/browser/`).
- The first publication attempt was refused by the ABI boundary guard: the UI pass had restyled `game/update/updater.gd`, which belongs to the installer. The file was restored to its 2.60.0 content and every package rebuilt; the restyle is kept as `build/b93/final/updater-restyle-not-shipped.diff` for a future installer release.
- Hardware (Story city bench route only; Party was not run on hardware): pop-os RTX 5060, High, Mobile renderer, 1920×1080, one view, 120 s: **96.7 fps average, 56.1 fps 1% low**, no hitch over 100 ms, 0 script errors (this ran the build made just before the updater revert). Steam Deck, Ultra, Forward+, 1280×800 fullscreen, final build, desktop mode: cold caches 45.1 fps average with 12 hitches over 100 ms (pipeline compilation); warm rerun **46.1 fps average, 19.0 fps 1% low**, one hitch over 100 ms, 0 script errors (an earlier Deck baseline on this route was 47.8). Evidence: `build/b93/final/pop-os/`, `build/b93/final/deck/`. Real-GPU stills of twelve places were viewed from pop-os.
- Server space: releases 2.47.0–2.50.0 (50 files, unreferenced by all six live channels and byte-identical to the retained archive) were removed from the server only; free space rose from 2.2 GB to 7.1 GB (`build/b93/final/storage/`).
- Signed and published on `stable-abi4.json`; older channels re-signed with the new installers. Deployed with browser release `20261112T002754Z`. Public verification passes: **six signed channels, 82 server artifact hashes, seven HTTP range downloads**, browser artifact hashes, landing-page version, isolation headers and relay health (`build/b93/final/public-verification.json`).

## Limits

- Nobody has played these chapters or minigames with a controller, keyboard or touch screen. "Strong" and "clumsy" runs are scripted bots; star thresholds and pacing are hypotheses.
- Stills come from the software renderer. They establish placement, framing and readability, not hardware frame rate. WebGL, audio by ear, online play at real latency and touch on a device are not established for the new content.
- Co-op: in the rebuilt chapters the host plays the tasks; online guests follow the objective and do not see mission props (Tina's yard, kids and bike; the delegates' beats). Local companions can ride along but only player 1's input counts. Taking loaned rides back from local companions at task end is untested, as is the switch-wheels card for a guest beyond a stand-in session.
- Test bots still needed occasional nudges: one per run on Tina's routes, two at Shannon's photo spot and two on her e-bike dash, two in Knox's final clumsy convoy. The Easy stall on Tina's route recurs at the same junction.
- Knox: the clumsy convoy takes 225 s against a 3–3.5 minute aim; the parade rides behind the chase camera; the wrecking-ball impact is not captured in a still; the strong run was not re-run after the last bulldozer change. Shannon: the delegates on the bridge are small from the lawn. Soccer and other Party limits are in the Party checkpoint.
- The High triangle estimate from the Liberty Bridge is 4.90M (foliage 0.79M + the rest 4.11M) against the 4M target. It was already above the target at 2.60.0; `check_world` still fails with the same lines as before this release.
- `check_downtown_geometry` (terrain at the Eugenia Bridge west end) and the stream smoke module ("finishes loading after the ride") fail identically at 2.60.0 on this machine.
- Remaining world problems: the ground directly under the Willard Street crossing and the East Unity trail bridge beside South Hudson Street is still fill; 4 trees in ponds; 71 trees inside building footprints; overlapping sidewalk layers at Fluor Field; 832 building overlaps or slits; about 3 m² of riverbank pokes under the new bank at the arch's downstream end. Dusk, night and season renders were not made; the web heightmap path of the river carve was not rendered.
- Story spots are not a launch-cache input: tree clearance around a newly added Story spot refreshes only at the next bake.
- The dialogue and low-poly scenery are authored game interpretations, not statements by the people depicted or promises about real plans.
