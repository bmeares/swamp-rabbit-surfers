# Feature parity: Godot game (game/) vs Three.js web build (web3/)

Goal: everything the Godot game does, in the browser, on desktop and phones. `game/` is read-only reference. Owner of the structure of this file:
the UI work (phase 1c); other agents add or update rows for their area (keep the columns, keep one row per feature, put your phase's rows in the
matching section, write the test you ran in the last column).

Status legend: **done** (works, tested) / **partial** (works, gaps noted) / **stylised** (a deliberate web-native replacement) / **todo** / **n/a** (not applicable to web).
Owner tags: `UI-1c` = the title / pause / settings / HUD / touch / save work in this file's first commit; blank = unassigned.

Phases: 1 core play, 2 city life, 3 content + UI, 4 special areas, 5 audio + co-op.

## Shared contracts (web3/src)

| Contract | Where | Notes |
|---|---|---|
| Save / settings store | `src/save.js` (`Save`, `window.__save`) | localStorage keys `srs.save.v1` (position, mode, hour, freePlay, appearance, progress{bucks,owned,found}, mods{name:any}) and `srs.settings.v1` (quality, renderRes, volume.*, minimap, minimapRotate, showFps, lookSens, freePlay). Memory fallback when storage is blocked. Modules keep their own state in `Save.mod('name')`. Autosave every 30 s, on pause, on tab hide / pagehide. Events `srs:save`, `srs:settings {key,value}`, `srs:begin {kind,save}`, `srs:newgame {free}`. |
| UI controller | `src/ui/ui.js` (`window.__ui`) | state machine loading / title / play / pause (+ map overlay). `ui.playing`, `ui.paused`, `ui.addSetting({tab,type,...})` (toggle / seg / slider / select / action / custom rows on tabs Game, World, Display, Sound, Controls), `ui.features.fullMap = true` to take over the M key. |
| HUD event bus (window CustomEvents) | `src/ui/hud.js`, `touch.js` | `srs:toast {text}`, `srs:prompt {text,key}` (interaction pill; key cap on desktop, fingertip on touch), `srs:info {text}` (status rows on the card), `srs:coins {bucks,gain}`, `srs:banner {text}`, `srs:hint {text,secs}`, `srs:place {name}` (override the place label), `srs:hammock-near {near}` (shows the touch hammock button), `srs:feature {bell,photo}` (shows those touch buttons). |
| Input contract for touch | `src/ui/touch.js` -> `src/input.js` | writes `input.stick`, `input.tbtn.{up,down,run,mode}`, `input.edges` (`KeyF` use, `Space`, `TouchRun` gear, `TouchMode` ride, `KeyB` bell, `KeyH` hammock, `KeyP` photo), `lookX/lookY`. Game code sees the keyboard and touch identically. |
| Hotkey gate | `src/ui/hotkeys.js` `typing()` | input.js and ui.js ignore gameplay keys while a text field is focused (Esc exempt). Any module with text fields just uses real `<input>` / `<textarea>`. |
| Data for the HUD / map | `web3/tools/ui_data.py` -> `public/ui/{places,tips,map}.json` | place polygons (parks + 84 neighbourhoods), loading tips, SRT centre lines + bike lanes. Regenerate with `python3 tools/ui_data.py`. |
| URL switches | `?at=x,z,deg` `?mode=` `?hour=` `?bench=1` `?shot` `?notitle` skip the title (tests / bench); `?title=1` forces it; `?touch=1` forces touch controls; `?pr=` `?shadows=0` keep priority over the Quality setting. |

## Phase 1: core play

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Title screen: Continue / New Game / Free Play / Settings over a live drifting vista of the falls | ui/menus.gd show_title, show_mode_choice | **done** (UI-1c). Fraunces + Source Sans 3 bundled (OFL), left reading scrim, gold rule, confirm before replacing a save. Wardrobe, Quit and Co-op buttons are not on the web title yet | playwright desktop 1440x810, phone 390x844 and 844x390 screenshots |
| Loading screen with a rotating Greenville tip | ui/menus.gd show_loading, data/content/tips.json | **done** (UI-1c): themed, progress bar, 40 tips from public/ui/tips.json, crossfade every 6 s. Stills of Greenville not used (the live world is the backdrop) | screenshot |
| Pause menu (Esc / pause chip): Resume, tabs Game / World / Display / Sound / Controls, Save, Quit to title | ui/menus.gd open_pause, _open_pause_touch | **done** (UI-1c). Journal / Postcards / Wardrobe rows are added by ui.addSetting when those features exist | desktop + phone screenshots, Esc toggles |
| Settings: quality (Low / High), render resolution (Auto / 720p / 1080p / Native), frame-rate pill, minimap + rotate toggles, fullscreen, six volume sliders, free-play toggle, touch look sensitivity + reset | ui/menus.gd _settings, ui/display_prefs.gd, env.gd LEVELS / RENDER_RESOLUTIONS | **done** (UI-1c). Ultra tier dropped (Low = no shadows, pixel ratio <= 1.25; High = shadows, <= 1.5). Volumes are stored and emitted (`srs:settings`) for the audio module | settings persisted across reload (t4) |
| Time of day slider, presets (Sunrise / Noon / Sunset / Midnight), freeze clock | ui/menus.gd _settings(with_time) | **done** (UI-1c) in the pause World tab. Season / weather / event pickers wait for phase 2 (register with `ui.addSetting`) | screenshot |
| Phone layout: 48 px+ targets, safe areas, portrait + landscape, drag-scroll with inertia, tabs | ui/menus.gd _open_pause_touch, ui/touch_scroll.gd | **done** (UI-1c). Native compositor scrolling for touch (inertia, drag never presses a button), click-drag + inertia for mouse (`ui/scroll.js`) | CDP touch drag scrolled 268 px |
| Save / load: position, mode, hour, appearance, progress, settings; Continue restores | main.gd SAVE / begin / save_time, display_prefs.gd | **done** (UI-1c) `src/save.js`; appearance / progress are shared blobs for later phases; season and story unlocks are not in the save yet | reload + Continue restored position, mode, volume (t4) |
| Free play flag (every ride unlocked, unlimited sprint / jetpack) | main.gd free_play / set_free_play | **done** (UI-1c) flag + toggle drive `player.setFreePlay`; story-mode unlock economy is phase 3 | toggle in pause |
| HUD card: coin + Rabbit Bucks (+N pulse), ride, place label, status rows | ui/hud.gd _build_card | **done** (UI-1c) | screenshots |
| HUD place banner (park / neighbourhood on entry) | ui/hud.gd place_at, _build_banner | **done** (UI-1c) point-in-polygon on 147 places | screenshot ("FALLS PARK") |
| HUD toast + interaction prompt pill (key cap or fingertip) | ui/hud.gd _build_bottom | **done** (UI-1c) via `srs:toast` / `srs:prompt` (already used by the interact module) | events fired by interact |
| HUD compass strip (touch) | ui/hud.gd _draw_compass | **done** (UI-1c) | phone screenshot |
| HUD controls hint, F3 fps overlay + debug stats | ui/display_prefs.gd, hud.gd | **done** (UI-1c) | F3 toggles pill + stats |
| Boundary notice ("GREENVILLE ENDS HERE") | ui/hud.gd _build_boundary, world/focus.gd | todo (needs focus polygon from phase 4 world data) | |
| Stamina / jetpack fuel arc | ui/hud.gd _draw_gauges | **done** (modes agent): thin bar under the rider while not full (`src/modes/ui.js`; stamina on foot / wheels, fuel on the jetpack unless free play) | browser (visual) |
| Minimap (local vector map; hidden by default on phones; rotate option) | ui/minimap.gd | **partial** (UI-1c): parks, bike lanes, SRT, landmarks and rider arrow; no roads / buildings yet | screenshots |
| Full map (M / map chip): pan, zoom, landmarks, neighbourhood names | ui/map_screen.gd | **partial** (UI-1c): pan / pinch / wheel, parks, SRT, bike lanes, landmarks (no overlap), neighbourhoods. Missing: hill-shaded relief, contours, roads, search box, zoom-band label tiers, clusters, waypoint / route / taxi call | screenshots |
| Hotkey gate while typing | ui/hotkeys.gd | **done** (UI-1c) | typed "mwasd" into a field: no map, no movement |
| Touch controls: floating stick, look drag, Use / Jump / Sprint / Wheels arc, Map / Photo / Pause chips, jetpack single power button, hammock button only near trees, bell on wheels | ui/touch_controls.gd | **done** (UI-1c) `src/ui/touch.js`; hammock / bell / photo buttons appear on events (`srs:hammock-near`, `srs:feature`); plane shows THR- | CDP touch drag moved the rider 23 m |
| Vehicle selector (hold Tab / Y) | ui/vehicle_selector.gd | **done** (`src/modes/ui.js`): Tab tap cycles, hold 0.25 s opens the picker, arrows / click, release selects, plane row locked unless free play, digits 1-7; touch MODE button tap / hold | check_modes_browser (tap, hold, release, digits, locked plane) |
| Player modes: walk, bike, ebike, skates, trishaw, jetpack, plane physics + rigs | player/player.gd | **done** (Phase 1a below): `src/modes/physics.js` (pure sim), `vehicles.js`, `player.js` | check_modes.mjs (99 assertions) |
| Follow camera (per-mode distance, spring arm) | player/player.gd _follow_cam | **done** `src/modes/camera.js` (pivot hip+1.4 m with move lead, dist walk 4.5 / bike 6 / plane 9, pitch 12 deg, -25..55, FOV 65, recentre after 1.5 s, arm vs terrain + buildings) | check_modes: distance, pivot, pitch clamp, recentre, arm |
| Collision (buildings, trees, props, water) | world / player | partial: buildings + props via world.collide | |
| Terrain from the real DEM, roads, sidewalks, buildings, trees, water, ground cover | world/terrain.gd, world_builder.gd | **stylised** (round 3): smoothed DEM, procedural style kit, no glbs | docs/WEB-COMPARE.md |
| Sky, sun, day cycle (24 min), night lighting | world/env.gd | **partial**: hour + sky + windows at night; no moon phases / stars audit, no season table | |
| Seasons (spring / summer / fall / winter tints, blossoms, leaf fall, snow) | world/env.gd, terrain.gd, foliage_wind.gdshader | todo | |
| Foliage wind + rider disturbance field | interact/field.gd | todo | |
| Quality tiers and pipeline warm-up | world/env.gd, pipeline_warmup.gd | **partial** (UI-1c: Low / High); shader warm-up n/a | |

## Phase 1a: travel modes (`web3/src/modes/*.js`, `player.js`, `input.js`)

Sim is a pure module (`modes/physics.js`, port of player.gd `_drive` / `_fly` / `_move_with_curb_step` / `_push_out`); `player.js` wraps it with rigs and animation. Tests:
`node web3/tools/check_modes.mjs` (99 assertions, headless), `python3 web3/tools/check_modes_browser.py <build dir> [shots dir]` (real page, swiftshader).

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Walk 8 m/s, accel 20, turn 200 deg/s, sprint x1.8 (stamina 6 s drain, 0.25/s regen), reverse 0.3x, tank steering | player.gd MODES, _drive | **done** (sprint has a 0.15 re-arm latch so it cannot flicker at 0 stamina; Godot sustains it) | check_modes: top speed, sprint, stamina, reverse, turn |
| Bike 14 / turn 110, e-bike 18 / 100, skates 7 / 150 (accel 5), trishaw 6 / 70 (accel 1.8), wheeled sprint x1.35, turn scales with speed (full at 2 m/s) | MODES, SPRINT_WHEELS | **done** (e-bike = bike with the higher speed / accel as Godot, no separate assist state) | check_modes: top speeds, sprint, accel, turn, no turn when stopped |
| Release-brake at 2x accel | _drive move_toward | **done** | check_modes: brake |
| Jump 1.2 m on foot, bunny hop HOP_H 0.5 m on wheels | JUMP_H, HOP_H | **done** | check_modes: peaks for walk / bike / ebike / skates / trishaw / jetpack |
| Curb step-up 0.35 m (foot, jetpack skim) / 0.25 m (wheels), eased visual, blocked above; a hop clears a 0.4 m ledge | _move_with_curb_step, STEP_FOOT, STEP_WHEEL, _step_smooth | **done** (heightfield model: a rise above the step height steeper than about 42 deg is a wall, smooth slopes are not) | check_modes: curb, ledge, hop, slope, drop |
| Push-out from people / cars / buses, skipped above 2.2 m (buses 3.4 m), speed clamp when driving into it | _push_out, _bus_push | **done** (`obstacles.js`; the crowd feeds boxes within 12 m via `crowd.obst`) | check_modes: obstacles |
| Building collision, stuck recovery after 2 s | move_and_slide, recover_stuck | **done** (recovers to the last safe spot) | manual |
| Jetpack (Bennett): Space = power (climb 4.5 m/s, 5 s of fuel), no input = gravity, forward without power = level flight (hover burn), forward pitch only from forward input (78 deg), strafe bank, refuel 0.5/s on the ground, free play unlimited | jetpack branch of _drive, JET_* | **done** | check_modes: 12 jetpack cases; browser: Space / release / W |
| Plane: W/S throttle, airspeed to 70 (accel 6, brake 10), pitch +-35 (Down arrow = nose up), roll +-60 with self-level, yaw Q/E, taxi steering, no stall (sink to 15 m/s), rotate above 24 m/s | _fly, LIFT_V | **done** | check_modes: throttle, takeoff, pitch, roll, level, sink |
| Plane landing / crash: touchdown > 3 m/s or gear up = crash (back to the takeoff spot), landings / crashes counters, G gear, F (or touch MODE) exits when stopped | LAND_VY, crashed signal | **done** | check_modes: hard / soft / gear-up; browser: spawn + throttle |
| Free play: all rides + plane, unlimited sprint / fuel | free_play | **done** (`?free=1`, localStorage `srs.freeplay`, `player.setFreePlay`) | browser |
| Riders + vehicles from the kit: pedalling, skating stride, run / walk, jetpack flames, seated pilot, spinning wheels / prop, gear retract, lean into turns | _build_visual, _animate | **done** (`vehicles.js`, `player.animate`) | screenshots |
| Bell (B), 0.4 s cooldown | bell action | partial (synth ding; NPCs do not make way) | manual |
| Cycle head / tail lights at night | _build_cycle_lights | todo | |
| Handlebar steer angle, plane control surfaces, plane lights / flaps | _animate, _animate_plane | todo (bike leans instead; plane has prop + gear) | |

## Phase 2: city life

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Ambient pedestrians (sidewalks, trail, patios, parks) with LOD | crowd/crowd.gd, crowd_lod.gd | partial: instanced capsule walkers | |
| Cyclists / skaters on bike lanes and the SRT | crowd/crowd.gd | todo | |
| Road traffic with car following, junction reservation, honk | crowd/traffic.gd | partial: parked + moving cars | |
| Greenlink downtown trolley + stops + bell | crowd/trolley.gd | partial: trolley model | |
| Greenlink buses | content/content.gd | todo | |
| Bike taxi (pedicabs, phone call, fare) | crowd/pedicab.gd | todo | |
| BCycle stations | content/content.gd | todo | |
| Wildlife: birds, mallards, herons, squirrels, dogs on leashes, butterflies, swamp rabbits | world/wildlife.gd | todo | |
| Weather: clear, hazy, fog, overcast, rain, storm, snow + wetness | weather/weather.gd | todo | |
| Events calendar + festival props (real Greenville events) | events/events.gd, festival_props.gd | todo | |
| Event / weather / season pickers in settings | ui/menus.gd | todo (use `ui.addSetting`) | |
| Crowd + traffic density by time and place | crowd.gd | todo | |

## Phase 3: content + UI

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| NPCs, dialogue, shops, eat / drink | content/content.gd | todo | |
| Quests + quest log (J) | content/content.gd | todo | |
| Restaurants, real business names, storefront signs | content/content.gd, world/storefront_sign.gdshader | todo | |
| Hammocks (H beside two trees) | content/content.gd, interact | **done** (Phase 1b below) | check_interact, test_interact |
| Sit and watch (bench, picnic table, swing) with 60x time | interact/sit.gd | **done for benches + hammock** (no picnic tables / swings in the web kit) | check_interact, test_interact |
| Lore cards + Lore log | events/lore.gd | todo | |
| Minigames / journal activities (Mice on Main...) | interact/minigames.gd | todo | |
| Three Parks Loop wayfinding (R) | interact/loop.gd | **done** (baked route, dashed line, HUD line via `srs:info`, checkpoints pay via `Save.addBucks`, trail signs) | check_interact, test_interact |
| Hidden spots, wildlife journal sightings | interact/spots.gd, sightings.gd | **done** (5 of 8 spots are inside the web map; 4 procedural species) | check_interact, test_interact |
| Journal page, Postcards page | ui/journal.gd, postcards.gd | todo | |
| Photo mode (orbit cam, grades, postcards) | ui/photo_mode.gd | todo (touch photo chip is wired: `srs:feature {photo:true}`) | |
| Wardrobe (build, skin, hair, face, outfit, turntable) | ui/wardrobe.gd | todo (save `appearance` blob is ready) | |
| Rabbit Bucks economy (shop, rewards, loop payouts, rides unlock in story) | main.gd econ, content.gd | partial: counter + `Save.addBucks` only | |
| Tree touch / shake, acorns | interact/touch.gd | todo | |
| Tips, facts, real Greenville data in menus | data/content/tips.json | **done** (loading tips) | |

## Phase 4: special areas

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Falls Park district (tiers, stairs, walls, Liberty Bridge landing) | world/falls_district.gd | **stylised** (stepped cascade, procedural bridge) | |
| Reedy River Falls water / cascade / spray shaders | world/falls_*.gdshader | **stylised** | |
| Swimming (river reaches, pools, lakes, no-swim above drops) | interact/swim.gd | **done** (river ribbons + ponds from the tile water meshes; Furman Lake is outside the web map) | check_interact, test_interact |
| Paraglider (launch points, thermals, ridge lift) | interact/glide.gd | **done** except ridge lift (no wind / Paris Mountain in the web map) | check_interact, test_interact |
| Greenville Zoo | world/zoo.gd | todo | |
| KGMU airport, aircraft schedule, arcade plane | world/airport.gd, player.gd plane | arcade plane **done** (Phase 1a); KGMU itself is outside the web map (x 4666 vs bbox to 1280), so the plane spawns on a clear 260 m run near the rider; airport + schedule todo | check_modes plane cases |
| North vista countryside beyond Travelers Rest | world/north_vista.gd | todo | |
| Paris Mountain, Furman, Travelers Rest extents | world_builder.gd | partial: streamed tiles | |
| Hero landmarks and downtown hero facades | world_builder.gd, landmarks.json, v3_hero_facades.json | **stylised** | |
| Springer St tunnel, bridge decks (reverb hooks) | world_builder.gd, audio.gd | partial (geometry) | |
| Boundary focus polygon | world/focus.gd | todo | |
| Story / compact Falls proving scene | compact_main.gd, ui/compact_menu.gd | n/a | |

## Phase 5: audio + co-op

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Ambience beds by time / season / place | audio/audio.gd | todo (volume settings and events are ready) | |
| Rider audio (pedals, tires by surface, footsteps, bell, jetpack, plane, touchdown) | audio.gd | todo | |
| Birds, water, people, church bells, Greenlink | audio.gd | todo | |
| Tunnel / bridge reverb bus | audio.gd | todo | |
| Generative music score (156 fragments, 8 sets) | audio/music.gd | todo | |
| Co-op host / join, name tags, party markers | net/net.gd | todo (WebRTC / WebSocket relay needed; title has room for a Co-op button) | |
| Text chat + quick phrases | net.gd | todo (hotkey gate ready) | |
| Races, trishaw passenger seat | net.gd | todo | |
| Host-owned time / weather / calendar | net.gd | todo | |

## Phase 1b: interactions (`web3/src/interact/*.js`, one hook block in `main.js`)

Owner: interact agent. Entry point `src/interact/index.js` (`new Interact({...})` in main.js, `window.__srs.interact`). It reads keys from `input.edges` (keyboard and the touch buttons of `ui/touch.js` both work),
drives the rider through `player.setPose()` on the walk rig while it owns the player (swim, glide, sit, hammock; `ix.busy`, `player.parked = true`, `ixr.drive` makes main skip `player.update()`), and talks to the HUD only through the
`srs:*` event bus (`srs:prompt`, `srs:toast`, `srs:info`, `srs:hammock-near`, `srs:feature`). Keys: F sit / hang at a spot / deploy glider while falling, H hammock, G glider (falling), Space climb out / launch, R loop route, P photo mode (Enter saves a postcard PNG), K field journal (J is left to the quest log; the pause menu can call `__srs.interact.explore.toggleJournal()`).

| Feature | Godot source | Three.js status | Test |
|---|---|---|---|
| Water query: river ribbons + ponds are the tiles' real water triangles (surface height, slope); synthetic shoaling depth (0.5 m per m from the bank, 2.5 m max) because the web terrain bed sits at the surface | swim.gd water_at | done (`interact/water.js`, indexed per tile from `onTile`) | check_interact: water |
| Swim: enter deeper than 1.2 m, stroke 1.6 m/s (Shift 2.4), camera-relative, tread when idle, current drift, Ctrl dive 1.2 m, splash + ring, crawl / tread pose | swim.gd | done (no stamina in the web sim, so sprint does not drain; no drip particles or splash sound) | check_interact: swim; test_interact: swim |
| Climb out: Space at a bank within 1.6 m, or swim into it (wade up shoals / ledge grab over 0.5 m with a 0.8 s climb pose); walls hold you in | swim.gd exit_spot, _exit | done | check_interact; test_interact |
| No swimming above a drop: steep water triangles, the falls core disc and the upstream reach above the pool level are `drop` water and hold the swimmer back | swim.gd _drop / LIP | done (constants in `water.js` FALLS are specific to this terrain build) | check_interact |
| Wheels wait at the bank (parked bike / skates / jetpack marker), return on exit | swim.gd _parked_marker | done | check_interact; test_interact |
| Paraglider: G while falling > 6 m, Space at a launch point (Liberty Bridge mid-span, Falls overlook) or with a 20 m drop within 30 m; 9 m/s, sink 1.5, A/D bank 40 deg/s, W/S speed, auto-flare, hard landing > 3 m/s, park thermals 12-17 h | glide.gd | done (procedural orange / green wing; ridge lift and the Honor Tower / Paris Mountain launches need content outside the web map) | check_interact: glide; test_interact |
| Sit on benches (F within 1.6 m), ease onto the seat, seated pose, low wide camera, 3 s idle -> 60x clock, caption "SITTING AT PLACE, TIME", any key / tap / stick stands, 0.6 s grace | sit.gd, content.gd use() | done (benches from the tile props; the sky hour is main.js `hour`, advanced through `ixr.dHour` / `ixr.rate`, see below) | check_interact: seats; test_interact |
| Hammock (H): between the best tree pair 3-6 m apart within 15 m (ground within 1.2 m), else two posts on flat ground; rest = one hour passes + tip; H / any key packs up | content.gd hammock_key, hang, get_up | done (procedural striped cloth + ropes) | check_interact: hammock; test_interact |
| Hammock prompt / touch button ONLY beside a valid pair within 6 m (or hammock up): `srs:hammock-near {near}` + H prompt pill | content.gd hammock_near | done (cached 0.3 s) | check_interact; test_interact |
| Named hammock spots: F within 10 m hangs there with its rest text; post + label markers | content.gd near_spot | done for the 4 in the map | check_interact |
| Interaction prompts (floating pill) and context: Sit, Hang a hammock, Climb out, Deploy paraglider, Jump to launch | interact.gd, content.gd use() | done via `srs:prompt` (pill in the HUD, tap icon on touch); `ix.wantsF` tells other F handlers when interact has an F action | check_interact |
| Hidden spots (radius + height band, once per save, title card, postcard frame) | spots.gd, data/content/spots.json | done: `interact/data/spots.json`, journal in `Save.mod('journal')` | check_interact; test_interact |
| Wildlife sightings (8 m, 25 degree cone, 1.5 s looking stamps the species) | sightings.gd | done with 4 ambient procedural species (mallard, heron, gray squirrel, cottontail; `interact/wildlife.js`) | check_interact; test_interact |
| Explore: journal page (J), photo mode (P, Enter saves a framed postcard PNG) | explore.gd | minimal versions. The UI agent's Journal / Postcards pages can replace them: data is `Save.mod('journal')` {spots, species, frames, photos, checkpoints, loops, bucks} | test_interact |
| Three Parks Loop: baked A* route (`tools/bake_loop.py`), R dashed line, HUD line, 12 m checkpoints in order (+50 Rabbit Bucks via `Save.addBucks`), trail signs | loop.gd | done (no map overlay: the web map is the UI agent's) | check_interact; test_interact |
| Tree touch / shake, acorns, foliage disturbance | touch.gd, field.gd | todo (not in this phase) | |
| Minigames | minigames.gd | todo | |

Hooks in `main.js` (all one-liners, marked `interact/`): construct after `hour` exists (`getHour: () => hour`), `world.onTile` also calls `ix.onTile`, `ixr = ix.update(dt, inp, {yaw})` before `player.update` (skipped when `ixr.drive`),
`ix.postCamera(camera, dt, fcam)` after the follow camera (sit camera, glider chase distance), and the clock line: `hour += dt / 60 * ixr.rate`, then `hour += ixr.dHour` (hammock hour, sit-and-watch 60x). `sky.js` is unchanged: it only reads `hour`.
Notes for the other agents: interact consumes the `KeyF` edge only when it acts (an unhandled F is left for 0.3 s, then dropped); it always consumes `KeyH`, `KeyP`, `KeyR`, `KeyK`. Player API used: `pos`, `mode`, `heading`, `grounded`, `sim` (x y z vx vz vy onFloor speed), `syncPos`, `setPose`, `setMode('walk')`, `place`, `rigs.walk.rider.userData`, `group`; `player.parked` is set while interact owns the rider (blocks vehicle selection).
Tests: `node web3/tools/check_interact.mjs` (headless Node, 136 checks: the real Interact class against a synthetic world with a river, cliff, benches and trees, and a fake player with the player.js API; constants match interact/*.gd), `node web3/tools/test_interact.mjs [url]` (54 checks in a real page in headless Chromium: hammock beside a real tree pair / bench sit + 60x watch / swim, climb out, wheels at the bank / glide / spots / sightings / loop payout / photo + journal; needs a static server over a build dir, see the file header; `tools/cdp_lib.mjs` is the CDP driver).
Cost: `Interact.update` averages 0.4 ms per frame of CPU (`ix.stat`), plus about 8 extra draw calls (4 instanced wildlife meshes, spot markers, loop line when R is on); under `?bench=1` interact is disabled, so the bench numbers are unchanged. rog GTX 970M bench of this build (`build/web-compare/interact/`): capped 60 fps avg (1% low 57.7), uncapped 262.9 fps avg (1% low 134.8).
