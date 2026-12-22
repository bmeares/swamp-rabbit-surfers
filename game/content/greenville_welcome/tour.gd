extends RefCounted
# THE TOUR (A Greenville Welcome, q_shannon_tour): one rule from the first stop to the trolley. The
# delegation follows you; lead them stop to stop along the gold line (rules.gd has the stops, the lines and
# every number). The delegates walk the line at their own adult pace a few metres behind you; the one group
# indicator shows how close they are. At a stop they gather and face the landmark, one of them says one line,
# another photographs it, and the stop's lore card is filed (content.advance at the end of each quest step).
# Main Street: stand on the photographer's spot and press Use once. Then Shannon's e-bike (the switch-wheels
# card) and the same gold line past City Hall's welcome bags to the delegation's trolley, and one star card.
# Phases: wait (the group stands at stop `at`, you are elsewhere), lead (on foot to stop at + 1), stop (the
# group's moment at a stop), press (the photo), mount (the e-bike), ride (on wheels to stop at + 1), card.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const FIRST_RIDE_PATH := "res://content/first_ride.gd"
const LINE_STEP_M := 1.0             # the gold line is sampled this often along the leg
const LINE_REFRESH_S := 1.5          # and laid again this often on the surfaces loaded round the rider
const SLOT_GAP := 1.6                # m between the rows of the walking group
const SLOT_SIDE := .85               # m either side of the line
const SLOT_V := RULES.CATCH_V * 1.15 # a delegate closing on their place in the moving group (b95: was GROUP_V x 1.25)
const LOST_M := 14.0                 # a delegate this far from their place (held up by the ground) steps back into it
const RACK := Vector3(0, 1.0, .78)   # the bags ride on the e-bike's rear rack
const BIKE_USE_M := 3.0
var mission: Node3D
var root: Node3D
var gw: Dictionary                   # qs.gw: {at, done, mounted, sum, time, seconds, bike}
var phase := ""
var group: Array = []
var leg_pts: Array = []
var leg_len := 0.0
var s_group := 0.0
var s_you := 0.0
var gap := 0.0
var line_node: MeshInstance3D
var uses := {}                       # stop index -> Use presses that did something there (the check: at most one)
var spot_ring: Node3D
var bike: Node3D
var bags_pile: Node3D
var bags_rack: Node3D
var trolley: Node3D
var _trolley := {}
var _hold := 0.0
var _phone: Node3D
var _capturing := false
var _line_ok := false
var _speaker_i := -1
var _line_t := 0.0

func setup(owner: Node3D):
	mission = owner
	root = Node3D.new(); root.name = "Tour"; mission.add_child(root)
	gw = mission.progress()
	var at := int(gw.at)
	var d: Node = mission.delegates()
	if d: group = d.direct(self, ground(_stop(at).xz), Vector3.FORWARD)
	for i in group.size(): group[i].global_position = footing(_gather_spot(at, i))
	_trolley = RULES.trolley_spot()
	if at > RULES.PHOTO or (at == RULES.PHOTO and bool(gw.done)): _wheels_props()
	if at >= RULES.LAST and bool(gw.done): _show_card()
	elif at == RULES.LAST - 1 and bool(gw.done): _start_ride(RULES.LAST)
	elif at == RULES.PHOTO and bool(gw.done): _start_mount()
	else: phase = "wait"

func teardown():
	if is_instance_valid(bags_rack): bags_rack.queue_free()
	var p := rider()
	if is_instance_valid(p): p.visible = true
	var d: Node = mission.delegates()
	if d and d.director == self: d.undirect()
	group = []
	if is_instance_valid(root): root.queue_free()
	root = null

func _stop(k: int) -> Dictionary:
	var s: Dictionary = RULES.STOPS[clampi(k, 0, RULES.LAST)]
	if k == RULES.LAST: s = s.duplicate(); s.xz = _trolley.get("xz", s.xz)
	return s

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	if root == null: return
	_line_t -= dt
	if is_instance_valid(line_node) and (not _line_ok or _line_t <= 0.0): _build_line()   # follows the colliders streaming in round the rider
	match phase:
		"wait": _wait(dt)
		"lead": _lead(dt)
		"stop": _stop_moment(dt)
		"press":
			_gathered(dt)
			_count(dt)
			_show_group(true)
		"mount": _mount_tick(dt)
		"ride": _ride(dt)
	if phase in ["mount", "ride", "card"] or (phase == "stop" and int(gw.at) > RULES.PHOTO): _queue_at_trolley(dt)
	if is_instance_valid(spot_ring): spot_ring.rotation.y += dt * .6

func _count(dt: float):
	gw.seconds = float(gw.get("seconds", 0.0)) + dt

func _wait(dt: float):
	var at := int(gw.at)
	_gathered(dt)
	mission.hud.show_group(false)
	if rider_xz().distance_to(_stop(at).xz) > RULES.MEET_M: return
	if bool(gw.done): _start_lead()
	else: _arrive(at)

# --- leading: the group walks the line behind you ------------------------------------------------
func _start_lead():
	var k := int(gw.at) + 1
	leg_pts = RULES.leg(k)
	leg_len = RULES.length(leg_pts)
	s_group = 0.0
	s_you = 0.0
	phase = "lead"
	_build_line()

func _lead(dt: float):
	var k := int(gw.at) + 1
	_count(dt)
	s_you = RULES.project(leg_pts, rider_xz())
	var stop_xz: Vector2 = _stop(k).xz
	var at_stop := rider_xz().distance_to(stop_xz) < RULES.ARRIVE_M
	var was := s_group
	s_group = RULES.group_step(s_group, s_you, leg_len, at_stop, dt)
	_walk_group(dt, (s_group - was) / maxf(dt, .001))
	gap = RULES.gap(s_you, s_group)
	RULES.tally(gw, RULES.closeness(gap), dt)
	_show_group(true)
	if at_stop and s_group >= leg_len - RULES.GROUP_ARRIVE_M: _arrive(k)

# b95: each delegate tracks their moving place at the group's own pace (plus a gentle pull for the distance off it),
# so they walk steadily with the group instead of dashing at SLOT_V and stopping (a jog-stop stutter).
func _walk_group(dt: float, pace := RULES.GROUP_V):
	var p := rider()
	for i in group.size():
		var a: Node3D = group[i]
		var back := float(i / 2) * SLOT_GAP
		var s := maxf(s_group - back, 0.0)
		var at := RULES.point_at(leg_pts, s)
		var dir := RULES.dir_at(leg_pts, s)
		var side := Vector2(-dir.y, dir.x) * (SLOT_SIDE if i % 2 == 0 else -SLOT_SIDE)
		var goal := at + side
		if Vector2(a.global_position.x, a.global_position.z).distance_to(goal) > LOST_M:   # held up on a kerb or a slope: rejoin the group
			a.global_position = footing(ground(goal))
		var off := Vector2(a.global_position.x, a.global_position.z).distance_to(goal)
		if walk(a, Vector3(goal.x, a.global_position.y, goal.y), clampf(pace + 2.0 * (off - .5), .6, SLOT_V), dt):
			var to: Vector3 = p.global_position if p.global_position.distance_to(a.global_position) < 12.0 else a.global_position + Vector3(dir.x, 0, dir.y)
			face(a, to, dt)

func _centre() -> Vector2:
	if group.is_empty(): return rider_xz()
	var c := Vector2.ZERO
	for a in group: c += Vector2(a.global_position.x, a.global_position.z)
	return c / group.size()

func _show_group(on: bool):
	var c := RULES.closeness(gap) if phase == "lead" else 1.0
	mission.hud.show_group(on, c, RULES.indicator_words(gap) if phase == "lead" else "With you")

# --- a stop: the group gathers, one line, the lore card ------------------------------------------------
func _arrive(k: int):
	var s := _stop(k)
	gw.at = k
	gw.done = not s.get("press", false)
	_clear_line()
	gap = 0.0
	mission.hud.say(_speaker(s), str(s.line), 4.5)
	if not s.get("press", false) and not s.get("wheels", false): _photograph_landmark(k)
	elif k == RULES.LAST and not group.is_empty(): _speaker_i = 1
	mission.sound("ui_confirm", null, -8.0)
	if s.get("press", false):
		phase = "press"
		_photo_props()
	else:
		phase = "stop"
		_hold = RULES.STOP_HOLD_S
	save_now()
	if int(s.get("step", -1)) >= 0 and k != RULES.LAST: mission.advance_step()   # files this stop's lore card

func _speaker(s: Dictionary) -> String:
	return "Shannon (on the phone)" if str(s.speaker) == "Shannon" else "Delegate"

func _stop_moment(dt: float):
	_count(dt)
	if int(gw.at) < RULES.PHOTO: _gathered(dt)
	_show_group(int(gw.at) < RULES.PHOTO)
	_hold -= dt
	if _hold > 0.0: return
	_put_phone_away()
	if int(gw.at) >= RULES.LAST: _show_card()
	else: _start_lead()

# One delegate photographs the landmark while another speaks (talk), the rest stand and look.
func _photograph_landmark(k: int):
	if group.is_empty(): return
	_put_phone_away()
	var who: Node3D = group[(k * 2 + 3) % group.size()]
	_phone = PROPS.phone(); who.add_child(_phone)
	_phone.position = Vector3(.1, 1.48, -.34)
	_speaker_i = (k * 2 + 1) % group.size()

func _put_phone_away():
	if is_instance_valid(_phone): _phone.queue_free()
	_phone = null
	_speaker_i = -1

# Standing places at stop k: either side of the stop, facing the landmark (the photo: the line on the lawn).
func _gather_spot(k: int, i: int) -> Vector3:
	if k == RULES.PHOTO:
		var side := Vector2(-RULES.PHOTO_FACE.y, RULES.PHOTO_FACE.x)
		var x := (float(i) - (RULES.GROUP - 1) * .5) * RULES.LINE_GAP
		return ground(RULES.PHOTO_LINE + side * x - RULES.PHOTO_FACE * (.35 if i % 2 == 1 else 0.0))
	var s := _stop(k)
	var c: Vector2 = s.xz
	var look: Vector2 = (s.look - c).normalized() if s.look.distance_to(c) > .5 else Vector2(0, -1)
	var side := Vector2(-look.y, look.x) * (1.0 if i % 2 == 0 else -1.0)
	var row := float(i / 2)
	return ground(c + side * (1.8 + row * 1.1) - look * (row * .5))

func _gathered(dt: float):
	var at := int(gw.at)
	var s := _stop(at)
	var p := rider()
	for i in group.size():
		var a: Node3D = group[i]
		if place(a, footing(_gather_spot(at, i)), RULES.GROUP_V, dt):
			var target: Vector3 = ground(s.look) if phase != "wait" or p.global_position.distance_to(a.global_position) > 15.0 else p.global_position
			if at == RULES.PHOTO: target = ground(RULES.STOPS[RULES.PHOTO].xz)
			face(a, target, dt)
			clip(a, "talk" if phase == "stop" and i == _speaker_i else "idle")

# --- the photo (one Use on the photographer's spot) -------------------------------------------------
func _photo_props():
	if is_instance_valid(spot_ring): return
	spot_ring = PROPS.spot_ring(1.1); root.add_child(spot_ring)
	spot_ring.global_position = ground(RULES.STOPS[RULES.PHOTO].xz) + Vector3.UP * .06

func on_spot() -> bool:
	return phase == "press" and rider_xz().distance_to(RULES.STOPS[RULES.PHOTO].xz) <= RULES.PHOTO_SPOT_M

func snap():
	if not on_spot() or _capturing: return
	_capturing = true
	uses[RULES.PHOTO] = int(uses.get(RULES.PHOTO, 0)) + 1
	mission.sound("photo_shutter")
	var meta := {}
	var ex = _explore()
	if ex and ex.has_method("when"): meta = ex.when()
	var frame: Dictionary = ex.spots.default_frame if ex and ex.get("spots") else {}
	var spot: Vector2 = RULES.STOPS[RULES.PHOTO].xz
	meta.merge({"place": RULES.CAPTION, "grade": "Natural", "frame": str(frame.get("id", "")), "frame_name": str(frame.get("name", "")), "subjects": [],
		"photo_target": {}, "x": snappedf(spot.x, .1), "z": snappedf(spot.y, .1), "file": "", "thumb": "", "group_photo": RULES.QUEST,
		"ready": group.size(), "of": group.size()})
	if DisplayServer.get_name() != "headless":
		# The photo is drawn by its own camera into its own viewport on the same world: the street and the
		# delegation, never the HUD (the main view and every overlay stay as they are).
		var p := rider()
		var vp := SubViewport.new(); vp.name = "GroupPhoto"
		vp.size = Vector2i(1280, 800); vp.world_3d = mission.get_viewport().world_3d
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var cam := Camera3D.new(); cam.fov = 52.0; cam.far = 1500.0
		vp.add_child(cam); root.add_child(vp)
		cam.global_position = ground(spot) + Vector3.UP * RULES.PHOTO_EYE_H
		cam.look_at(ground(RULES.PHOTO_LINE) + Vector3.UP * 1.25, Vector3.UP)
		cam.current = true
		p.visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if is_instance_valid(p): p.visible = true
		vp.queue_free()
		if img and not img.is_empty():
			DirAccess.make_dir_recursive_absolute("user://postcards")
			var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
			var path := "user://postcards/postcard_%s.png" % stamp
			if img.save_png(path) == OK:
				meta.file = path
				var th: Image = img.duplicate()
				th.resize(384, maxi(1, int(384.0 * img.get_height() / img.get_width())), Image.INTERPOLATE_LANCZOS)
				if th.save_png(path.get_basename() + "_thumb.png") == OK: meta.thumb = path.get_basename() + "_thumb.png"
	_capturing = false
	if root == null: return   # the tour ended while the frame was drawing
	mission.hud.flash()
	if ex and ex.has_method("journal"): ex.journal().postcards.append(meta)
	mission.record().photo = {"file": meta.file, "thumb": meta.thumb, "of": group.size()}
	if ex and ex.has_method("commit"): ex.commit()
	mission.hud.popup("Photo saved to your postcards", PROPS.CREAM)
	mission.file_lore(int(RULES.STOPS[RULES.PHOTO].lore))
	if is_instance_valid(spot_ring): spot_ring.queue_free()
	gw.done = true
	save_now()
	_wheels_props()
	_start_mount()

func capturing() -> bool:
	return _capturing

func _explore():
	var ix := mission.get_node_or_null("/root/Interact")
	return ix.get("explore") if ix else null

# --- Shannon's e-bike and the trolley ---------------------------------------------------------------
func _wheels_props():
	if is_instance_valid(trolley): return
	trolley = PROPS.trolley(); root.add_child(trolley)
	var xz: Vector2 = _trolley.xz
	trolley.global_position = ground(xz); trolley.rotation.y = float(_trolley.yaw)
	if int(gw.at) < RULES.LAST - 1:
		bags_pile = PROPS.bags(6); root.add_child(bags_pile)
		bags_pile.global_position = ground(RULES.STOPS[5].xz); bags_pile.rotation.y = PI * .3

func _start_mount():
	phase = "mount"
	if not gw.get("bike") is Array:
		var p := rider()
		var side := Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * RULES.BIKE_SIDE_M
		gw.bike = [rider_xz().x + side.x, rider_xz().y + side.y]
	bike = PROPS.ebike(); root.add_child(bike)
	bike.global_position = ground(_bike_xz())
	bike.rotation.y = _yaw(_bike_xz(), RULES.STOPS[5].xz)
	mission.hud.show_group(false)
	if not gw.get("bike_said", false):
		gw.bike_said = true
		mission.hud.say("Shannon (on the phone)", "Their trolley leaves soon, and the welcome bags are still here at City Hall. Take my e-bike; it's right beside you.", 5.0)
	_lesson()

func _bike_xz() -> Vector2:
	return Vector2(float(gw.bike[0]), float(gw.bike[1]))

func _lesson():
	var how := "tap the Wheels button" if PROMPTS.device() == "touch" else "press " + PROMPTS.key("cycle_mode")
	if ResourceLoader.exists(FIRST_RIDE_PATH): how = str(load(FIRST_RIDE_PATH).how())
	var body := "%s to switch to the e-bike, or %s beside it." % [how.left(1).to_upper() + how.substr(1), PROMPTS.action("use").to_lower()]
	mission.hud.show_lesson(true, "SWITCH WHEELS", "Hop on Shannon's e-bike", body)

func _lend(p: Node3D):
	if "ebike" not in p.allowed: p.allowed.append("ebike")   # Shannon's loan (main._apply_play keeps it too)

func _mount_tick(_dt: float):
	var p := rider()
	_lend(p)
	_lesson()
	if str(p.mode) == "ebike": _mount()

func _mount():
	gw.mounted = true
	if is_instance_valid(bike): bike.visible = false
	mission.hud.show_lesson(false)
	mission.sound("bicycle_bell")
	save_now()
	_start_ride(5)

func _start_ride(k: int):
	phase = "ride"
	leg_pts = RULES.leg(k)
	leg_len = RULES.length(leg_pts)
	_build_line()
	if k == RULES.LAST and not is_instance_valid(bags_rack):
		bags_rack = PROPS.bags(6); bags_rack.scale = Vector3.ONE * .55
		rider().add_child(bags_rack); bags_rack.position = RACK

func _ride(dt: float):
	var p := rider()
	_lend(p)
	_count(dt)
	mission.hud.show_group(false)
	var k := int(gw.at) + 1
	var d := rider_xz().distance_to(_stop(k).xz)
	if k == 5 and d < RULES.BAG_M:
		if is_instance_valid(bags_pile): bags_pile.queue_free()
		mission.sound("party_pickup", null, -6.0)
		_arrive(5)
		_start_ride(RULES.LAST)
	elif k == RULES.LAST and d < RULES.TROLLEY_M and flat_speed() < RULES.ARRIVE_V:
		if is_instance_valid(bags_rack): bags_rack.queue_free()
		mission.sound("trolley_bell", ground(_stop(k).xz))
		_arrive(RULES.LAST)

# The delegation waits at the trolley's door (they rode it while you fetched the bags).
func _queue_at_trolley(dt: float):
	if _trolley.is_empty(): return
	var along := Vector2(-sin(float(_trolley.yaw)), -cos(float(_trolley.yaw)))
	var door: Vector2 = _trolley.xz
	for i in group.size():
		var xz: Vector2 = door + _trolley.sidewalk * (2.6 + (i % 2) * .9) + along * (2.5 - float(i / 2) * 1.3)
		if place(group[i], footing(ground(xz)), RULES.GROUP_V, dt):
			face(group[i], rider().global_position if rider().global_position.distance_to(group[i].global_position) < 30.0 else ground(door), dt)
			clip(group[i], "talk" if phase == "stop" and i == _speaker_i else "idle")

# --- the star card and the end of the chapter -----------------------------------------------------
func _show_card():
	phase = "card"
	mission.hud.show_group(false)
	var level: int = mission.level()
	var total := RULES.stars(gw, level)
	var avg := RULES.together_avg(gw)
	var secs := float(gw.get("seconds", 0.0))
	var rows := [
		["Tour finished", "%d stops" % (RULES.LAST + 1), true],
		["Kept the group together", "%d%%  (goal %d%%)" % [roundi(avg * 100.0), roundi(RULES.together_target(level) * 100.)], avg >= RULES.together_target(level)],
		["Time", "%s  (par %s)" % [RULES.clock_text(secs), RULES.clock_text(RULES.par_s(level))], secs <= RULES.par_s(level)],
	]
	var pay: int = mission.content.quest_reward(RULES.QUEST)
	var note := "Shannon's e-bike is yours to keep.  +%d Rabbit Bucks" % pay
	var pic: Texture2D = null
	var photo: Dictionary = mission.record().get("photo", {}) if mission.record().get("photo") is Dictionary else {}
	for key in ["thumb", "file"]:
		var path := str(photo.get(key, ""))
		if path != "" and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty(): pic = ImageTexture.create_from_image(img); break
	mission.hud.show_card(rows, total, note, pic)
	if not mission.hud.continued.is_connected(_continued): mission.hud.continued.connect(_continued, CONNECT_ONE_SHOT)
	mission.sound("quest_complete")

func _continued():
	var level: int = mission.level()
	mission.record().tour = {"stars": RULES.stars(gw, level), "together": snappedf(RULES.together_avg(gw), .01),
		"seconds": snappedf(float(gw.get("seconds", 0.0)), .1), "level": level}
	mission.finish()

func card_open() -> bool:
	return phase == "card"

# --- input and guidance ---------------------------------------------------------------------------------
func use(p: Node3D) -> bool:
	if phase == "press" and on_spot():
		snap()
		return true
	if phase == "mount" and rider_xz().distance_to(_bike_xz()) <= BIKE_USE_M:
		uses[RULES.PHOTO + 1] = int(uses.get(RULES.PHOTO + 1, 0)) + 1
		p.mode = "ebike"
		mission.content.main._apply_play(p)
		_mount()
		return true
	return false

func prompt() -> String:
	if phase == "press" and on_spot(): return "%s: take the delegation's photo" % PROMPTS.key("use")
	if phase == "mount" and rider_xz().distance_to(_bike_xz()) <= BIKE_USE_M: return "%s: ride Shannon's e-bike" % PROMPTS.key("use")
	return ""

func instruction() -> String:
	match phase:
		"ride": return RULES.objective(int(gw.at), "lead")
		"card": return RULES.FAREWELL
	return RULES.objective(int(gw.at), phase)

func marks() -> Array:
	match phase:
		"wait": return [mark(_stop(int(gw.at)).xz, "The delegation", "Rejoin the group")]
		"lead", "ride": return [mark(_stop(int(gw.at) + 1).xz, str(_stop(int(gw.at) + 1).name), "Gather here", true)]
		"stop": return [] if int(gw.at) >= RULES.LAST else [mark(_stop(int(gw.at) + 1).xz, str(_stop(int(gw.at) + 1).name), "Next stop", true)]
		"press": return [mark(RULES.STOPS[RULES.PHOTO].xz, "Photographer's spot", "%s: photo" % PROMPTS.key("use"))]
		"mount": return [mark(_bike_xz(), "Shannon's e-bike", "Switch to the e-bike")]
	return []

# --- the gold line ----------------------------------------------------------------------------------------
func _build_line():
	_clear_line()
	_line_t = LINE_REFRESH_S
	if leg_pts.is_empty(): return
	var query := _surface_query()
	var pts := PackedVector3Array()
	var y: float = footing(ground(leg_pts[0])).y   # the walking surface at the start (the trail, not a deck above it) ...
	if rider_xz().distance_to(leg_pts[0]) < 12.0: y = rider().global_position.y
	_line_ok = true
	var rise := 0.0
	var s := 0.0
	while true:
		var xz := RULES.point_at(leg_pts, s)
		var g: Vector3 = mission.content.main.ground(xz, false, true, y)   # ... and on along the nearest surface to the last point
		if g.is_finite():   # where colliders are loaded (round the rider), the surface you actually walk on (paths sit above the terrain);
			var top := _surface(xz, g.y, query)   # beyond them, the last measured rise of the path over the terrain
			if is_finite(top): rise = clampf(top - g.y, 0.0, .5); g.y = top
			else: g.y += rise
		if not g.is_finite():
			_line_ok = false
			g = Vector3(xz.x, y if is_finite(y) else rider().global_position.y, xz.y)
		pts.append(g); y = g.y
		if s >= leg_len: break
		s = minf(s + LINE_STEP_M, leg_len)
	line_node = PROPS.route_line(pts)
	root.add_child(line_node)

# The ground sampler already knows the base elevation. Test just the extra
# surfaces above it. Terrain3D marks holes with NaN at the falls, where
# querying the raw height map can produce an invalid triangle normal.
func _surface_query() -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.new()
	var skip: Array[RID] = []
	for r in mission.content.main.players.get_children():
		if r is CollisionObject3D: skip.append(r.get_rid())
	var terrain = mission.content.main.get_node("World").terrain
	var collision = terrain.t3d.get_collision() if terrain.t3d else null
	if collision and collision.is_enabled() and collision.get_rid().is_valid():
		skip.append(collision.get_rid())
	q.exclude = skip
	return q

func _surface(xz: Vector2, y: float, q: PhysicsRayQueryParameters3D) -> float:
	# A railing, vehicle or edge of a staircase can stand well above the
	# pavement. Do not paint the directions across its top.
	q.from = Vector3(xz.x, y + .52, xz.y)
	q.to = Vector3(xz.x, y - .5, xz.y)
	var hit := mission.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit and hit.normal.y > .6 else NAN

func _clear_line():
	if is_instance_valid(line_node): line_node.queue_free()
	line_node = null

func line_points() -> int:
	return line_node.mesh.get_faces().size() if is_instance_valid(line_node) and line_node.mesh else 0

# --- helpers ------------------------------------------------------------------------------------
func rider() -> Node3D:
	return mission.rider()

func rider_xz() -> Vector2:
	var at: Vector3 = rider().global_position
	return Vector2(at.x, at.z)

func ground(xz: Vector2) -> Vector3:
	return mission.ground(xz)

func footing(at: Vector3) -> Vector3:
	var d: Node = mission.delegates()
	return d.footing(at) if d else at

# Already standing in place: true, and the delegate keeps whatever they are doing (talking, looking).
func place(a: Node3D, goal: Vector3, speed: float, dt: float) -> bool:
	if Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z).length() < .4:
		if a.get_meta("gw_moving", false):
			a.set_meta("gw_moving", false)
			clip(a, "idle")
		return true
	a.set_meta("gw_moving", true)
	var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z).length()
	walk(a, goal, clampf(d * .9, 1.4, speed), dt)   # b95: easing into place (a walk for the last metres, not a jog)
	return false

func walk(a: Node3D, goal: Vector3, speed: float, dt: float) -> bool:
	var d: Node = mission.delegates()
	return d.walk_toward(a, goal, speed, dt) if d else true

func face(a: Node3D, toward: Vector3, dt: float):
	var d: Node = mission.delegates()
	if d: d.face_toward(a, toward, dt)

func clip(a: Node3D, name_: String):
	var d: Node = mission.delegates()
	if d: d.play(a, name_)

func mark(xz: Vector2, label: String, near_action: String, own_route := false) -> Dictionary:
	return {"position": ground(xz), "label": label, "near_action": near_action, "own_route": own_route}

func flat_speed() -> float:
	var v: Vector3 = rider().velocity
	return Vector2(v.x, v.z).length()

func _yaw(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)

func save_now():
	mission.content.commit("")

func on_blocked(blocked: bool):
	if blocked: mission.hud.show_lesson(false)
