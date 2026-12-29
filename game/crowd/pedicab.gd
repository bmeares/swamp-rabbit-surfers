# Greenville Bike Taxi: 3 pedicabs roam Main St; C / `call_taxi` (or Crowd.open_phone() from the map's call button)
# opens the phone menu, pick a landmark, the nearest cab rides to you within 60 s, F boards, it pedals you
# along roads and the trail (AStar over world.json roads + trail chains) and charges bucks by distance
# (20 minimum) at drop-off. Drivers and names: data/content/rides.json + npcs.json (cab_*).
# Six drivers share the three cabs (crew()), and they are neighbors like the others: they talk on the way
# (crowd/ride_talk.gd), stay at the curb for a moment afterwards, and stop when she stands beside them, so that she can
# talk with them and give them something (content/friends.gd talk_to_driver). A best friend takes no money.
# pedicab.glb (assets-src/build_pedicab.py: front wheel + rear twin wheels) + the cycling rider with the driver's own face;
# the trishaw model stays for the trishaw mode. A cab further than REACH along the route starts REACH m out of sight so it
# arrives in time.
extends Node3D
const WALLET := preload("res://ride_wallet.gd")

const ROAD_SPANS := preload("res://world/road_spans.gd")
const GEO = preload("res://crowd/geo.gd")
const PLAYER = preload("res://player/player.gd")
const PROMPTS=preload("res://ui/input_prompts.gd")
const TICKETS=preload("res://ui/bike_taxi.gd")
const FOCUS = preload("res://world/focus.gd")
const KIT = preload("res://content/char_kit.gd")
const PEDICAB = "res://assets/v2/vehicles/pedicab.glb"  # rider + ONE front wheel, passenger bench over TWO rear wheels
const TRISHAW = "res://assets/v2/vehicles/trishaw.glb"  # fallback only (two front wheels); the trishaw mode uses it
static var _seat = null
const V_ROAM := 3.5
const V_RUN := 4.5
const REACH := 230.0          # m: 230 / 4.5 = 51 s < 60 s
const MIN_FARE := 20
const PER_KM := 20.0          # bucks
const LANE := 1.5
const RADIUS := 7000.0        # routing graph around the Liberty Bridge
const OUT_OF_SIGHT := 160.0   # m: farther away than this drivers change shifts
const IN_SIGHT := 80.0        # m: a cab she can see is the one that comes
const BESIDE := 4.4           # m: close enough to talk
const CURB := 7.5             # m: the same, for a cab that stands at the curb
const CURB_S := 14.0          # s it stays there
const PATIENCE := 9.0         # s a passing cab stands still for her
const LATE := 17.0            # the late shift, until EARLY
const EARLY := 5.0
const JERSEY := Color("23847a")   # the company's, as on their pictures
const HELMET := Color("47535f")

signal state_changed(state: String)

var crowd: Node
var cabs: Array[Dictionary] = []   # {node, id, name, state: roam|dispatch|wait|ride|curb|return, line, s, v, dir, xz}
var job := {}                      # {cab, dest, dest_name, state: dispatch|wait|ride, t}
var roster: Array = []             # npc ids of all the drivers
var talk: CanvasLayer              # crowd/ride_talk.gd
var _near := {}                    # the cab she could talk to now
var _look := 0.0
var astar: AStar2D
var names := {}                    # landmark id -> name
var phone: CanvasLayer
var rides_done := 0
var last_fare := 0

# `seat` empty of pedicab.glb: passenger pelvis over the rear bench (pedicab-local metres); trishaw seat as fallback.
static func seat() -> Vector3:
	if _seat == null:
		_seat = Vector3(0, 0.56, 1.04)
		if ResourceLoader.exists(PEDICAB):
			var v: Node3D = load(PEDICAB).instantiate()
			var s: Node3D = v.find_child("seat", true, false)
			if s: _seat = s.position
			v.free()
		else:
			_seat = PLAYER.trishaw_seat()
	return _seat

func setup():
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		names[l.id] = l.name
	roster = crowd.rides.get("pedicab", {}).get("drivers", []).map(func(d): return str(d.npc))
	talk = preload("res://crowd/ride_talk.gd").new()
	talk.crowd = crowd
	add_child(talk)
	var loop: Dictionary = crowd.trolley.line
	var on := crew()
	for i in 3:
		var node := Node3D.new()
		var vp: String = PEDICAB if ResourceLoader.exists(PEDICAB) else TRISHAW
		if ResourceLoader.exists(vp):
			var v: Node3D = load(vp).instantiate()
			crowd._ranges(v, 0.0, 250.0)
			node.add_child(v)
			var sk := v.find_children("*", "Skeleton3D", true, false)
			if sk:
				node.set_meta("vskel", sk[0])
				node.set_meta("vrigs", [crowd._vehicle_rig(sk[0])])
		var lbl := Label3D.new()
		lbl.name="Pickup"
		lbl.visible=false
		lbl.font=preload("res://ui/ui_fonts.gd").bold()
		lbl.font_size=40
		lbl.outline_size=10
		lbl.outline_modulate=Color("3b281e")
		lbl.modulate=Color("fff1d6")
		lbl.position.y=2.31
		lbl.pixel_size=.005
		lbl.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		lbl.visibility_range_end=38.
		node.add_child(lbl)
		add_child(node)
		var cab := {"node": node, "id": "", "name": "", "state": "roam", "line": loop, "s": (i + 0.5) * loop.get("len", 0.0) / 3.0,
			"v": V_ROAM, "dir": 1, "xz": Vector2.ZERO, "lane": 3.2, "t": 0.0, "rode": false, "patience": PATIENCE,
			"pose": {"type":"trishaw","node":node,"wheel":0.,"hold":"","coast":false}}
		if not loop.is_empty():  # on the loop before the first tick (which waits for a player): not at the origin
			var f0 := GEO.tangent(loop, cab.s)
			cab.xz = GEO.at(loop, cab.s) + GEO.right(f0) * cab.lane  # as tick() does (the loop is out and back)
			node.position = Vector3(cab.xz.x, crowd.main.ground(cab.xz).y, cab.xz.y)
			node.rotation.y = GEO.yaw(f0)
		_mount(cab, on[i] if i < on.size() else "")
		cabs.append(cab)
	for id in roster:   # the other three wait in the wings, so that a change of shifts costs nothing later
		if id not in on and KIT.on: KIT.prewarm_outfit_look(crowd.rider_outfit(id, "cycling"), _look_of(id), PLAYER.wardrobe(), _helmets())

# --- who drives -----------------------------------------------------------------------------------------------------------

# Two shifts a day, three drivers each, and the week turns: within a few days she meets all six, by day and late.
func crew() -> Array:
	if roster.size() < 6: return roster
	var env = crowd.main.get("env")
	var h: float = crowd.main.hour if crowd.main.get("hour") != null else 12.0
	var late := h >= LATE or h < EARLY
	var day: int = (int(env.day) if env else 0) - (1 if h < EARLY else 0)
	return range(3).map(func(k): return roster[posmod(day * 2 + (3 if late else 0) + k, 6)])

# One cab at a time, and only where she cannot see it.
func _change_shift(ppos: Vector2):
	var on := crew()
	for cab in cabs:
		if cab.state != "roam" or cab.id in on or cab.xz.distance_to(ppos) < OUT_OF_SIGHT: continue
		return _relieve(cab, on)

func _relieve(cab: Dictionary, on: Array):
	for id in on:
		if not cabs.any(func(c): return c.id == id): return _mount(cab, id)

# Somebody takes the saddle.
func _mount(cab: Dictionary, id: String):
	var node: Node3D = cab.node
	var before := node.get_node_or_null("Driver")
	if before: before.free()
	var rider := _driver(id)
	rider.name = "Driver"
	rider.position = PLAYER.MODES.bike.offset if ResourceLoader.exists(PEDICAB) else PLAYER.MODES.trishaw.offset  # bike seat: rider in front of the bench
	node.add_child(rider)
	node.set_meta("aps", rider.get_meta("aps", []))
	node.remove_meta("touring_fit")
	if node.has_meta("vskel"): crowd._fit_three_wheeler(node, node.get_meta("vskel"))
	cab.id = id
	cab.name = crowd.npc_by_id.get(id, {}).get("name", "Bike Taxi")
	node.get_node("Pickup").text = cab.name

# The cycling rider with this person's own face, skin and hair (assets/characters/residents.json).
func _driver(id: String) -> Node3D:
	var row: Dictionary = KIT.look(crowd.npc_by_id.get(id, {}))
	var outfit: String = crowd.rider_outfit(id, "cycling")  # npcs.json outfit_style
	if not KIT.on or not row.has("skin_colour") or outfit not in PLAYER.ids("outfits"): return crowd._rider(outfit)
	var hair := Color(row.hair_colour)
	var tint := {"skin_tint": Color(row.skin_colour), "hair_tint": hair, "hair_lift": clampf((hair.get_luminance() - 0.55) / 0.35, 0.0, 0.7),
		"outfit_tint": JERSEY, "outfit_replace": 1.0, "accent_tint": HELMET, "accent_replace": 1.0}
	var root := Node3D.new()
	var aps := []
	for body: Node3D in KIT.crowd_rider(outfit, _look_of(id), PLAYER.wardrobe(), _helmets(), true):
		for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			for k in tint: mesh.set_instance_shader_parameter(k, tint[k])
			if mesh.visibility_range_begin > 0.0: mesh.visibility_range_end = 250.0   # as far as the cab
		root.add_child(body)
		for ap: AnimationPlayer in body.find_children("*", "AnimationPlayer", true, false):
			for c in ap.get_animation_list():
				var loop := Animation.LOOP_NONE if c == "jump" else Animation.LOOP_LINEAR
				if ap.get_animation(c).loop_mode != loop: ap.get_animation(c).loop_mode = loop
			aps.append(ap)
	root.set_meta("aps", aps)
	return root

func _helmets() -> Array:
	return PLAYER.wardrobe().get("helmet_outfits", ["cycling", "skater"])

# The crowd's riders are drawn by lot (char_kit.gd): the first lot that has this driver's body and face.
func _look_of(id: String) -> int:
	var row: Dictionary = KIT.look(crowd.npc_by_id.get(id, {}))
	var outfit: String = crowd.rider_outfit(id, "cycling")
	for lot in 300:
		var look: Array = KIT._rider_spec(outfit, lot, PLAYER.wardrobe(), _helmets()).look
		if look[0] == str(row.get("sex", "")) and look[1].has("face_" + str(row.get("face", ""))): return lot
	return 0

func _friends() -> Node:
	var c = crowd.main.get("content")
	return c.friends if is_instance_valid(c) and c.get("friends") else null

func _hearts(cab: Dictionary) -> int:
	var f := _friends()
	return f.level(cab.get("id", "")) if f else 0

func _free_ride(cab: Dictionary) -> bool:   # "Friends don't pay."
	return _hearts(cab) >= 5

func _graph():  # lazily: roads + trail chains within RADIUS, vertex keys shared like traffic.gd
	astar = AStar2D.new()
	var ids := {}
	var add := func(p: Vector2) -> int:
		var k := Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))
		if not ids.has(k):
			ids[k] = ids.size()
			astar.add_point(ids[k], p)
		return ids[k]
	var routes := ROAD_SPANS.ribbons(ROAD_SPANS.survey().get("spans", {}), true)
	for r in crowd.main.wj.roads:
		if r["class"] in ["motorway", "trunk"] or Vector2(r.pts[0][0], r.pts[0][1]).length() > RADIUS: continue
		var prev := -1
		for q in routes.get(ROAD_SPANS.key(r.pts[0], r.pts[-1]), r.pts):
			var id: int = add.call(Vector2(q[0], q[1]))
			if prev >= 0 and prev != id: astar.connect_points(prev, id)
			prev = id
	var ends := []
	for l in crowd.lines.trail:
		if l.pts[0].length() < RADIUS:  # tie chain ends to the nearest road vertex (before trail points exist)
			ends.append([l.pts[0], astar.get_closest_point(l.pts[0])])
			ends.append([l.pts[-1], astar.get_closest_point(l.pts[-1])])
	for l in crowd.lines.trail:
		if l.pts[0].length() > RADIUS: continue
		var prev := -1
		for p in l.pts:
			var id: int = add.call(p)
			if prev >= 0 and prev != id: astar.connect_points(prev, id)
			prev = id
	for e in ends:
		if e[0].distance_to(astar.get_point_position(e[1])) < 40.0:
			astar.connect_points(add.call(e[0]), e[1])

func route(a: Vector2, b: Vector2) -> Dictionary:
	if astar == null: _graph()
	var p := PackedVector2Array([a])
	for q in astar.get_point_path(astar.get_closest_point(a), astar.get_closest_point(b)) + PackedVector2Array([b]):
		if q.distance_to(p[-1]) > 0.2: p.append(q)
	if p.size() < 2: p.append(a + Vector2(0.0, 0.3))
	return GEO.line(p)

# Where to stop for a place: in the street in front of it, not on the base of its statue. Only when the last street is far
# from it the cab goes on, as long as nothing is in the way.
const DOOR := 40.0
const DOOR_LOOK := 90.0      # m before the end: near enough for the ground there to be loaded
func _stop_for(b: Vector2) -> Vector2:
	if astar == null: _graph()
	var street := astar.get_point_position(astar.get_closest_point(b))
	var world: Node3D = crowd.main.get_node_or_null("World")
	if world == null or street.distance_to(b) <= DOOR: return street
	var way := street.direction_to(b)
	var stop := street
	var nearest := street   # for a mill no street of the map leads to
	var open := true
	var y: float = world.ground_y(street)
	for i in range(1, int((street.distance_to(b) - 8.0) / 2.0)):
		var q := street + way * i * 2.0
		var here: float = world.ground_y(q)
		if is_finite(here) and absf(here - y) < 0.7 and world._poly_at(q).is_empty() and not world._under_landmark(q):
			nearest = q
			if open: stop = q
		else: open = false
		if is_finite(here): y = here
	return stop if stop.distance_to(b) < 150.0 else nearest

func bucks() -> int:
	var e: Dictionary = crowd.main.econ.get(crowd.multiplayer.get_unique_id(), {})
	return int(e.get("bucks", -1))

# Phone call: returns "" when a cab is on its way, else why not.
func call_cab(dest: String) -> String:
	if preload("res://ui/input_guard.gd").competition_active(crowd.main): return "Finish Party Mode before calling a taxi."
	var p: Node3D = crowd.player
	if p == null or not crowd.main.lm.has(dest): return "No such place."
	if not job.is_empty(): return "A Bike Taxi is already on its way."
	var at: Vector2 = crowd.player_xz()
	var cab := _who_comes(at)
	if cab.is_empty(): return "All Bike Taxis are busy."
	if bucks() >= 0 and bucks() < MIN_FARE and not _free_ride(cab): return "A Bike Taxi ride is at least %d Rabbit Bucks." % MIN_FARE
	if cab.state == "curb" and cab.xz.distance_to(at) < CURB:   # they have just talked: hop in
		cab.state = "wait"
		cab.node.get_node("Pickup").show()
		job = {"cab": cab, "dest": dest, "dest_name": names.get(dest, dest), "state": "wait", "t": 0.0}
		crowd.main.msg = ""
		state_changed.emit("wait")
		return ""
	var r := route(cab.xz, at)
	if r.len > REACH:  # start out of sight, REACH m before the pickup
		r = GEO.line(_tail(r, REACH))
	cab.state = "dispatch"
	cab.node.get_node("Pickup").show()
	cab.line = r
	cab.s = 0.0
	cab.dir = 1
	cab.v = V_RUN
	cab.lane = LANE
	job = {"cab": cab, "dest": dest, "dest_name": names.get(dest, dest), "state": "dispatch", "t": 0.0}
	crowd.main.msg = "%s from Greenville Bike Taxi is on the way (about %d s)." % [cab.name, ceili(r.len / V_RUN)]
	state_changed.emit("dispatch")
	return ""

# A cab she can see is the one that comes. Otherwise a driver who knows her takes the call, first of all one she has not
# ridden with today.
func _who_comes(at: Vector2) -> Dictionary:
	var free := cabs.filter(func(c): return c.state in ["roam", "curb"])
	if free.is_empty(): return {}
	free.sort_custom(func(a, b): return a.xz.distance_to(at) < b.xz.distance_to(at))
	var f := _friends()
	if f == null or free[0].xz.distance_to(at) < IN_SIGHT: return free[0]
	var fond := func(c): return f.pts(c.id) - (100000 if f.has_met(c.id) and int(f.rec(c.id).talk_day) == f.today() else 0)
	return free.reduce(func(best, c): return c if fond.call(c) > fond.call(best) else best)

static func _tail(l: Dictionary, keep: float) -> PackedVector2Array:
	var out := PackedVector2Array([GEO.at(l, l.len - keep)])
	for i in l.pts.size():
		if l.cum[i] > l.len - keep: out.append(l.pts[i])
	return out

func use(p: Node3D) -> bool:
	if preload("res://ui/input_guard.gd").competition_active(crowd.main): return false
	if job.get("state") == "ride" and p == crowd.player:
		_finish_ride(job.cab, true)
		return true
	if job.is_empty() and not _near.is_empty() and p == crowd.player:
		_chat(_near)
		return true
	if job.get("state")!="wait" or p.get("parked") or crowd.player_xz().distance_to(job.cab.xz) > CURB:
		return false
	var cab: Dictionary = job.cab
	p.parked=true
	job.previous_mode=str(p.mode)
	p.speed=0.
	p.velocity=Vector3.ZERO
	if p.mode!="walk": p.mode="walk"
	p.hold_clip="sit"
	if p.get("visual"): p.visual.show()
	cab.node.get_node("Pickup").hide()
	cab.line = route(cab.xz, _stop_for(Vector2(crowd.main.lm[job.dest].x, crowd.main.lm[job.dest].z)))
	cab.s = 0.0
	cab.dir = 1
	job.fare = maxi(MIN_FARE, roundi(cab.line.len / 1000.0 * PER_KM))
	job.state = "ride"
	cab.state = "ride"
	cab.v = V_RUN
	job.t = 0.0
	talk.set_off(cab.id, cab)
	crowd.main.msg = "Riding to %s with %s. Friends don't pay." % [job.dest_name, _first_name(cab)] if _free_ride(cab) \
		else "Riding to %s with %s (%d Rabbit Bucks)." % [job.dest_name, _first_name(cab), job.fare]
	state_changed.emit("ride")
	return true

static func _first_name(cab: Dictionary) -> String:
	return str(cab.get("name", "Bike Taxi")).get_slice(" ", 0) if cab.get("id", "") != "" else "your driver"

# --- beside a cab ----------------------------------------------------------------------------------------------------------

# The cab she could talk to: on foot or rolling slowly, close enough, and nobody and nothing else here wants the same key.
func _beside(p: Node3D, ppos: Vector2) -> Dictionary:
	if p == null or not job.is_empty() or p.get("parked") or absf(p.speed) > 6.0 or p.mode in ["plane", "jetpack"] or _friends() == null: return {}
	var best := {}
	var d := INF
	for cab in cabs:
		var away: float = cab.xz.distance_to(ppos)
		if away < d and (cab.state == "curb" and away < CURB or cab.state == "roam" and away < BESIDE):
			best = cab
			d = away
	if best.is_empty(): return best
	var m: Node = crowd.main
	if m.content.npc_prompt(p) != "": return {}
	for other in [m.get("community"), m.get("lifestyle"), m.get_node_or_null("Home"), m.get_node_or_null("District")]:
		if is_instance_valid(other) and other.has_method("prompt") and other.prompt(p) != "": return {}
	return best

func _chat(cab: Dictionary):
	var rode: bool = cab.state == "curb" and cab.rode
	cab.state = "curb"
	cab.t = 0.0
	talk.hush()
	_friends().talk_to_driver(cab.id, cab.node, rode)

# At the curb they wait a moment, longer while she stands there, and as long as it takes while the two of them talk.
func _wait_at_curb(cab: Dictionary, dt: float, away: float):
	var f := _friends()
	if phone or f and is_same(f.guest, cab.node): return
	cab.t += dt
	if cab.t > CURB_S and away > 3.0 or cab.t > CURB_S * 3.0 or cab.t > 4.0 and away > 25.0: _home(cab)

func prompt(p:Node3D)->String:
	if crowd.player!=p: return ""
	if job.is_empty():
		if _near.is_empty(): return ""
		return "F to talk to " + (_first_name(_near) if _friends().has_met(_near.id) else "the driver")
	if job.state=="ride": return "F: Get off the Bike Taxi"
	if job.state=="wait" and not p.get("parked") and crowd.player_xz().distance_to(job.cab.xz)<=CURB:
		return "F: Board for "+job.dest_name
	return ""

func tick(step_dt: float, ppos: Vector2):
	_look -= step_dt
	if _look <= 0.0:
		_look = 0.25
		_near = _beside(crowd.player, ppos)
		if _near.is_empty(): _change_shift(ppos)
	for cab in cabs:
		var l: Dictionary = cab.line
		if l.is_empty(): continue
		# A cab on its rounds more than 150 m away takes one longer step in four; its footing is asked for less often.
		var dt := step_dt
		if cab.state == "roam" and cab.xz.distance_squared_to(ppos) > 22500.0:
			cab.owed = float(cab.get("owed", 0.0)) + step_dt
			if cab.owed < step_dt * 3.5: continue
			dt = cab.owed
		cab.owed = 0.0
		var moving := true
		if cab.state == "roam":
			if is_same(cab, _near) and cab.patience > 0.0:   # "Need a ride?"
				cab.patience -= dt
				moving = false
			else:
				cab.s = fposmod(cab.s + V_ROAM * dt, l.len)
				if cab.patience < PATIENCE and cab.xz.distance_to(ppos) > 30.0: cab.patience = PATIENCE
		elif cab.state in ["dispatch", "ride", "return"]:
			if cab.state == "ride" and l.len - cab.s < DOOR_LOOK and not job.get("door", false):
				job.door = true
				cab.line = _with_a_door(l, cab.s + 6.0)
				l = cab.line
			cab.s = minf(cab.s + cab.v * dt, l.len)
			if cab.s >= l.len: _arrive(cab)
		else:
			moving = false
			if cab.state == "curb": _wait_at_curb(cab, dt, cab.xz.distance_to(ppos))
		var f := GEO.tangent(cab.line, cab.s)
		cab.xz = GEO.at(cab.line, cab.s) + GEO.right(f) * cab.lane
		var n: Node3D = cab.node
		var foot_at: Vector2 = cab.get("foot", Vector2.INF)
		if cab.xz != foot_at:
			var away: float = cab.xz.distance_squared_to(ppos)
			if away < 3600.0 or cab.xz.distance_squared_to(foot_at) > (0.25 if away < 22500.0 else 6.25):
				cab.foot = cab.xz
				cab.foot_y = crowd.main.ground(cab.xz).y
		n.position = Vector3(cab.xz.x, cab.foot_y, cab.xz.y)
		n.rotation.y = GEO.yaw(f)
		# Use the clip's actual pedal phase and turn the fork with the cab.
		var distance: float=cab.xz.distance_to(ppos)
		if distance<150.0 or n.has_meta("touring_fit") and n.get_meta("touring_fit").active:
			cab.pose.v = (V_ROAM if cab.state=="roam" else cab.v) if moving else 0.
			cab.pose.yaw = n.rotation.y
			crowd._pose(cab.pose,dt,distance)
	if preload("res://ui/input_guard.gd").competition_active(crowd.main): return
	if job.is_empty(): return
	job.t += step_dt
	var p: Node3D = crowd.player
	if job.state == "ride" and p:
		# The back cushion compresses 2 cm below the seated pelvis.
		var foot := seat() + Vector3.DOWN * PLAYER.SEAT_HIP
		foot.y = maxf(0.,foot.y)
		p.global_transform = job.cab.node.global_transform * Transform3D(Basis(), foot)
		if p.get("cam"):
			p.cam.global_position = p.cam.global_position.lerp(job.cab.node.global_transform * Vector3(0, 4, 8), clampf(step_dt * 3, 0, 1))
			p.cam.look_at(job.cab.node.global_position + Vector3.UP * 1.5)
	elif job.state == "wait" and job.t > 90.0:  # no-show: back to roaming
		crowd.main.msg = "The Bike Taxi couldn't wait any longer."
		_home(job.cab)
		job = {}

func _arrive(cab: Dictionary):
	if cab.state == "return":
		var loop: Dictionary = crowd.trolley.line
		cab.state = "roam"
		cab.line = loop
		cab.lane = 3.2
		cab.v = V_ROAM
		var best := 0.0
		var bd := INF
		for i in loop.pts.size():
			if loop.pts[i].distance_to(cab.xz) < bd:
				bd = loop.pts[i].distance_to(cab.xz)
				best = loop.cum[i]
		cab.s = best
		return
	if job.is_empty() or not is_same(job.cab, cab): return
	if job.state == "dispatch":
		cab.state = "wait"
		job.state = "wait"
		job.t = 0.0
		crowd.main.msg = ""
		talk.hello(cab.id, cab.node)
		state_changed.emit("wait")
	elif job.state == "ride":
		_finish_ride(cab, false)

func _exit_ground(cab: Dictionary) -> Vector3:
	var side: Vector2 = GEO.right(GEO.tangent(cab.line, cab.s))
	if crowd.main.get_node_or_null("World") == null:  # focused Crowd harness has a terrain sampler but no streamed world
		return crowd.main.ground(cab.xz + side * 4.5) + Vector3.UP
	var spot := _verge(cab.xz, side, 4, 41)
	return spot if spot.is_finite() else crowd.main.ground(cab.xz + side * 2.2) + Vector3.UP   # nobody is ever locked in

# The nearest free spot around a cab, off the carriageway: not just three points on each side, a junction is wide.
# A travel-safe spot can still lie in the street, so it is checked here.
func _verge(at: Vector2, side: Vector2, near: int, far: int) -> Vector3:
	var world: Node3D = crowd.main.get_node("World")
	for radius in range(near, far, 2):
		for angle in 24:
			var q := at + side.rotated(float(angle) * TAU / 24.0) * float(radius)
			if not FOCUS.contains(q) or not world._poly_at(q).is_empty() or world._on_street(q): continue
			var y: float = world.ground_y(q)
			if not is_finite(y) or world.terrain.normal(q.x, q.y).y < 0.65: continue
			if world._under_landmark(q) and not _open_ground(Vector3(q.x, y, q.y)): continue
			return crowd.main.ground(q) + Vector3.UP
	return Vector3.INF

# The box of a landmark also covers the sidewalk around it, so there the stones themselves are asked.
func _open_ground(at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var floor_ := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.4, at + Vector3.DOWN * 0.5))
	if floor_.is_empty() or absf(floor_.position.y - at.y) > 0.3: return false
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	body.shape.radius = 0.42
	body.transform.origin = at + Vector3.UP * 1.0
	return space.intersect_shape(body, 1).is_empty()

# Nearly there: the last stretch is left out when she could not step out beside the cab at its end.
func _with_a_door(l: Dictionary, from: float) -> Dictionary:
	if crowd.main.get_node_or_null("World") == null: return l
	var s: float = l.len
	while s > from:
		var side := GEO.right(GEO.tangent(l, s))
		if _verge(GEO.at(l, s) + side * LANE, side, 4, 9).is_finite():
			if s == l.len: return l
			var p := PackedVector2Array()
			for i in l.pts.size():
				if l.cum[i] < s: p.append(l.pts[i])
			p.append(GEO.at(l, s))
			return GEO.line(p)
		s -= 5.0
	return l

func _finish_ride(cab: Dictionary, early: bool, teleporting := false) -> void:
	var p: Node3D = crowd.player
	# A validated travel destination replaces the roadside exit; settle the fare normally.
	var exit_at: Vector3 = p.global_position if teleporting and p else _exit_ground(cab)
	if not exit_at.is_finite():
		crowd.main.msg = "Bike Taxi needs a safe roadside stop before you can exit."
		return
	var fare: int = maxi(MIN_FARE, roundi(cab.s / 1000.0 * PER_KM)) if early else int(job.fare)
	var e: Dictionary = crowd.main.econ.get(crowd.multiplayer.get_unique_id(), {})
	var goodbye := "You stepped off the Bike Taxi." if early else "Arrived at %s." % job.dest_name
	if not e.is_empty():  # host/offline economy; remote clients ride free
		fare = mini(fare, int(e.bucks)) if not _free_ride(cab) else 0
		WALLET.adjust(crowd.main, e, -fare)
		if fare > 0: goodbye = "You paid %s %d Rabbit Bucks." % [_first_name(cab), fare]
		crowd.main.set_save.rpc_id(crowd.multiplayer.get_unique_id(), e, goodbye)
	last_fare = fare
	rides_done += 1
	if p:
		p.global_position = exit_at
		p.speed = 0.0
		p.velocity = Vector3.ZERO
		p.hold_clip = ""
		if p.get("visual"): p.visual.visible = true
		var original:String=job.get("previous_mode","walk")
		if original!=p.mode and not teleporting: p.mode=original
		p.parked = false
	crowd.main.msg = goodbye
	state_changed.emit("done")
	job = {}
	if teleporting:
		if talk: talk.hush()
		_home(cab)
	else:
		talk.goodbye()
		cab.state = "curb"
		cab.t = 0.0
		cab.rode = true

func _home(cab: Dictionary):  # head back to Main St, then roam
	var loop: Dictionary = crowd.trolley.line
	cab.state = "return"
	cab.rode = false
	cab.node.get_node("Pickup").hide()
	cab.line = route(cab.xz, GEO.at(loop, loop.len * 0.25))
	cab.s = 0.0
	cab.v = V_RUN

# --- phone menu -----------------------------------------------------------------------------------

func toggle_phone():
	if preload("res://ui/input_guard.gd").competition_active(crowd.main): return
	if phone:
		phone.queue_free()
		phone = null
		return
	if not job.is_empty():
		match job.state:
			"dispatch": crowd.main.msg="%s is on the way." % job.cab.name
			"wait": crowd.main.msg="%s   Board for %s" % [PROMPTS.key("use"),job.dest_name]
			"ride": crowd.main.msg="Next stop, %s.   %s   Get off here" % [job.dest_name,PROMPTS.key("use")]
		return
	phone=CanvasLayer.new()
	phone.name="BikeTaxi"
	phone.layer=6
	add_child(phone)
	var routes:Array=[]
	var at:Vector2=crowd.player_xz()
	var free:=_free_ride(_who_comes(at))
	for id in crowd.main.lm:
		if not names.has(id): continue
		var site:Vector3=crowd.main.lm[id]
		var distance:=Vector2(site.x,site.z).distance_to(at)
		if distance<=150. or distance>=5000. or not FOCUS.contains(Vector2(site.x,site.z)): continue   # two mills lie beyond the map
		routes.append({"id":id, "title":names[id], "meters":distance, "minimum":0 if free else MIN_FARE,
			"price":0 if free else maxi(MIN_FARE,roundi(distance*1.3/1000.*PER_KM))})
	routes.sort_custom(func(a,b):return a.meters<b.meters)
	var ticket:=TICKETS.new()
	phone.add_child(ticket)
	ticket.open(routes,bucks(),call_cab,toggle_phone)
