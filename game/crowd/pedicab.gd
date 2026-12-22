# Greenville Bike Taxi: 3 pedicabs roam Main St; C / `call_taxi` (or Crowd.open_phone() from the map's call button)
# opens the phone menu, pick a landmark, the nearest cab rides to you within 60 s, F boards, it pedals you
# along roads and the trail (AStar over world.json roads + trail chains) and charges bucks by distance
# (20 minimum) at drop-off. Drivers, names and lines: data/npc/rides.json + npcs.json (cab_*).
# pedicab.glb (assets-src/build_pedicab.py: front wheel + rear twin wheels) + the cycling rider; the trishaw model stays for the trishaw mode.
# ponytail: the cycling rider stands in for the driver (the NPC library has no
# pedal clip); a cab further than REACH along the route starts REACH m out of sight so it arrives in time.
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const PLAYER = preload("res://player/player.gd")
const PROMPTS=preload("res://ui/input_prompts.gd")
const TICKETS=preload("res://ui/bike_taxi.gd")
const FOCUS = preload("res://world/focus.gd")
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

signal state_changed(state: String)

var crowd: Node
var cabs: Array[Dictionary] = []   # {node, driver, name, lines, state, line, s, v, dir, xz}
var job := {}                      # {cab, dest, dest_name, state: dispatch|wait|ride, t}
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
	var drivers: Array = crowd.rides.get("pedicab", {}).get("drivers", [])
	var loop: Dictionary = crowd.trolley.line
	for i in 3:
		var d: Dictionary = drivers[i] if i < drivers.size() else {"npc": "", "pickup": ["Hop in!"], "dropoff": ["Here we are!"]}
		var node := Node3D.new()
		var rider: Node3D = crowd._rider(crowd.rider_outfit(str(d.get("npc", "")), "cycling"))  # npcs.json outfit_style
		rider.position = PLAYER.MODES.bike.offset if ResourceLoader.exists(PEDICAB) else PLAYER.MODES.trishaw.offset  # bike seat: rider in front of the bench
		node.add_child(rider)
		node.set_meta("aps",rider.get_meta("aps",[]))
		var vp: String = PEDICAB if ResourceLoader.exists(PEDICAB) else TRISHAW
		if ResourceLoader.exists(vp):
			var v: Node3D = load(vp).instantiate()
			crowd._ranges(v, 0.0, 250.0)
			node.add_child(v)
			var sk := v.find_children("*", "Skeleton3D", true, false)
			if sk:
				node.set_meta("vskel", sk[0])
				node.set_meta("vrigs", [crowd._vehicle_rig(sk[0])])
				crowd._fit_three_wheeler(node, sk[0])
		var nm: String = crowd.npc_by_id.get(d.npc, {}).get("name", "Bike Taxi")
		var lbl := Label3D.new()
		lbl.name="Pickup"
		lbl.visible=false
		lbl.text=nm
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
		var cab := {"node": node, "name": nm, "lines": d, "state": "roam", "line": loop, "s": (i + 0.5) * loop.get("len", 0.0) / 3.0,
			"v": V_ROAM, "dir": 1, "xz": Vector2.ZERO, "lane": 3.2,
			"pose": {"type":"trishaw","node":node,"wheel":0.,"hold":"","coast":false}}
		if not loop.is_empty():  # on the loop before the first tick (which waits for a player): not at the origin
			var f0 := GEO.tangent(loop, cab.s)
			cab.xz = GEO.at(loop, cab.s) + GEO.right(f0) * cab.lane  # as tick() does (the loop is out and back)
			node.position = Vector3(cab.xz.x, crowd.main.ground(cab.xz).y, cab.xz.y)
			node.rotation.y = GEO.yaw(f0)
		cabs.append(cab)

func _graph():  # lazily: roads + trail chains within RADIUS, vertex keys shared like traffic.gd
	astar = AStar2D.new()
	var ids := {}
	var add := func(p: Vector2) -> int:
		var k := Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))
		if not ids.has(k):
			ids[k] = ids.size()
			astar.add_point(ids[k], p)
		return ids[k]
	for r in crowd.main.wj.roads:
		if r["class"] in ["motorway", "trunk"] or Vector2(r.pts[0][0], r.pts[0][1]).length() > RADIUS: continue
		var prev := -1
		for q in r.pts:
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
	var pts := astar.get_point_path(astar.get_closest_point(a), astar.get_closest_point(b))
	var p := PackedVector2Array([a])
	p.append_array(pts)
	p.append(b)
	return GEO.line(p)

func bucks() -> int:
	var e: Dictionary = crowd.main.econ.get(crowd.multiplayer.get_unique_id(), {})
	return int(e.get("bucks", -1))

# Phone call: returns "" when a cab is on its way, else why not.
func call_cab(dest: String) -> String:
	if preload("res://party/input_guard.gd").competition_active(crowd.main): return "Finish Party Mode before calling a taxi."
	var p: Node3D = crowd.player
	if p == null or not crowd.main.lm.has(dest): return "No such place."
	if not job.is_empty(): return "A Bike Taxi is already on its way."
	if bucks() >= 0 and bucks() < MIN_FARE: return "A Bike Taxi ride is at least %d Rabbit Bucks." % MIN_FARE
	var at: Vector2 = crowd.player_xz()
	var free := cabs.filter(func(c): return c.state == "roam")
	if free.is_empty(): return "All Bike Taxis are busy."
	free.sort_custom(func(a, b): return a.xz.distance_to(at) < b.xz.distance_to(at))
	var cab: Dictionary = free[0]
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

static func _tail(l: Dictionary, keep: float) -> PackedVector2Array:
	var out := PackedVector2Array([GEO.at(l, l.len - keep)])
	for i in l.pts.size():
		if l.cum[i] > l.len - keep: out.append(l.pts[i])
	return out

func use(p: Node3D) -> bool:
	if preload("res://party/input_guard.gd").competition_active(crowd.main): return false
	if job.get("state") == "ride" and p == crowd.player:
		_finish_ride(job.cab, true)
		return true
	if job.get("state")!="wait" or p.get("parked") or crowd.player_xz().distance_to(job.cab.xz) > 6.0:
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
	cab.line = route(cab.xz, Vector2(crowd.main.lm[job.dest].x, crowd.main.lm[job.dest].z))
	cab.s = 0.0
	cab.dir = 1
	job.fare = maxi(MIN_FARE, roundi(cab.line.len / 1000.0 * PER_KM))
	job.state = "ride"
	cab.state = "ride"
	cab.v = V_RUN
	job.t = 0.0
	crowd.main.msg = "Riding to %s with %s (%d Rabbit Bucks)." % [job.dest_name, cab.name, job.fare]
	state_changed.emit("ride")
	return true

func prompt(p:Node3D)->String:
	if job.is_empty() or crowd.player!=p: return ""
	if job.state=="ride": return "F: Get off the Bike Taxi"
	if job.state=="wait" and not p.get("parked") and crowd.player_xz().distance_to(job.cab.xz)<=6.:
		return "F: Board for "+job.dest_name
	return ""

func _line(cab: Dictionary, kind: String)->String:
	var ls: Array = cab.lines.get(kind, [])
	if ls.is_empty(): return ""
	var text: String = ls[crowd.rng.randi() % ls.size()]
	crowd.said.emit(text,cab.node.global_position+Vector3.UP*2.)
	return "%s  ·  %s" % [cab.name,text]

func tick(dt: float, ppos: Vector2):
	for cab in cabs:
		var l: Dictionary = cab.line
		if l.is_empty(): continue
		var moving := true
		if cab.state == "roam":
			cab.s = fposmod(cab.s + V_ROAM * dt, l.len)
		elif cab.state in ["dispatch", "ride", "return"]:
			cab.s = minf(cab.s + cab.v * dt, l.len)
			if cab.s >= l.len: _arrive(cab)
		else:
			moving = false
		var f := GEO.tangent(cab.line, cab.s)
		cab.xz = GEO.at(cab.line, cab.s) + GEO.right(f) * cab.lane
		var n: Node3D = cab.node
		n.position = Vector3(cab.xz.x, crowd.main.ground(cab.xz).y, cab.xz.y)
		n.rotation.y = GEO.yaw(f)
		# Use the clip's actual pedal phase and turn the fork with the cab.
		var distance: float=cab.xz.distance_to(ppos)
		if distance<150.0 or n.has_meta("touring_fit") and n.get_meta("touring_fit").active:
			cab.pose.v = (V_ROAM if cab.state=="roam" else cab.v) if moving else 0.
			cab.pose.yaw = n.rotation.y
			crowd._pose(cab.pose,dt,distance)
	if preload("res://party/input_guard.gd").competition_active(crowd.main): return
	if job.is_empty(): return
	job.t += dt
	var p: Node3D = crowd.player
	if job.state == "ride" and p:
		# The back cushion compresses 2 cm below the seated pelvis.
		var foot := seat() + Vector3.DOWN * PLAYER.SEAT_HIP
		foot.y = maxf(0.,foot.y)
		p.global_transform = job.cab.node.global_transform * Transform3D(Basis(), foot)
		if p.get("cam"):
			p.cam.global_position = p.cam.global_position.lerp(job.cab.node.global_transform * Vector3(0, 4, 8), clampf(dt * 3, 0, 1))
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
		crowd.main.msg = _line(cab,"pickup")
		state_changed.emit("wait")
	elif job.state == "ride":
		_finish_ride(cab, false)

func _exit_ground(cab: Dictionary) -> Vector3:
	var side: Vector2 = GEO.right(GEO.tangent(cab.line, cab.s))
	var world: Node3D = crowd.main.get_node_or_null("World")
	if world == null:  # focused Crowd harness has a terrain sampler but no streamed world
		return crowd.main.ground(cab.xz + side * 4.5) + Vector3.UP
	# Search the nearest verge around a junction, not just three points on each
	# side. A travel-safe spot can still lie in the carriageway, so check it here.
	for radius in range(5, 41, 2):
		for angle in 24:
			var direction: Vector2 = side.rotated(float(angle) * TAU / 24.0)
			var q: Vector2 = cab.xz + direction * float(radius)
			if not FOCUS.contains(q) or not world._poly_at(q).is_empty() or world._under_landmark(q) or world._on_street(q):
				continue
			if not is_finite(world.ground_y(q)) or world.terrain.normal(q.x, q.y).y < 0.65:
				continue
			return crowd.main.ground(q) + Vector3.UP
	return Vector3.INF

func _finish_ride(cab: Dictionary, early: bool, teleporting := false) -> void:
	var p: Node3D = crowd.player
	# A validated travel destination replaces the roadside exit; settle the fare normally.
	var exit_at: Vector3 = p.global_position if teleporting and p else _exit_ground(cab)
	if not exit_at.is_finite():
		crowd.main.msg = "Bike Taxi needs a safe roadside stop before you can exit."
		return
	var fare: int = maxi(MIN_FARE, roundi(cab.s / 1000.0 * PER_KM)) if early else int(job.fare)
	var e: Dictionary = crowd.main.econ.get(crowd.multiplayer.get_unique_id(), {})
	if not e.is_empty():  # host/offline economy; remote clients ride free
		fare = mini(fare, int(e.bucks))
		e.bucks -= fare
		crowd.main.set_save.rpc_id(crowd.multiplayer.get_unique_id(), e, "Bike Taxi to %s: -%d Rabbit Bucks" % [job.dest_name, fare])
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
	var line:=_line(cab,"dropoff")
	crowd.main.msg=line if not line.is_empty() else ("You stepped off the Bike Taxi." if early else "Arrived at %s." % job.dest_name)
	state_changed.emit("done")
	job = {}
	_home(cab)

func _home(cab: Dictionary):  # head back to Main St, then roam
	var loop: Dictionary = crowd.trolley.line
	cab.state = "return"
	cab.node.get_node("Pickup").hide()
	cab.line = route(cab.xz, GEO.at(loop, loop.len * 0.25))
	cab.s = 0.0
	cab.v = V_RUN

# --- phone menu -----------------------------------------------------------------------------------

func toggle_phone():
	if preload("res://party/input_guard.gd").competition_active(crowd.main): return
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
	for id in crowd.main.lm:
		if not names.has(id): continue
		var site:Vector3=crowd.main.lm[id]
		var distance:=Vector2(site.x,site.z).distance_to(at)
		if distance<=150. or distance>=5000.: continue
		routes.append({"id":id, "title":names[id], "meters":distance, "minimum":MIN_FARE,
			"price":maxi(MIN_FARE,roundi(distance*1.3/1000.*PER_KM))})
	routes.sort_custom(func(a,b):return a.meters<b.meters)
	var ticket:=TICKETS.new()
	phone.add_child(ticket)
	ticket.open(routes,bucks(),call_cab,toggle_phone)
