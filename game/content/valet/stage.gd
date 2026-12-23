extends RefCounted
# How she sees the stand. While a day runs the picture stays on the river side and looks over her shoulder, so that Mary,
# the wheel stands and whoever is arriving are in it together. Her thumb on the right stick always wins, and people who
# steer their view themselves (first person, separate camera, "Walk where I point" switched off) keep it.
# Also here: where in the picture there is room for words, and Mary, who is at work too: beside the counter, out of the
# way of the bikes, with her own bike parked behind the sign. She turns to whoever comes, waves them in and waves them off.
# She says nothing of her own (she is a real person), and her name tag is put away, because it would hang over the ribbons.
const SITE = preload("res://content/valet/site.gd")
const BIKE = preload("res://content/valet/bicycle.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const OPEN := Rect2(.012, .02, .976, .84)
const PITCH := .31           # rad, looking down
const DIST := 7.2            # m behind her; the player's own camera pulls back to its 4.5, so it settles near 6.5
const NEAR_M := 8.5
const FAR_M := 12.0
const COUNTER := Vector2(-1.72, -1.75)       # along, toward: where Mary stands during the day
const HER_BIKE := Vector2(-.80, -3.62)
const WORK_LIGHT := .42      # her work lights at the golden hour, next to 1 by day
var desk: Node3D             # mission.gd
var room := OPEN
var _lean := 0.0             # the view turns a little to whoever is coming
var _mary: Node3D
var _her_bike: Node3D
var _home := Transform3D()
var _axis := Vector3.ZERO     # which way she is spoken to at home (content.gd)
var _lights: Array = []      # [light, energy]
var _dimmed := 0.0
var _pose := Vector3.INF     # everybody looks here: the picture is being taken
var _watch: Node3D           # who Mary is looking at
var _waved := {}
var _wave := 0.0
var _t := 0.0

func setup(mission: Node3D):
	desk = mission

# After the riders' own physics step.
func tick(dt: float):
	var to := 0.0
	for g in desk.guests.values():
		if g.at == g.At.RIDING: to = 1.0
		elif g.at == g.At.COMING: to = -1.0
	_lean = lerpf(_lean, to, 1.0 - exp(-1.2 * dt))
	_mary_works(dt)
	for q in desk.riders():
		if q.get("cam") is Camera3D and _follows(q): _ease(q, dt)

func _follows(q: Node3D) -> bool:
	return str(q.mode) == "walk" and not q.parked and q._points() and not FEEL.separate_camera()

func _heading(q: Node3D) -> float:
	var at: Vector2 = desk.site.local(q.global_position)
	return desk.heading(-SITE.STAND.TOWARD * 6.0 + SITE.STAND.ALONG * (clampf(-at.x * .42, -2.4, 2.4) + _lean * 1.9))

func _ease(q: Node3D, dt: float):
	var near := 1.0 - smoothstep(NEAR_M, FAR_M, desk.gap(q))
	var calm: float = smoothstep(1.4, 3.4, q._look_idle) * near
	if near > 0.0:
		q._cam_dist = lerpf(q._cam_dist, DIST, near * (1.0 - exp(-10.0 * dt)))
		q._led_t = .25   # the view does not come round behind her meanwhile (player/player.gd)
	if calm <= 0.0: return
	var ease_ := calm * (1.0 - exp(-1.7 * dt))
	q.cam_yaw = wrapf(q.cam_yaw + wrapf(_heading(q) - q.rotation.y - q.cam_yaw, -PI, PI) * ease_, -PI, PI)
	q.cam_pitch = lerpf(q.cam_pitch, PITCH, ease_)

# The first picture of the day, set while the screen is dark.
func set_up():
	for q in desk.riders():
		q._look_idle = 9.0
		if q.get("cam") is Camera3D and _follows(q):
			q.cam_yaw = wrapf(_heading(q) - q.rotation.y, -PI, PI)
			q.cam_pitch = PITCH

# --- words and signs -------------------------------------------------------------------------------------------------
# Where a balloon may stand: under the mission sign, left of the map, above the prompt (ui/ui_layout.gd knows them all).
# A few times a second.
func look_for_room():
	var size := desk.get_viewport().get_visible_rect().size
	var top := OPEN.position.y
	var right := OPEN.end.x
	var bottom := OPEN.end.y
	for e in LAYOUT.entries:
		if not is_instance_valid(e.c) or not LAYOUT.showing(e.c) or LAYOUT.held(e.c): continue
		var sheet: Rect2 = e.c.get_global_rect()
		match e.region:
			"tc": top = maxf(top, sheet.end.y / size.y + .012)
			"tr": right = minf(right, maxf(.66, sheet.position.x / size.x - .008))
			"bc": bottom = minf(bottom, maxf(.6, sheet.position.y / size.y - .012))
	room = Rect2(OPEN.position.x, minf(top, .4), right - OPEN.position.x, bottom - minf(top, .4))

# --- Mary --------------------------------------------------------------------------------------------------------------
# The mark is the one the river ride puts on her (interact/river_ride.gd): somebody directs her, so nobody else moves
# her, greets with her words or offers a talk while the hands are full. She is moved while the screen is dark, or while
# the player is still far off.
func call_mary():
	if is_instance_valid(_mary): return
	_mary = desk.content.npcs.get(desk.MARY)
	if not is_instance_valid(_mary): return
	_mary.set_meta("on_river_ride", true)
	var tag := _mary.get_node_or_null("NameTag")
	if tag: tag.hide()
	_home = _mary.global_transform
	_axis = _mary.get_meta("greeting_axis", -_home.basis.z)
	_hold_lights()
	_mary.global_position = desk.site.point(desk.site.at(COUNTER))
	_mary.rotation.y = desk.heading(SITE.STAND.TOWARD)
	_mary.reset_physics_interpolation()
	for prop in _mary.find_children("prop_bike", "MeshInstance3D", true, false): prop.hide()
	if is_instance_valid(_her_bike): return      # the town has called its people anew in the middle of the day: a new Mary, the same bike
	_her_bike = BIKE.new()
	desk.add_child(_her_bike)
	_her_bike.build("mary", {"paint": "2f8567", "front": "peaches"})
	_her_bike.place(desk.site.at(HER_BIKE), desk.heading(SITE.STAND.ALONG), desk.site)
	_her_bike.tilt.rotation.z = -BIKE.STAND_LEAN
	_her_bike.reset_physics_interpolation()

func _mary_works(dt: float):
	if not is_instance_valid(_mary): return
	_wave = maxf(0.0, _wave - dt)
	_t -= dt
	if _t <= 0.0:
		_t = .3
		_watch = desk.nearest_rider(_mary.global_position)
		for g in desk.guests.values():
			if not is_instance_valid(g.who) or not g.who.visible or g.who.global_position.distance_squared_to(_mary.global_position) > 200.0: continue
			if g.at in [g.At.RIDING, g.At.GETTING_OFF, g.At.WAVING, g.At.COMING, g.At.HOME]:
				_watch = g.who
				if not _waved.has([g, g.at]) and g.at in [g.At.RIDING, g.At.WAVING, g.At.HOME]:
					_waved[[g, g.at]] = true
					_wave = 2.4
		desk.content._clip(_mary, "wave" if _wave > 0.0 else "idle")
	if not is_instance_valid(_watch) and not _pose.is_finite(): return
	var to := (_pose if _pose.is_finite() else _watch.global_position) - _mary.global_position
	if Vector2(to.x, to.z).length() > .4: _mary.rotation.y = lerp_angle(_mary.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-3.0 * dt))

# For the picture: whoever is near the rack turns to the lens, and then they wave. INF ends it.
func pose(lens: Vector3, dt := 0.0, waving := false):
	if not lens.is_finite() and not _pose.is_finite(): return
	_pose = lens
	if waving: _wave = maxf(_wave, .5)
	for q in desk.riders():
		if str(q.mode) != "walk" or desk.gap(q) > 9.0: continue
		if not lens.is_finite():
			if q.hold_clip == "wave": q.hold_clip = ""
			continue
		var to: Vector3 = lens - q.global_position
		q._face(lerp_angle(q.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-4.0 * dt)))
		if waving and q.hold_clip == "" and q.rider_anim and q.rider_anim.has_animation("wave"): q.hold_clip = "wave"

# Her two work lights hang on her: they stay where they are when she moves, and step back when the evening has its own.
func _hold_lights():
	_lights.clear()
	var rig := _mary.get_node_or_null("BridgeWorkLights") as Node3D
	if rig == null: return
	rig.top_level = true
	rig.global_transform = _home
	for l in rig.get_children(): _lights.append([l, l.light_energy])
	dim(_dimmed)

func dim(amount: float):
	_dimmed = amount
	for l in _lights: if is_instance_valid(l[0]): l[0].light_energy = float(l[1]) * lerpf(1.0, WORK_LIGHT, amount)

# The day is over: she can be talked to where she is.
func let_go():
	pose(Vector3.INF)
	if is_instance_valid(_mary):
		_mary.remove_meta("on_river_ride")
		_mary.set_meta("greeting_axis", Vector3(SITE.STAND.TOWARD.x, 0, SITE.STAND.TOWARD.y))
		var tag := _mary.get_node_or_null("NameTag")
		if tag: tag.show()
	_watch = null
	_waved.clear()
	_lean = 0.0

# And back to where she always stands, once nobody is near enough to see it.
func put_back():
	let_go()
	if is_instance_valid(_mary) and is_instance_valid(_her_bike):
		_mary.global_transform = _home
		_mary.set_meta("greeting_axis", _axis)
		for prop in _mary.find_children("prop_bike", "MeshInstance3D", true, false): prop.show()
		var rig := _mary.get_node_or_null("BridgeWorkLights") as Node3D
		if rig:
			rig.top_level = false
			rig.transform = Transform3D.IDENTITY
	if is_instance_valid(_her_bike): _her_bike.queue_free()
	_her_bike = null
	_mary = null
