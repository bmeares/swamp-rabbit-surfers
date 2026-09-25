# Checkpoint: mobile UX (map, HUD, touch controls, camera, loading screen)

Bennett's Android test (arm64, Mobile renderer, touch): the map was illegible (every label at once), the camera
sat at the rider's feet, the HUD was plain Godot squares. Linux showed the same camera. This round fixes all
three and the loading screen's broken second tip line.

Status: DONE for this round (not committed). Remaining items under "Left".

## What changed

### Map (game/ui/map_screen.gd, rewritten)
- Painted paper map in the art direction: the heightmap (every 10th pixel, about 40 m) as a half-float texture,
  hill-shaded in a canvas shader with 25 m contours (100 m index contours) and a low-to-high paper tint; water in
  the sky teal with a darker rim; parks soft green; roads thin cream (hairlines for minor streets, cased widths for
  motorway, trunk, primary and secondary); the Swamp Rabbit Trail as the gold hero line on an umber casing; a
  soft paper vignette. No default Godot squares: the side panel, legend, pin card and round buttons all use
  menus.gd `make_theme()` plus hud.gd's `_extend()` (scroll bars, item lists).
- Labels in Source Sans 3 small caps (`smcp` on mixed case for places, `c2sc` letter-spaced caps for
  neighbourhoods), cream / gold on a soft dark halo, a coloured dot per kind.
- Zoom bands (`BANDS`): wide (zoom < 2.6) shows neighbourhood names and the six top landmarks (Falls Park,
  Unity Park, Fluor Field, Swamp Rabbit Cafe, Furman, Paris Mountain); mid (< 7) adds parks and landmarks;
  close adds trailhead kiosks and BCycle; street level (zoom 11+) adds restaurants and Greenlink stops.
- Placement: greedy by priority in screen space, four candidate positions around each dot (right, left, above,
  below). A point that fits nowhere joins the label it collides with as a cluster, drawn as a pill with the
  count; tap / click a pill to zoom into its members (at the closest zoom, the members list in the side panel).
  Neighbourhood names only fill the space left. The "You are here" marker keeps its space clear.
- Input: drag (mouse or one finger) pans, wheel / pinch (two ScreenDrag fingers) / trackpad pinch / + and -
  zoom about the cursor or fingers, the target button re-centres on the rider. A tap drops a pin with a
  "Fast travel" button (double-click travels at once); search results and the parks checklist centre the map on
  their pick. Kiosk open (`open_at`) keeps working: centred on the kiosk at zoom 8 (close band).
- The map now lives on its own CanvasLayer (8), above every HUD / prompt layer (bare labels from other systems
  used to draw over it) and under the menus (10). Other systems' overlays (events, co-op, the loop route) are
  kept above the map and redrawn on every view change; weather.gd's WeatherLine is styled and placed in the
  panel header.
- Performance: the base map is drawn into a retained canvas item once per zoom step (points pre-scaled so line
  widths and anti-aliasing stay in pixels) and pans / scales by transform in between; labels re-layout only
  when the view moves; the marker redraws only when the rider moves.

### HUD (new game/ui/hud.gd)
- Top-left card: a coin glyph drawn in code (gold disc, rim, rabbit ears on an R) with the Rabbit Bucks and a
  "+N" that drifts up on a gain, the wheels in gold small caps, the place name (park or neighbourhood polygon),
  status rows (plane gauges, delivery distance and time).
- Place banner: small caps with fading gold rules, fades in on a change of park / neighbourhood.
- Stamina (on foot) / jetpack fuel: a thin gold arc beside the rider, only while not full (red-orange under 25%).
- Toast for `main.msg`; the interaction prompt as a rounded pill with the binding glyph (key cap F, pad X,
  fingertip on touch), the "F: / F to / Press F / X / Use" wording stripped from main's prompt text.
- Compass strip along the top on touch devices (camera heading, the delivery target as a gold dot).
- Safe-area insets (`HUD.safe_insets()`, from DisplayServer.get_display_safe_area) on phones.
- Hides in photo mode (content.photo_cam or Interact.explore.photo.active) and while resting (parked, bench,
  hammock, sit and watch) fades out after 4 s without input.
- Merges the menus theme (+ scroll bars, item lists, progress bars, panels, `HudPill` / `HudPillCaps` Label
  variations) into the default theme once, so every unthemed Control in the game draws in the house style.
- Budget: no per-frame string formatting or allocation (text set only on change, regexes / fonts / StyleBoxes
  cached, gauges redrawn only while visible or when the compass heading moves).

### Touch controls (new game/ui/touch_controls.gd)
- Floating left joystick (lands where the thumb lands in the left 42% of the screen), right-half drag look,
  round thumb buttons in the safe area: Use / Jump / Sprint / Wheels in an arc at the bottom right, Map / Photo /
  Pause chips at the top right; translucent warm discs, cream rims, gold when held, drawn vector icons.
- Real multitouch (ScreenTouch / ScreenDrag indices) in `_unhandled_input`, so GUI controls (dialogue, shop,
  the map) always win a touch. Presses the same InputMap actions as the keyboard; look drags accumulate in
  `TouchControls.look` for the camera. Releases everything when hidden or paused.
- Joystick sign convention, verified end to end: screen up = move_forward (player.gd throttle =
  get_axis("move_back", "move_forward")), down = move_back, left / right = move_left / move_right (steer, as on
  desktop). The old main.gd Stick used the same mapping; Bennett's "down walks forward" came from the broken
  camera (see below). Mac still hud_touch: stick up for 2 s moved the rider 9.1 m along its forward axis.

### Loading screen (game/ui/menus.gd show_loading and helpers only)
- "LOADING GREENVILLE" in small caps with three dots that breathe in turn, a centred gold rule, and ONE fact
  line (Source Sans, autowrap off, shrunk 19 -> 14 px to fit 1100 px or skipped for a shorter one; only the
  first line of a tip) that cross-fades to the next of six every 5 s.
- The build blocks the main thread, so all six facts and the dots are laid out and drawn before it starts and
  only their modulate animates (applied straight to the RenderingServer, no redraw needed). The tick runs from
  process_frame and, during the build, from SceneTree.node_added, throttled to 30 presented frames a second.

### Display settings (game/ui/display_prefs.gd, the Settings panel rows in menus.gd, project.godot)
- `display/window/size/mode=3` (borderless fullscreen) by default on desktop; Settings "Fullscreen (F11)" toggle
  and the F11 action (`fullscreen`), saved as `fullscreen` in user://settings.json.
- Settings "Frame rate": a small themed pill (fps and ms, refreshed twice a second) top right, saved as
  `show_fps`.
- Mobile tier UI keys: `window/stretch/aspect="expand"` (no letterboxing on 20:9 phones),
  `window/stretch/scale.mobile=1.15` (thumb-sized UI). [input]: fullscreen (F11), look_left / right / up / down
  (right stick) for the camera.

## The camera cause

`world/terrain.gd` adds a non-current proxy Camera3D (`Terrain/@Camera3D`) so Terrain3D streams its collision
around the rider; the proxy sits AT the rider's position (feet height). It is the first Camera3D in the tree,
and player.gd created its own follow camera but never called make_current(). Once the title camera was freed
the viewport fell back to the proxy: the view from the rider's feet, on every renderer and platform (Android
and Linux alike). Mac run, before the fix: "current camera after spawn: /root/Main/World/Terrain/@Camera3D at
(-1081.0, 7.50, -734.5) (rider at (-1081.0, 7.50, -734.5))".

Fix (player.gd): make the rider's camera current on spawn and take the view back if it is ever the terrain's
proxy; plus the new rig (below).

## Applied edits in player.gd / main.gd / menus.gd (after the release)

- player.gd: the rider camera is made current on spawn and takes the view back if the terrain proxy is ever
  current (the terrain agent's own fix, `cam.current = false` + clear_current in world/terrain.gd, is also in).
  New rig: pivot hips (0.95 m) + 1.4 m, distance 4.5 m on foot / skates / jetpack, 6 m on the bike / e-bike /
  trishaw, 9 m in the plane, pitch clamped -25..+55 deg (default +12), FOV 65, a slight lead (0.1 s of velocity),
  one spring-arm ray per physics frame, never below the terrain height + 0.35 m. Look from touch drag, right mouse
  drag or the right stick; recentres behind the rider after 1.5 s of driving. `cam_xf` / `cam_pivot` are computed
  headless too; `-- --cam` creates the Camera3D headless. glide / swim still call `_follow_cam(dt, off)`: `off`
  now only sets the orbit distance.
- main.gd: `add_child(HUD.new(self))` replaces the square touch buttons and the Stick class; `hud_prompt = extra`
  feeds the HUD; the legacy `hud` Label stays as data (hidden). Exploration hand-offs 1-3
  (docs/CHECKPOINT-explore.md): F and M do nothing while photo mode is active, the HUD layer is hidden cleanly in
  photo mode, and the trishaw passenger tag goes through `CONTENT.style_tag`.
- menus.gd (exploration hand-off 4): `signal pause_opened(column)`, emitted in open_pause(); Journal and
  Postcards are real themed Buttons under Resume (they call explore.open_page; explore's LinkButton row is
  removed as it arrives, so explore can drop its polling and connect to pause_opened); the Controls text gains
  the photo-mode, postcard, sit and journal lines.
- tools/check_all.sh: `run camera ... check_camera.gd -- --cam` after `player`.

## Checks

- tools/check_map.gd: PASS (tap -> pin -> Fast travel, search, bands, overlap 0%, cluster tap, pinch / drag,
  kiosk, you are here, travel refused in a time trial).
- tools/check_ui.gd: PASS (the loading assertion now checks the status line, >= 2 distinct one-line facts that
  fit 1100 px, and the first fact up from frame one).
- Run the check_all way (fresh XDG_DATA_HOME each), after all edits: camera PASS, ui PASS, map PASS, first_five PASS.
- tools/check_camera.gd: current camera is the rider's; stick up 2 s -> 5.0 m/s along forward; stick down ->
  -1.5 m/s; camera 3.45 m above ground, 4.3 m behind, 4.50 m from the pivot, pitch 12.0, FOV 65; drag up -> -25.0
  (camera 0.57 m above ground), drag down -> 55.0; recentre 1.2 deg; bike 6.00 m; wall 2.2 m behind -> 1.70 m.
- tools/check_ui.gd: new `hud` step (card / toast pills rounded with 1 px border and shadow, bucks and place
  text, the default theme merged, legacy label hidden, prompt wording); the `pause` list is now
  Resume, Journal, Postcards, Sunrise ... Quit to title; `explore` checks the two Buttons under Resume.
- tools/check_first_five.gd: the `spawn` step's "loading tip seen" looked for "Loading Greenville" inside the
  Tip label; that is now its own status line, so the assertion checks the fact line + the status line.

## Stills (Mac Mini, Mobile renderer, 1280x720 fullscreen)

build/renders_mobile_ux/r3_forward_plus and r3_mobile (final, both renderers, after the camera fix):
- hud_touch: the rider in third person from 4.4 m behind and 3.3 m up, the trail, river and horizon in frame,
  HUD + touch controls; stick up for 2 s moved the rider 9.3 m (Forward+) / 9.2 m (Mobile) along its forward.
- hud_prompt, hud_map_wide / mid / close, title_screen.

build/renders_mobile_ux/r1 (first pass, before the camera fix: the view from the terrain proxy) and r2 (map fixes):
- hud_touch: the HUD with touch controls forced on, the rider walking away from the camera after 2 s of stick up.
- hud_prompt: at the Unity Park trailhead kiosk: prompt pill with the fingertip glyph, toast, card, compass.
- hud_map_wide / mid / close: the three label bands (wide: 6 top landmarks + 14 neighbourhoods; mid: 64 labels,
  16 pills; close: kiosks / BCycle, street level adds restaurants and stops).
- loading_mid_25 / 54 / 75: captured during the blocking build: fact 1, then the cross-fade.

## Left

- Foreign HUD text still draws as bare Labels over the view (visible in hud_touch: the Three Parks Loop line
  top left, the lore "F: read about ..." prompt above the pill, explore's "Now entering ..." card under the
  place banner). The list is below; each needs one line.
- The loading screen stalls about 4 s mid-build where the builder adds no nodes (see below).
- Not verified on a real phone: safe-area insets and multitouch (the Mac stills force the touch layout on).
- Syncing to the Mac: main.gd now needs the committed exploration code, so this run synced all game/*.gd,
  *.gdshader, *.uid and data/content/*.json (no assets, no world.json) to the Mac.

## Hand-off: text outside my files that still draws as a bare Label

Set `theme_type_variation = "HudPill"` (or "HudPillCaps") and hide the label when its text is empty:
- content/content.gd: `log_panel` (quest log), `banner`, the dialogue line label (~line 416), restaurant menu
  title (~776)
- events/events.gd: `hud` (event line), `big`
- events/lore.gd: `prompt` ("F: read about ..."; also collides with the HUD prompt pill at the bottom centre:
  better to set main.msg-style prompt text through main's `extra` or hud.gd), `card_text`, `log_label`
- interact/interact.gd: `hud` (Three Parks Loop line)
- net/net.gd: `log_label` (co-op chat), `info`
- crowd/pedicab.gd: the phone title (inside a panel; fine once the panel is themed, which the default-theme
  merge now does)
- World builder: the loading screen animates only while the builder adds nodes (Mac: 101 presented frames in
  the first 5.5 s, then a silent stretch to ~10 s). A `get_tree().call_group("loading_tick", "loading_tick")`
  inside the long loops that add no nodes (terrain, foliage placement) keeps it smooth; menus.gd joins that group.

## Round 2: no bare text over the view (exploration files released)

- Three Parks Loop line (interact/interact.gd `hud`): HudPill under the HUD card, hidden while empty.
- Lore prompt (events/lore.gd): the Label is data only; ui/hud.gd shows it as its prompt pill with the glyph
  ("Read about The River Came Back (+15)"). The lore line lore.gd appended to the loading Tip (the loading
  screen's second, fragment line) is removed. Lore log: HudPillCaps under the quest log.
- "Now entering ..." / park discovery (content/content.gd `show_banner`) and event announcements
  (events/events.gd `show_big`): the Labels stay as data (checks read them, self_modulate 0) and call
  `HUD.show_card(title, line)`: a Fraunces title over a gold small-caps line on a soft scrim, top centre under
  the compass, 2 s plus fades. The place banner is suppressed while it shows, and the top-left pills (loop, event
  line) fade out for it.
- Event line (events `hud`): HudPill in the top-left column; placeholder prop Label3Ds: content.style_tag.
- Quest log (content `log_panel`): HudPill in the top-left column (it sat under the touch chips top right).
- Co-op (net/net.gd): chat line HudPill, the co-op code / info HudPillCaps under the top-right chips, both hidden
  while empty; name tags in the tag font (content.style_tag, no backing, fixed size kept).
- The "Welcome to ..." toast was already hud.gd's pill.
- interact/loop.gd: the trail sign's Label3D was already styled; `double_sided = false` so it no longer reads
  mirrored from behind.
- tools/check_interact.gd `pages`: reads the Journal / Postcards Buttons (the pause column change of round 1).
- Checks, the check_all way: ui PASS, interact PASS, first_five PASS.
- Stills (Mobile renderer): build/renders_mobile_ux/r4_mobile/hud_touch.png, hud_card.png.
