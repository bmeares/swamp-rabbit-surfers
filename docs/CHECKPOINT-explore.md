# Checkpoint: small rewards for looking (explore), 2026-09-25

Photo mode, sit and watch, the wildlife journal and hidden spots. Nothing committed. Headless-verified only (no GPU here).

## How it hangs together
- `game/interact/explore.gd` is a child of the Interact autoload (`interact.gd` creates it in `_ready`). It binds to Main
  the way Interact does (never edits main.gd / player.gd), runs headless too (not gated by `Interact.enabled`), and is
  `PROCESS_MODE_ALWAYS` so it can decorate the pause menu. Children (pausable): `photo` (ui/photo_mode.gd), `sit`
  (interact/sit.gd), `sightings` (interact/sightings.gd), `spots` (interact/spots.gd). Its CanvasLayer (layer 6) holds the
  journal toast, the hidden-spot title card and the sitting caption, all themed with `menus.make_theme()`.
- Save: `save.json` -> `"journal": {"species": {id: stamp}, "spots": {id: stamp}, "frames": [frame ids], "postcards": [meta]}`.
  A stamp is `ex.when()` = `{date "Tuesday, September 1", short "Tue Sep 1" (Events.date_text), season, hour, clock "6:42 pm",
  day}` (+ `place` for species). Host / offline commit through `main.set_save` (like content.commit); a co-op client keeps
  it in its own save.json. Nothing goes into `save.found` and nothing pays Rabbit Bucks (exact ledgers in the other checks
  stay exact). A New Game drops the journal with the rest of the save.
- Place words (`ex.place_name`): the hidden spot you are in, a landmark within 60 m, the park polygon you are in, a landmark
  within 250 m, the neighborhood (profile display name), else "Greenville".

## 1. Photo mode (`game/ui/photo_mode.gd`)
- P / R3 (`photo` action) enters when there is a rider, no title / pause / map / dialogue. `Engine.time_scale` eases 1 -> 0
  over 0.7 s of real time (tween with `set_ignore_time_scale`), `env.frozen` is set, the rider is parked; every other
  CanvasLayer hides (re-hidden each frame: photo runs at process_priority 1000, after main.gd re-shows its HUD).
  `content.photo_cam` points at the photo camera meanwhile, so events / lore / net hide their UI as before.
- Camera: orbit A/D (left stick), tilt W/S, Shift + W/S dolly 3-14 m, zoom Z/X, LB/RB or the wheel 40-70 mm as full-frame
  vertical FOV (`2 atan(12 / f)`: 50 mm = 26.99 deg), left-drag orbits; kept 0.35 m over the ground.
- Grades (V / D-pad right): Natural (a light vignette), Warm film (desaturate 18%, warm lift, soft S-curve, lifted blacks,
  fine grain, vignette), Dusk (violet shadows, peach highlights). A `hint_screen_texture` canvas shader on layer 50.
- Thirds grid (H / Y): cream lines at 38% and gold power points. Frames (N / D-pad left): Postcard Cream plus each frame
  unlocked at a hidden spot.
- Enter / KP Enter / RT (`photo_save`): the postcard card is drawn over the graded view for one frame: the frame's border
  (3% of the height on three sides, 14% at the bottom), a 1 px inner rule, the caption on the bottom strip (place in Fraunces
  at 40% of the strip, "TUESDAY, SEPTEMBER 1 · FALL · 6:42 PM" in Source Sans small caps, both in the frame's ink colour)
  and a round GREENVILLE / date / S.C. postmark with wavy cancel lines. The viewport image goes to
  `user://postcards/postcard_<stamp>.png` plus a 384 px `_thumb.png`; a shutter flash; "POSTCARD SAVED · PLACE" in the chrome.
  Headless the capture is a no-op; the metadata (place, date, short, season, hour, clock, day, grade, frame, frame_name,
  focal_mm, x, z, file "", thumb "") is still recorded. `content.photos += 1` and `content.event("photo")` keep the shutter
  sound, Events' photo activities and quest photo steps working.
- P again leaves (time eases back over 0.45 s); Esc opens the pause menu and leaves photo mode at once.
- `content.toggle_photo(p)` stays as a compat entry (events, check_activities): first call enters, second takes the legacy
  `user://photos` snapshot and leaves with the HUD back immediately.

## 2. Sit and watch (`game/interact/sit.gd`, seats in `content.gd`)
- Seats: `world.seats` (benches, picnic tables, park swings, porch swings: world_builder SEAT_MARKS), every landmark
  `seat*` empty in `world.anchors` (today Sirrine Stadium's seat_home / seat_away; the Furman bell tower and fire tower
  ruin layouts name seats that land here when their glbs carry the empties), the Cafe patio and hammocks.
  Trailhead kiosks have only a `read_point` in the Codex catalog, so there is no kiosk bench to sit on.
  `content.seat_kind` ("bench" / "patio" / "hammock") marks a seated rider; `content.stand_up(p)` is the one way up.
- On sitting the camera eases (1.6 s) to a low, wide view (64 deg): 1 m up, 2.6 m behind, 1.1 m aside, looking 30 m out
  and up; in a hammock beside it looking up past the canopy. After 3 s without input env is frozen and advanced here at
  60x its own band pace (`dt * 60 / env.secs_per_hour(hour)`, day rollover, `changed` quarter-hourly like env.gd): the sun,
  shadows, sky, lamps and windows follow. Ambience and Music buses duck 5 dB (relative, eased). Caption bottom right in
  small caps: "SITTING AT FALLS PARK, 6:42 PM" ("RESTING AT" in a hammock).
- Any key, button, mouse button or stick push (after a 0.6 s grace) stands up and restores `env.frozen` as it was. F stands
  up through content.use; Esc and P end the watch but keep you seated.

## 3. Wildlife journal (`world/wildlife.gd` SPECIES + `interact/sightings.gd` + `ui/journal.gd`)
- 11 species: Northern Cardinal, Blue Jay, Northern Mockingbird, Mallard, Great Blue Heron, Eastern Gray Squirrel,
  Monarch, Eastern Tiger Swallowtail, Trail Dog, Swamp Rabbit (new: a procedural rabbit on the grass 12.5 m off the Reedy's
  centreline at dawn, dusk and night; nibbles, hops 8 x 1.1 m away within 6 m) and Yellow-bellied Slider (new: Codex
  `turtle_on_log` basking 6 m off the centreline and on Furman lake, warm seasons by day). Each has a name, a one-line fact
  and when / where it is seen. `wildlife.sightable()` lists what is showing.
- Within 8 m of the rider and inside a 25 deg cone of the current camera (headless without a camera: the rider's facing
  from 1.6 m), 1.5 s of continuous looking stamps it once: place, date, season, time. A toast on the right:
  "NEW IN YOUR JOURNAL · 7 / 11", the name in Fraunces, the fact.
- Journal page: title "Journal" with "7 / 11" in gold small caps; a two-column card grid (seen: fact + "FIRST SEEN AT
  <PLACE>, TUE SEP 1"; unseen: "Not seen yet."); then Hidden spots with "FOUND 3 / 8".

## 4. Hidden spots (`game/data/content/spots.json`, `interact/spots.gd`)
| id | name | x, z | radius | height over terrain | frame |
|---|---|---|---|---|---|
| leap_of_faith | Leap of Faith Overlook (Cancer Survivors Park, OSM way 396567003) | 270.8, 519.2 | 12 | -1.5..6 | Survivor's Gold |
| wyche_pavilion | The Reedy at the Wyche Pavilion (OSM way 45268872) | -61.4, -142.9 | 14 | -1.5..6 | Carriage Brick |
| furman_peninsula | Furman Lake Peninsula (the bell tower's point) | -3541.7, -9138.7 | 12 | -1.5..6 | Paladin Purple |
| paris_summit | Paris Mountain Summit (the heightmap's high point, = glide.gd's launch) | 2903.0, -11611.0 | 40 | -1.5..8 | Blue Ridge Haze |
| honor_tower_top | Top of Honor Tower (the deck, not the base) | -1133.8, -607.0 | 9 | 20..60 | Unity Meadow |
| springer_tunnel | Springer Street Tunnel (the floor, not the road above) | 43.2, 821.2 | 7 | -1.5..3.2 | Tunnel Lamp |
| falls_lawn | The Lawn Under the Bridge (under the Liberty Bridge's east arm) | 26.0, -16.0 | 9 | -1.5..3 | Reedy Falls |
| cafe_patio | Swamp Rabbit Cafe Patio (the glb's `patio` empty) | -1893.2, -2687.4 | 5 | -1.5..4 | Rabbit Cream |
- Each has lat/lon (x/z are its TM projection, checked to 1 m by tools/check_content.py with pyproj), a hint, two sentences
  of lore in a calm voice and a frame reward `{kind "frame", id, name, border, rule, ink}`; `default_frame` is Postcard Cream.
- Found once per save: a centred title card fades in 0.6 s, holds 2 s, fades 0.9 s: "HIDDEN SPOT · 3 OF 8" (small caps),
  the name (Fraunces 44), a centred gold rule, the lore, "POSTCARD FRAME UNLOCKED · UNITY MEADOW", over a soft radial pool
  of warm shade; the park chime at -8 dB. Found during photo mode: shown after it.

## Pause pages
- menus.gd has no hook, so explore watches `main.menus.pause_ui` and, the frame it appears, inserts a row above Resume:
  `JOURNAL  7 / 11 · POSTCARDS  4` as LinkButtons in the gold small caps with the gold focus frame (keyboard / pad
  reachable; LinkButtons so check_ui's exact list of the column's Buttons stays as menus.gd builds it). Each opens its
  page beside the column (a PanelContainer in the pause theme, scrolling, Close chip; the link again closes it).
- Postcards page: "Postcards" + "N SAVED", the frames unlocked ("FRAMES 3 / 9 · POSTCARD CREAM, ..."), a 3-column grid,
  newest first: the thumbnail on a mount in the frame's colour, the place in Fraunces, the date / season / time in small caps.
  A postcard with no file (headless) is painted: a sky in its grade over a ground band, the frame's rule as a keyline.

## In-world labels (Bennett: "info text UI elements need to be cleaned up and made pretty")
- `content.style_tag(l)` dresses a Label3D like the menus: Source Sans 3 semibold, all small caps (`smcp` + `c2sc`, the
  text itself unchanged), 40 px at 0.0042 m/px, cream with a 9 px warm-brown outline, billboarded, and a rounded warm-brown
  backing card (`content/tag_backing.gdshader`: billboarded, sized per instance to the text + 0.2 x 0.11 m padding, a thin
  gold inner edge, one shared material with instance uniforms `size` / `fade`) that fades with the text.
  `floating_tag` (restaurant / BCycle / hammock / bus-stop signs, NPC names, bus lines, and world_builder's landmark and
  placeholder names) uses it with the existing near-and-facing fade. Interact's parked-wheels tag uses it; the Three Parks
  Loop sign text (printed on the sign face) takes the font and colours without a card.

## Content corrections (coordinator, Bennett's Android read)
- Tip `tip_cycling_without_age`: "In 2025, volunteers donated a Cycling Without Age trishaw to the Prisma Health Roger C.
  Peace Adaptive Sports Center." Walt Pruitt (npcs.json personality, dialogue.json start line) now pilots that trishaw at
  the Adaptive Sports Center instead of "for Cycling Without Age". No other CWA claim in the content or code.
- Lore `lore_vwg` one-liner "An arts district on Pendleton Street." -> "The city's arts district, and once a village of its
  own."; its detail says it grew up as its own mill village around the west side mills before Greenville annexed it.
  New tip `tip_village_west_greenville` (replacing `tip_liberty_2004`, folded into `tip_liberty_bridge`: 355 ft, 2004, one
  side only). Rewritten for accuracy / concreteness: tip_srt_rail (Greenville & Northern), tip_srt_length, tip_camperdown,
  tip_city_falls, tip_poinsett (the Poinsett Hotel), tip_honor_tower, tip_furman_tower (1854), tip_greenlink (the free
  trolley). All tips fit the loading screen's one line (<= 121 characters). Sources in data/ and the game copies in
  game/data/content/ both edited (osm_to_world copies data/ over them). 40 tips (check_content count).

## Checks (run individually, each with its own XDG_DATA_HOME)
Last results (2026-09-25, each alone with a fresh XDG_DATA_HOME, the check_all `run` way; working tree):
- check_content ALL OK (spots 8, tips 40). check_ui PASS (incl. the new "explore" line). check_interact PASS (all 12 lines).
  check_wildlife PASS.
- check_first_five: every step through "total" ok except `spawn` (it looks for "Loading Greenville" in Loading/Tip; the
  mobile-UX agent's new loading screen puts that in Loading/Status/Text) and then `host` (co-op host timed out). Neither
  step touches explore code; they need the loading-screen / net owners.
- check_audio (not mine): fails "retired sounds gone" and runtime events bus_door / church_bell_noon on the sound agent's
  in-progress audio.gd; the same check passed on a snapshot with the committed audio.gd plus my changes.
- `tools/check_interact.gd` 7-11: photo (HUD off, time_scale 0 after the ease, clock / NPC / game clock held, parked, 50 mm
  = 26.99 deg, zoom, grade, grid, postcard metadata exact incl. place "Liberty Bridge", Events date, season, clock, grade,
  frame, focal, on disk, no capture dir headless, content.photos + 1; out: time_scale 1, HUD back, clock running); sit
  (bench found, seated, camera current, not watching before 3 s, then watching with env frozen, measured clock x50-70, Music
  -5 dB, caption "SITTING AT ... <clock>", a key -> up, clock x0.5-1.5, duck back; hammock "RESTING AT", jump -> up);
  journal (mallard 6 m ahead: not at 1.0 s, stamped by 1.9 s with place / date / season, on disk, toast "Mallard"; a
  squirrel 7.5 m behind and a slider 12 m ahead not stamped; 11 species; 4 procedural rabbits); spots (tower base no, deck
  yes with the exact card texts in Fraunces, gone after 4 s, shown once; tunnel road no, floor yes; frames on disk, photo
  frames 3; nothing in save.found); pages (links "JOURNAL  n / 11", "POSTCARDS  1"; Journal progress, the mallard stamp, an
  unseen "Not seen yet.", "FOUND 2 / 8"; Postcards 1 painted card "Liberty Bridge").
- `tools/check_ui.gd` (appended "explore"): the two links above Resume in Source Sans, the Journal page heading in Fraunces
  with "n / 11" and "found n / 8", the Postcards grid and frames line, and P / Enter / V / N / H / X / Z bound once each.
- `tools/check_content.py`: spots.json (8, unique ids and frame ids, bounds, x/z = TM(lat/lon) within 1 m, radius 3-60,
  height band, name / place / hint, two-sentence lore <= 50 words, #rrggbb frame colours).

## Hand-off edits (files I do not own or released)
main.gd and player.gd were released to the mobile-UX agent; I made no edits to either.
1. `game/main.gd` `_process`, keep F / M from acting under photo mode (today content.use already ignores F there; the plane,
   kiosk and crowd uses and the map toggle do not). Replace
   `if Input.is_action_just_pressed("map"):` with
   `if Input.is_action_just_pressed("map") and not (has_node("/root/Interact") and get_node("/root/Interact").explore.photo.active):`
   and replace `if p and Input.is_action_just_pressed("use") and _plane_use(p):` with
   `if p and has_node("/root/Interact") and get_node("/root/Interact").explore.photo.active: pass` + a new line
   `elif p and Input.is_action_just_pressed("use") and _plane_use(p):`.
2. `game/main.gd` `_process`: `hud.get_parent().visible = p != null and menus.title_ui == null and not (has_node("/root/Interact") and get_node("/root/Interact").explore.photo.active)`
   (photo mode re-hides it every frame today; this makes it clean).
3. `game/main.gd` `_hud()`, after `ride_tag.position = ...`: `CONTENT.style_tag(ride_tag)` (the passenger tag in the theme).
4. `game/ui/menus.gd`: a hook instead of explore's polling: `signal pause_opened(column: VBoxContainer)` and, in
   `open_pause()` just before `add_child(pause_ui)`: `pause_opened.emit(v)`. And the Controls text: replace
   `Photo P / R3` with `Photo P / R3, Enter saves a postcard     Sit F on any seat, then wait     Journal and Postcards in this menu`.
   If the column should carry real Buttons for the pages, update check_ui's `pause` item list with them in the same edit.
5. Label3Ds outside my files that should take the theme: `world/world_builder.gd:1120` and `:2843`, `events/events.gd:371`,
   `net/net.gd:395`, `crowd/pedicab.gd:49`, `crowd/crowd.gd:619` (chat bubbles): one line after each text is set:
   `preload("res://content/content.gd").style_tag(l)` (use the local variable name; pass `a := 0.0` if the owner fades it in).
6. Gamepad Back / Select is the map (`map`, button 4) today, so photo mode stays on R3 (button 8); binding Back to photo too
   would open the map at the same time. Whoever owns the pad layout can move the map if Back should be photo mode.
7. The brief's `sit` action: sitting is F (`use`), handled by content.use; a separate `sit` action on F would double-fire,
   so none was added.

## Left / next
- GPU look: the grade shader strengths, the postcard layout at 1080p, the postmark, the sit camera framing on benches that
  face walls, the label backing cards at distance, the procedural swamp rabbit (a Codex `swamp_rabbit.glb` with sit / nibble
  / hop clips would replace it: wildlife.rabbit_visual).
- Sightings do not accumulate during photo mode (time is 0 there).
- The Wyche Pavilion and Leap of Faith spots use OSM geometry centroids; the lawn spot sits under the bridge's east arm as the
  headless ray probe found it; check them on the GPU.
