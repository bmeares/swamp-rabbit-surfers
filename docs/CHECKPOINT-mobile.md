# Checkpoint: mobile UX (map, HUD, touch controls, camera, loading screen)

Bennett's Android test (arm64, Mobile renderer, touch): the map was illegible (every label at once), the camera
sat at the rider's feet, the HUD was plain Godot squares. Linux showed the same camera. This round fixes all
three and the loading screen's broken second tip line.

Status: IN PROGRESS (see "Left" at the end).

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

## Pending hand-off edits (player.gd, main.gd: not applied yet, waiting for "released")

Exact diff against the files as of this checkpoint (also build/renders_mobile_ux/handoff_player_main.diff;
re-generated by build/renders_mobile_ux/apply_player.py and apply_main.py, which assert every anchor):

- player.gd: the camera cause fix (make_current on spawn; take the view back from the terrain proxy) and the rig:
  pivot hips (0.95 m) + 1.4 m, distance 4.5 m on foot / skates / jetpack, 6 m on the bike / e-bike / trishaw,
  9 m in the plane, pitch clamped -25..+55 deg (default +12), FOV 65, a slight lead (0.1 s of velocity), one
  spring-arm ray per physics frame, never below the terrain height + 0.35 m, look from touch / right mouse drag /
  right stick with an auto-recentre after 1.5 s of driving; `cam_xf` / `cam_pivot` computed headless too; a
  `-- --cam` user arg creates the Camera3D headless (tools/check_camera.gd).
- main.gd: `add_child(HUD.new(self))` replaces the square touch buttons and the Stick class, `hud_prompt = extra`
  feeds the HUD, the legacy `hud` Label stays as data (hidden).

```diff
--- a/game/player/player.gd
+++ b/game/player/player.gd
@@ -42,6 +42,17 @@
 const WHEEL_R = {"wheel_front": 0.34, "wheel_rear": 0.34, "wheel_L": 0.30, "wheel_R": 0.30}  # radius m (Codex)
 const GRAVITY = 9.8
 const SEAT_HIP = 0.58       # rider sit clip: pelvis above the rider root (Codex, as the plane seat)
+# Third-person rider camera (all tiers): pivot at hip height + 1.4 m, orbit distance by mode, pitch -25..+55 deg
+# (default +12, looking slightly down), FOV 65, a slight lead in the move direction, one spring-arm ray per physics
+# frame (terrain, buildings), never under the ground. Look: touch drag (ui/touch_controls.gd), right mouse drag, right stick.
+const TOUCH = preload("res://ui/touch_controls.gd")
+const CAM_HIP := 0.95
+const CAM_LIFT := 1.4
+const CAM_DIST := {"walk": 4.5, "jetpack": 4.5, "skates": 4.5, "bike": 6.0, "ebike": 6.0, "trishaw": 6.0, "plane": 9.0}
+const CAM_PITCH_MIN := -25.0
+const CAM_PITCH_MAX := 55.0
+const CAM_PITCH0 := 12.0
+const CAM_FOV := 65.0
 static var _trishaw_seat = null
 
 # Codex trishaw.glb `seat` empty (0111): passenger pelvis centred over the cushion, trishaw-local metres.
@@ -73,6 +84,18 @@
 var throttle := 0.0         # synced: pedal vs coast
 var allowed: Array = ["walk"]  # set by main from the save; debug builds may cycle everything
 var cam: Camera3D
+var cam_xf := Transform3D()           # the camera pose, computed even headless (tools/check_camera.gd)
+var cam_pivot := Vector3.ZERO
+var cam_yaw := 0.0                    # look offset from the rider's heading, rad
+var cam_pitch := deg_to_rad(CAM_PITCH0)
+var cam_fov := CAM_FOV
+var _cam_heading := 0.0
+var _cam_dist := 4.5
+var _cam_arm := 4.5
+var _cam_fresh := true
+var _look_idle := 0.0
+var _mouse_look := Vector2.ZERO
+var _terrain: Node
 var visual: Node3D
 var rider_anim: AnimationPlayer
 var rider_skel: Skeleton3D
@@ -117,11 +140,16 @@
 	_build_visual()
 	if is_multiplayer_authority() or multiplayer.is_server():
 		add_to_group("collide_focus")  # world streams tile colliders around these
-	if is_multiplayer_authority() and not DisplayServer.get_name() == "headless":
+	if is_multiplayer_authority() and (not DisplayServer.get_name() == "headless" or "--cam" in OS.get_cmdline_user_args()):
 		cam = Camera3D.new()
 		cam.top_level = true
 		cam.far = 3000
+		cam.fov = CAM_FOV
 		add_child(cam)
+		# The cause of the "glued to the feet" view: world/terrain.gd adds a non-current proxy Camera3D (Terrain3D
+		# collision streaming) that sits AT the rider's feet, and it was the first camera in the tree. This camera
+		# was never made current, so once the title camera went away the viewport fell back to the proxy.
+		cam.make_current()
 
 func _build_visual():
 	if visual:
@@ -258,13 +286,70 @@
 	move_and_slide()
 	if is_on_floor() and velocity.y < 0:
 		velocity.y = 0
-	_follow_cam(dt, Vector3(0, 3.0, 7.0))
+	_follow_cam(dt)
 
-func _follow_cam(dt: float, off: Vector3):
+func _unhandled_input(e: InputEvent):
+	if not is_multiplayer_authority():
+		return
+	# right mouse drag looks around (desktop); touch drags come through TOUCH.look, so emulated mouse motion is ignored
+	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_RIGHT) and e.device != InputEvent.DEVICE_ID_EMULATION:
+		_mouse_look += e.relative
+
+# `off` (legacy callers: glide, swim) only sets the orbit distance; the rig is the same everywhere.
+func _follow_cam(dt: float, off := Vector3.ZERO):
+	var dist: float = CAM_DIST.get(mode, 4.5) if off == Vector3.ZERO else clampf(off.length() * 0.75, 3.5, 12.0)
+	var look := TOUCH.take_look() * Vector2(0.0055, 0.0045) + _mouse_look * Vector2(0.005, 0.004)
+	_mouse_look = Vector2.ZERO
+	if mode != "plane":  # the plane's pitch uses the right stick
+		look += Vector2(Input.get_axis("look_left", "look_right") * 2.4, Input.get_axis("look_up", "look_down") * 1.6) * dt
+	if look != Vector2.ZERO:
+		_look_idle = 0.0
+		cam_yaw = wrapf(cam_yaw - look.x, -PI, PI)
+		cam_pitch = clampf(cam_pitch + look.y, deg_to_rad(CAM_PITCH_MIN), deg_to_rad(CAM_PITCH_MAX))
+	else:
+		_look_idle += dt
+		if _look_idle > 1.5 and absf(speed) > 1.0:  # recentre behind the rider once moving again
+			var r := clampf(dt * 1.6, 0.0, 1.0)
+			cam_yaw = lerp_angle(cam_yaw, 0.0, r)
+			cam_pitch = lerpf(cam_pitch, deg_to_rad(CAM_PITCH0), r)
+	var hv := Vector3(velocity.x, 0.0, velocity.z)
+	var want_pivot := global_position + Vector3.UP * (CAM_HIP + CAM_LIFT) + hv.limit_length(12.0) * 0.1
+	if mode == "plane":
+		want_pivot = global_position + Vector3.UP * 2.2
+	var k := clampf(dt * 10.0, 0.0, 1.0)
+	if _cam_fresh:
+		cam_pivot = want_pivot
+		_cam_heading = rotation.y + cam_yaw
+		_cam_dist = dist
+		_cam_arm = dist
+		_cam_fresh = false
+	cam_pivot = cam_pivot.lerp(want_pivot, k)
+	_cam_heading = lerp_angle(_cam_heading, rotation.y + cam_yaw, clampf(dt * 6.0, 0.0, 1.0))
+	_cam_dist = lerpf(_cam_dist, dist, clampf(dt * 3.0, 0.0, 1.0))
+	var dir := Basis(Vector3.UP, _cam_heading) * Vector3(0.0, sin(cam_pitch), cos(cam_pitch))
+	# spring arm: one ray pivot -> camera; stop 0.3 m short of what it hits; snap in, ease back out
+	var arm := _cam_dist
+	if is_inside_tree():
+		var q := PhysicsRayQueryParameters3D.create(cam_pivot, cam_pivot + dir * (_cam_dist + 0.3))
+		q.exclude = [get_rid()]
+		var hit := get_world_3d().direct_space_state.intersect_ray(q)
+		if hit:
+			arm = maxf(0.5, cam_pivot.distance_to(hit.position) - 0.3)
+	_cam_arm = arm if arm < _cam_arm else lerpf(_cam_arm, arm, clampf(dt * 4.0, 0.0, 1.0))
+	var at := cam_pivot + dir * _cam_arm
+	if _terrain == null and get_parent() and get_parent().get_parent():
+		var w := get_parent().get_parent().get_node_or_null("World")
+		_terrain = w.get("terrain") if w else null
+	if _terrain and _terrain.has_method("height"):  # streamed terrain colliders can lag: never under the surface
+		at.y = maxf(at.y, _terrain.height(at.x, at.z) + 0.35)
+	if (cam_pivot - at).length() > 0.01:
+		cam_xf = Transform3D(Basis.looking_at(cam_pivot - at, Vector3.UP), at)
 	if cam:
-		var want := global_position + Basis(Vector3.UP, rotation.y) * off
-		cam.global_position = cam.global_position.lerp(want, clampf(dt * 5.0, 0, 1))
-		cam.look_at(global_position + Vector3.UP * 1.2)
+		cam.global_transform = cam_xf
+		cam.fov = cam_fov
+		var vc := get_viewport().get_camera_3d()
+		if vc == null or (vc != cam and vc.get_parent() and vc.get_parent().has_method("height")):
+			cam.make_current()  # never render through the terrain's streaming proxy
 
 # Arcade flight. Throttle W/S (RT/LT), pitch Up/Down arrows (right stick), roll A/D (left stick),
 # yaw Q/E (LB/RB), gear G (B). Bank turns the plane; on the ground it taxis with roll/pitch held level.
@@ -310,7 +395,7 @@
 		airborne = true
 	if is_on_floor():
 		floor_y = global_position.y
-	_follow_cam(dt, Vector3(0, 6.0, 18.0))
+	_follow_cam(dt)
 
 var floor_y := 0.0  # plane: height of the last ground contact, for the "airborne" test
 
--- a/game/main.gd
+++ b/game/main.gd
@@ -31,6 +31,7 @@
 const MAP = preload("res://ui/map_screen.gd")
 const CONTENT = preload("res://content/content.gd")
 const MENUS = preload("res://ui/menus.gd")
+const HUD = preload("res://ui/hud.gd")    # themed HUD + touch controls (it reads save / msg / hud_prompt)
 const STARTER_BUCKS = 20  # new game: enough for a first coffee
 const PLANE_RADIUS = 8.0  # F within this of a parked plane gets in
 
@@ -65,6 +66,7 @@
 var shop: VBoxContainer
 var menu: Control
 var msg := ""
+var hud_prompt := ""                    # this frame's prompt / status lines for ui/hud.gd (the `hud` Label is data only)
 var env: Node3D                         # world/env.gd (sun + WorldEnvironment + quality)
 var map: Control                        # ui/map_screen.gd
 var planes: Array[Node3D] = []          # parked planes on the KGMU apron (client-side props)
@@ -902,37 +904,8 @@
 	arrow.color = Color("#DFA63D")
 	arrow.position = Vector2(640, 70)
 	ui.add_child(arrow)
-	if DisplayServer.is_touchscreen_available():
-		var ph := Button.new()
-		ph.text = "Use"
-		ph.custom_minimum_size = Vector2(120, 120)
-		ph.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
-		ph.position += Vector2(-300, -160)
-		ph.button_down.connect(func(): Input.action_press("use"))
-		ph.button_up.connect(func(): Input.action_release("use"))
-		ui.add_child(ph)
-		for t in [["Sprint", "sprint", Vector2(-300, -300)], ["Jump", "jump", Vector2(-160, -300)], ["Map", "map", Vector2(-160, -440)]]:
-			var tb := Button.new()
-			tb.text = t[0]
-			tb.custom_minimum_size = Vector2(120, 120)
-			tb.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
-			tb.position += t[2]
-			tb.button_down.connect(func(): Input.action_press(t[1]))
-			tb.button_up.connect(func(): Input.action_release(t[1]))
-			ui.add_child(tb)
-		var stick := Stick.new()
-		stick.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
-		stick.position += Vector2(40, -260)
-		stick.size = Vector2(220, 220)
-		ui.add_child(stick)
-		var mode := Button.new()
-		mode.text = "Mode"
-		mode.custom_minimum_size = Vector2(120, 120)
-		mode.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
-		mode.position += Vector2(-160, -160)
-		mode.button_down.connect(func(): Input.action_press("cycle_mode"))
-		mode.button_up.connect(func(): Input.action_release("cycle_mode"))
-		ui.add_child(mode)
+	hud.visible = false  # ui/hud.gd draws the HUD (and the touch controls on phones)
+	add_child(HUD.new(self))
 
 func _process(_dt: float):
 	if check and not dedicated and me() and multiplayer.get_peers().size() + 1 == 2 and "bucks" in save and msg != "":
@@ -1001,6 +974,7 @@
 			bl.m.queue_free()
 			bl.ring.queue_free()
 			balls.erase(bl)
+	hud_prompt = extra
 	hud.text = "Rabbit Bucks: %d   Mode: %s\n%s%s" % [save.bucks, p.mode if p else "-", msg, extra]
 	if ride_npc:  # aboard: pelvis on the trishaw `seat` (female sit hip 0.5452 m), else waiting on the trail
 		var rp: Node = players.get_node_or_null(str(ride_host)) if ride_host else null  # any peer's trishaw, not just mine
@@ -1025,20 +999,3 @@
 				break
 	for b in shop.get_children():
 		b.disabled = b.name in save.owned or (b.name == "ebike" and "bike" not in save.owned)
-
-# On-screen joystick feeding the same input actions as keyboard/gamepad.
-# ponytail: one touch at a time (emulated mouse); switch to InputEventScreenTouch indices for multitouch.
-class Stick extends Control:
-	var knob := Vector2.ZERO
-	func _gui_input(e):
-		if e is InputEventMouseButton and not e.pressed:
-			knob = Vector2.ZERO
-		elif e is InputEventMouseButton or (e is InputEventMouseMotion and e.button_mask):
-			knob = ((e.position - size / 2) / (size.x / 2)).limit_length(1.0)
-		for a in [["move_right", knob.x], ["move_left", -knob.x], ["move_back", knob.y], ["move_forward", -knob.y]]:
-			if a[1] > 0.1: Input.action_press(a[0], a[1])
-			else: Input.action_release(a[0])
-		queue_redraw()
-	func _draw():
-		draw_circle(size / 2, size.x / 2, Color(1, 1, 1, 0.2))
-		draw_circle(size / 2 + knob * size.x / 2, size.x / 6, Color(1, 1, 1, 0.6))
```

## Checks

- tools/check_map.gd: PASS (tap -> pin -> Fast travel, search, bands, overlap 0%, cluster tap, pinch / drag,
  kiosk, you are here, travel refused in a time trial).
- tools/check_ui.gd: PASS (the loading assertion now checks the status line, >= 2 distinct one-line facts that
  fit 1100 px, and the first fact up from frame one).
- tools/check_first_five.gd: every step ok except `spawn`, whose "loading tip seen" looked for "Loading
  Greenville" inside the Tip label; that text is now its own status line, so the assertion (line 145) checks for
  the fact line + the status line. Re-run pending after the hand-off edits.
- tools/check_camera.gd (new, `-- --cam`): current camera is the rider's, stick up -> forward velocity, stick
  down -> backward, camera > 1.2 m above ground after 2 s driving, 4.5 m / 6 m distances, pitch clamp, recentre,
  spring arm against a wall. Needs the player.gd edit; its check_all.sh line goes in with it.

## Stills (Mac Mini, Mobile renderer, 1280x720 fullscreen)

build/renders_mobile_ux/r1 (first pass) and r2 (after fixes):
- hud_touch: the HUD with touch controls forced on, the rider walking away from the camera after 2 s of stick up.
- hud_prompt: at the Unity Park trailhead kiosk: prompt pill with the fingertip glyph, toast, card, compass.
- hud_map_wide / mid / close: the three label bands (wide: 6 top landmarks + 14 neighbourhoods; mid: 64 labels,
  16 pills; close: kiosks / BCycle, street level adds restaurants and stops).
- loading_mid_25 / 54 / 75: captured during the blocking build: fact 1, then the cross-fade.

## Left

- Apply the player.gd / main.gd edits once released, add `run camera g --fixed-fps 60 -s ../tools/check_camera.gd
  -- --cam` to tools/check_all.sh, append the HUD assertions to check_ui, re-run check_map / check_ui /
  check_first_five / check_camera, and render the camera + HUD stills on Forward+ and Mobile.
- Foreign HUD text (below) and explore's "Now entering ..." card overlap the HUD's place banner / prompt pill.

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
