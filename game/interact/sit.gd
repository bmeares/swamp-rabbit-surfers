# Sit and watch. F on a bench, picnic table, park or porch swing, a landmark `seat*` empty, the Cafe patio or in a
# hammock (content.gd seats the rider and sets seat_kind): the camera eases to a low, wide view over the rider's
# shoulder toward what they face (a hammock looks up past the canopy); after 3 s without input the day runs at 60x
# (the sun, shadows, sky, lamps and windows follow env.gd; env is frozen and advanced here, calendar day included),
# ambience and music duck 5 dB, and a small small-caps caption sits bottom right: "SITTING AT FALLS PARK, 6:42 PM".
# Any key, button or stick push stands the rider up (content.stand_up) and hands the clock back as it was.
# F stands up through content.gd; Esc pauses and P opens photo mode without getting up (the watch ends).
extends Node

const Feel = preload("res://player/feel_prefs.gd")
const Ink = preload("res://ui/palette.gd")
const PATIO = preload("res://world/coffee_patio.gd")
const IDLE_S := 3.0
const RATE := 60.0
const DUCK_DB := -5.0
const GRACE_S := 0.6          # the F that sat you down, a stick still settling
const BLEND_S := 1.6
const FOV := 64.0
# B (ui_cancel / gear) stands up on a pad. The menu buttons (LB map, RB photo, quest log, taxi, route) do NOT: LB opens
# the map without getting the rider off the bench.
const STAND := ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "cycle_mode", "interact",
	"ui_cancel", "gear", "jet_down", "throttle_up", "throttle_down", "pitch_up", "pitch_down"]

var ex: Node
var seated := false
var watching := false
var idle := 0.0
var cam: Camera3D
var caption: Label
var stands := 0               # stood up by input (checks)
var watched_h := 0.0          # game hours run at 60x this sit
var rate := 1.0               # the clock multiple while watching
var _grace := 0.0
var _blend := 0.0
var _from := Transform3D()
var _was_frozen := false
var _duck := 0.0
var _last_real := 0
var _kind := ""
var _pose := preload("res://player/seated_pose.gd").new()
var _porch: Node
var _swings: Node
var _open_side := 1.0         # -1, 1: the side of the hammock she is seen from
var _wall := 0.0              # -1, 1: a wall stands behind this bench, the camera is on this side in front of it

func _ready():
	caption = Label.new()
	caption.name = "SitCaption"
	caption.theme = ex.theme
	caption.add_theme_font_override("font",preload("res://ui/ui_fonts.gd").bold())
	caption.add_theme_font_size_override("font_size",17)
	caption.add_theme_color_override("font_color",Ink.GOLD)
	var plaque := StyleBoxFlat.new()
	plaque.bg_color = Color(Ink.WALNUT,.94)
	plaque.set_corner_radius_all(15)
	plaque.set_border_width_all(2)
	plaque.border_color = Ink.EDGE
	plaque.content_margin_left = 16
	plaque.content_margin_right = 16
	plaque.content_margin_top = 7
	plaque.content_margin_bottom = 7
	caption.add_theme_stylebox_override("normal",plaque)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	caption.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	caption.offset_left = -28
	caption.offset_right = -28
	caption.offset_top = -64
	caption.offset_bottom = -26
	caption.modulate.a = 0.0
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ex.ui.add_child(caption)

func _process(dt):
	if preload("res://ui/input_guard.gd").competition_active(ex.main):
		if seated: _unsit(false)
		return
	if not ex.bind():
		return
	var p: Node3D = ex.rider()
	var c: Node = ex.main.content
	# Photo mode releases the sit camera while the rider is still on the seat.
	_pose.sync(p,ex.main)
	var now: bool = p != null and c != null and p.parked and c.get("seat_kind") != "" and not ex.photo.active
	if now and not seated:
		_sit()
	elif not now and seated:
		_unsit(ex.photo.active)
	if not seated:
		_duck_to(0.0, dt)
		caption.modulate.a = move_toward(caption.modulate.a, 0.0, dt * 2.0)
		return
	_grace -= dt
	if _grace <= 0.0 and _polled_input():
		stand_up()
		return
	idle += dt
	if is_instance_valid(_swings):
		_swings.swing(p,ex.main.content.park_swing,0. if Feel.reduce_motion() else idle)
	if is_instance_valid(_porch):
		_porch.rock(p,ex.main.content.porch_rocker,0. if Feel.reduce_motion() else idle)
	if not watching and idle >= IDLE_S and _kind != "hammock":
		_watch(true)
	if watching:
		_run_clock(dt)
	_duck_to(DUCK_DB if watching else 0.0, dt)
	_blend = minf(_blend + dt / BLEND_S, 1.0)
	var u := _blend * _blend * (3.0 - 2.0 * _blend)
	var want := _view(p)
	cam.global_transform = _from.interpolate_with(want, u)
	var seat: String = ex.main.content.seat_name
	var where := seat
	if _kind not in ["bench","porch","swing"] or where in ["","bench"]: where = ex.place_name(p.global_position)
	# Near a statue is not at it: its name is for the seat beside the bronze.
	caption.text = ("%s %s, %s" % ["Resting" if _kind == "hammock" else "Sitting", "downtown" if where.ends_with(" statue") else "at " + where, ex.clock_text(ex.main.env.hour)]).to_upper()
	if _kind=="swing": caption.text = where + "  ·  " + ex.clock_text(ex.main.env.hour)
	if seat == "Joel Roberts Poinsett statue": caption.text = "Beside Poinsett  ·  "+ex.clock_text(ex.main.env.hour)
	if seat == "Charles Townes statue": caption.text = "Beside Charles Townes  ·  "+ex.clock_text(ex.main.env.hour)
	if where == PATIO.NAME: caption.text = "Swamp Rabbit Cafe  ·  "+ex.clock_text(ex.main.env.hour)
	if where == "Court Square": caption.text = "Court Square  ·  "+ex.clock_text(ex.main.env.hour)
	if _kind == "porch": caption.text = "On your porch  ·  "+ex.clock_text(ex.main.env.hour)
	caption.modulate.a = move_toward(caption.modulate.a, 1.0, dt * 1.5)

func _input(e: InputEvent):
	if not seated or _grace > 0.0 or preload("res://ui/input_guard.gd").competition_active(ex.main):
		return
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) \
		or (e is InputEventMouseButton and e.pressed) or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.6)
	if not press:
		return
	if e is InputEventKey or e is InputEventJoypadButton:  # only the stand-up actions; map, photo, quest log keep you seated
		var ok := false
		for a in STAND:
			if InputMap.has_action(a) and e.is_action(a):
				ok = true
				break
		if not ok:
			return
	if e.is_action("use"):
		return  # content.gd stands up on F (main.gd routes it there)
	if e.is_action("pause") or e.is_action("photo"):
		_watch(false)  # the pause menu / photo mode over the seat; still sitting
		idle = 0.0
		return
	stand_up()

# Checks drive input with Input.action_press (no InputEvent): the same actions, polled.
func _polled_input() -> bool:
	for a in STAND:
		if InputMap.has_action(a) and Input.is_action_just_pressed(a):
			return true
	return false

func stand_up():
	var p: Node3D = ex.rider()
	var c: Node = ex.main.content
	if p and c:
		c.stand_up(p)
	stands += 1
	_unsit(false)

func _sit():
	var p: Node3D = ex.rider()
	seated = true
	watching = false
	idle = 0.0
	watched_h = 0.0
	_grace = GRACE_S
	_blend = 0.0
	_kind = ex.main.content.seat_kind
	_porch = ex.main.get_node_or_null("Home") if _kind == "porch" else null
	_swings = ex.main.content._meeting_places.logan if _kind=="swing" else null
	_wall = 0.0
	if _kind == "hammock": _open_side = _hammock_side(p)
	if _kind == "bench" and not _clear(p, _view(p).origin): _wall = 1.0 if _clear(p, _along(p, 1.0).origin) else -1.0
	var from := get_viewport().get_camera_3d()
	_from = from.global_transform if from else _view(p).translated(Vector3.UP * 2.0)
	cam = Camera3D.new()
	cam.name = "SitCam"
	cam.far = 4000.0
	cam.fov = FOV
	if _kind == "bench" and ex.main.content.seat_name == PATIO.NAME:
		# A long sweep from the trail cuts through the sign and posts.
		_from = _view(p)
		cam.fov = 53.
		if not Feel.reduce_motion(): _from = _from.translated_local(Vector3(.04,.097,.248))
	ex.main.add_child(cam)
	cam.global_transform = _from
	cam.make_current()
	_last_real = Time.get_ticks_usec()

func _unsit(keep_view: bool):
	if not keep_view: _pose.clear()
	_watch(false)
	seated = false
	var p: Node3D = ex.rider()
	if cam and is_instance_valid(cam):
		if not keep_view and p and p.cam:
			p.cam.global_transform = cam.global_transform  # the follow camera eases on from here
			p.cam.make_current()
		cam.queue_free()
	cam = null

# The watch: env frozen here and advanced at 60x of its own pace (env.secs_per_hour per band), or handed back.
func _watch(on: bool):
	if on == watching:
		return
	var e: Node3D = ex.main.env
	watching = on
	if on:
		_was_frozen = e.frozen
		e.frozen = true
		rate = RATE
	else:
		e.frozen = _was_frozen
		rate = 1.0

func _run_clock(dt: float):
	var e: Node3D = ex.main.env
	var dh: float = dt * RATE / e.secs_per_hour(e.hour)
	var q := int(e.hour * 4)
	var h: float = e.hour + dh
	if h >= 24.0:
		e.day += 1
	e.hour = fposmod(h, 24.0)
	e._update()
	watched_h += dh
	if int(e.hour * 4) != q:
		e.changed.emit()  # quarter-hourly, like env.gd: NPC slots, season tint

# The side of a hammock without its sign, a trunk or a wall: past the end of it a post stood in front of the lens.
func _hammock_side(p: Node3D) -> float:
	var side := (-p.global_basis.z).cross(Vector3.UP)
	for q: Array in ex.main.content.access.hammocks.values():
		var to := Vector3(q[0], p.global_position.y, q[1]) - p.global_position
		if to.length() < 6.0 and absf(to.dot(side)) > 1.0: return -1.0 if to.dot(side) > 0.0 else 1.0
	return 1.0 if _clear(p, p.global_position + Vector3.UP * 1.45 + side * 3.3) else -1.0

# Low and wide over the shoulder: 1 m up, 2.6 m behind, 1.1 m to the side, looking 30 m out and a little up; in a
# hammock, from beside it.
func _clear(p: Node3D, at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 1.1, at, 1, [p.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# On a bench against a shop front: from beside her, along the street, so that the sky and the lamps have their share.
func _along(p: Node3D, beside: float) -> Transform3D:
	var fwd := -p.global_basis.z
	var side := fwd.cross(Vector3.UP) * beside
	var at := p.global_position + Vector3.UP * 1.3 + fwd * 1.7 + side * 2.3
	return Transform3D(Basis.looking_at(Vector3.UP * .07 - side - fwd * .20), at)

func _view(p: Node3D) -> Transform3D:
	if is_instance_valid(_swings): return _swings.view(ex.main.content.park_swing)
	if is_instance_valid(_porch): return _porch.porch_view(ex.main.content.porch_rocker)
	if _wall != 0.0: return _along(p, _wall)
	var fwd := -p.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var at: Vector3 = p.global_position + Vector3.UP * 1.0 - fwd * 2.6 + side * 1.1
	var look: Vector3 = p.global_position + fwd * 30.0 + Vector3.UP * 4.0
	if _kind == "bench" and ex.main.content.seat_name in ["ONE City Plaza","Hughes Main Library","Unity Park","The Commons","Ella Mae Logan Park"]:
		# Stay inside the bay between canopy posts. See both the sitter
		# and the tabletop while the sun and the street move behind them.
		at = p.global_position + Vector3.UP*1.552 + fwd*1.972 + side*1.895
		look = p.global_position + fwd*.485 + Vector3.UP*1.096
	if _kind == "bench" and ex.main.content.seat_name == PATIO.NAME:
		return ex.main.content.patio.view(p.global_position)
	if _kind == "bench" and ex.main.content.seat_name == "Court Square":
		at = p.global_position + Vector3.UP*1.53 + fwd*1.265 + side*1.61
		look = p.global_position + fwd*.393 + Vector3.UP*.972
	if _kind == "bench" and ex.main.content.seat_name == "Joel Roberts Poinsett statue":
		# Frame both people and the bronze plaque in front of the courthouse.
		look = p.global_position + side*.468 + Vector3.UP*.898
		at = look + Vector3.UP*.343 + fwd*2.41 - side*.481
	if _kind == "bench" and ex.main.content.seat_name == "Charles Townes statue":   # the free place is on his right
		look = p.global_position - side*.26 + Vector3.UP*.90
		at = look + Vector3.UP*.30 + fwd*2.45 + side*.62
	if _kind == "hammock":
		at = p.global_position + Vector3.UP * 1.45 + fwd * 0.7 + side * 3.3 * _open_side
		look = p.global_position + Vector3.UP * 1.0 - fwd * 0.25
	at.y = maxf(at.y, ex.world.terrain.height(at.x, at.z) + 0.5)
	return Transform3D(Basis.looking_at(look - at, Vector3.UP), at)

func _duck_to(target: float, dt: float):
	var n := move_toward(_duck, target, 6.0 * dt)
	if n == _duck:
		return
	for bus in ["Ambience", "Music"]:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, AudioServer.get_bus_volume_db(i) + (n - _duck))
	_duck = n
