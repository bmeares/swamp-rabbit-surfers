extends RefCounted
# b37 MOVE: cars, the Greenlink buses and the trolley are solid to the rider. They are streamed visuals with no physics
# body (see player.gd _push_out), so this works on their oriented footprint boxes instead:
#  - ROOFS: a rider falling onto a roof lands and stands there (grounded, can jump and ear-hop from it), and is carried
#    with the vehicle (position and yaw) until she steps off the edge or the vehicle goes away;
#  - KNOCK: walking or riding into the FRONT of a moving vehicle (or being hit hard from any side) knocks the rider
#    down for a few calm seconds (player.knock): no damage. A bump from the side / back at low speed just pushes
#    (the existing Crowd.push_out). Traffic holds the cars near a downed rider (traffic.player_down).
# One instance per player (player.gd `contact`); every call is a no-op for a parked / plane / remote rider.
const CAR_TOP := 1.55
const BUS_TOP := 3.1
const TROLLEY_TOP := 3.0
const SCAN_R := 16.0
const LAND_SLOP := 0.12
const EDGE := 0.05          # m past the footprint a rider still counts as standing on the roof
const FRONT_MIN_SPEED := 1.5  # m/s a vehicle must drive forward for its nose to knock
const FRONT_MIN_CLOSING := 1.8
const KNOCK_CD := 3.0       # s after a knock before the next one can happen

# Feet and vehicle base are world heights, including bridge decks. Footprint
# overlap alone must never connect a street above with a trail underneath.
static func overlaps_height(feet: float, base: float, top: float, height := 1.8) -> bool:
	return feet + height > base and feet < base + top - 0.1

var p: CharacterBody3D
var ride_key = null         # the vehicle carrying the rider (null = none)
var ride_local := Vector2.ZERO
var ride_yaw := 0.0         # the vehicle's yaw at the last frame (the rider turns with it)
var over_top := false       # this frame: above a vehicle's roof (the Crowd push must be skipped)
var cooldown := 0.0
var _prev := {}             # key -> xz at the last frame (speed of buses / trolley)
var _prev_y := 0.0
var _prev_xz := Vector2.ZERO
var hits := 0               # knocks so far (tests)
var landings := 0

func _init(player: CharacterBody3D):
	p = player

static func fw_of(yaw: float) -> Vector2:  # GEO.yaw convention: forward along local -Z
	return Vector2(-sin(yaw), -cos(yaw))

# local (x right, y forward) of world point `xz` in a box at `c` with `yaw`
static func to_local(xz: Vector2, c: Vector2, yaw: float) -> Vector2:
	var fw := fw_of(yaw)
	var rt := Vector2(-fw.y, fw.x)
	var d := xz - c
	return Vector2(d.dot(rt), d.dot(fw))

static func to_world(l: Vector2, c: Vector2, yaw: float) -> Vector2:
	var fw := fw_of(yaw)
	var rt := Vector2(-fw.y, fw.x)
	return c + rt * l.x + fw * l.y

# Every vehicle within SCAN_R of the rider: {key, xz, yaw, half, base, top, vel, kind}
func gather(dt: float) -> Array:
	var out := []
	var here := Vector2(p.global_position.x, p.global_position.z)
	var cr := p.get_node_or_null("/root/Crowd")
	var main := p.get_node_or_null("/root/Main")
	var ct = main.get("content") if main else null
	var riding = ct.get("riding") if ct else null
	var now := {}
	if cr and cr.get("traffic"):
		for car in cr.traffic.cars:
			if car.dead:
				continue
			var d2: float = car.xz.distance_squared_to(here)
			if d2 > SCAN_R * SCAN_R:
				continue
			var gy: float = cr.traffic._gy(car, 1.0)
			var fw := fw_of(car.yaw)
			var bounds: Vector3 = cr.traffic.contact_bounds(car)
			out.append({"key": "c%d" % car.id, "xz": car.xz, "yaw": car.yaw, "half": Vector2(bounds.x,bounds.z), "base": gy, "top": bounds.y,
				"vel": fw * float(car.v), "kind": "car", "car": car})
	if cr and cr.get("trolley") and cr.trolley.get("t") is Dictionary and cr.trolley.t.has("xz") and riding == null:
		var tn = cr.trolley.t.get("node")
		if tn is Node3D and is_instance_valid(tn) and tn.visible and (cr.trolley.t.xz as Vector2).distance_to(here) < SCAN_R + 6.0:
			var txz: Vector2 = cr.trolley.t.xz
			out.append({"key": "trolley", "xz": txz, "yaw": tn.rotation.y, "half": cr.TROLLEY_HALF, "base": tn.global_position.y,
				"top": TROLLEY_TOP, "vel": _vel("trolley", txz, dt, now), "kind": "trolley"})
	if ct and riding == null and ct.get("buses"):
		var i := 0
		for b in ct.buses:
			i += 1
			var n: Node3D = b.get("node")
			if n == null or not is_instance_valid(n) or not n.visible:
				continue
			var c := Vector2(n.position.x, n.position.z)
			if c.distance_to(here) > SCAN_R + 6.0:
				continue
			var key := "b%d" % i
			out.append({"key": key, "xz": c, "yaw": n.rotation.y, "half": ct.BUS_HALF, "base": n.global_position.y, "top": BUS_TOP,
				"vel": _vel(key, c, dt, now), "kind": "bus"})
	_prev = now
	return out

func _vel(key: String, xz: Vector2, dt: float, now: Dictionary) -> Vector2:
	now[key] = xz
	return (xz - _prev[key]) / maxf(dt, 1e-3) if _prev.has(key) else Vector2.ZERO

var _list := []
var _list_frame := -1
func _scan(dt: float) -> Array:  # once per physics frame (bus / trolley speeds come from the change since the last scan)
	var f := Engine.get_physics_frames()
	if f != _list_frame:
		_list_frame = f
		_list = gather(dt)
	return _list

func is_active() -> bool:
	if p.get("parked") or p.mode == "plane" or not p.is_multiplayer_authority():
		return false
	var main := p.get_node_or_null("/root/Main")
	var ct = main.get("content") if main else null
	return not (ct and ct.get("riding") != null)

# Before the rider's own move: the vehicle carries her (position + turn).
func carry(dt: float):
	cooldown = maxf(0.0, cooldown - dt)
	_prev_y = p.global_position.y
	_prev_xz = Vector2(p.global_position.x,p.global_position.z)
	if ride_key == null:
		return
	if not is_active():
		_leave()
		return
	var v = _find(_scan(dt), ride_key)
	if v == null:
		_leave()
		return
	var w: Vector2 = to_world(ride_local, v.xz, v.yaw)
	# The car can fit beneath an overhang that its passenger cannot clear.
	# Slide the car out from under them instead of carrying them through a wall.
	var target := Vector3(w.x, v.base + v.top, w.y)
	if p.move_and_collide(target - p.global_position):
		_leave()
		return
	var dy := wrapf(v.yaw - ride_yaw, -PI, PI)
	p.rotation.y += dy
	ride_yaw = v.yaw

func _find(list: Array, key):
	for v in list:
		if v.key == key:
			return v
	return null

func _leave():
	ride_key = null
	p.on_roof = false

# After the rider's own move (before the Crowd push): land on a roof / keep standing, or detect a knock.
func after_move(dt: float):
	over_top = false
	if not is_active():
		if ride_key != null:
			_leave()
		return
	var list := _scan(dt)
	var pos := p.global_position
	var here := Vector2(pos.x, pos.z)
	var r: float = 0.35 if p.mode in ["walk", "jetpack"] else (0.8 if p.mode == "trishaw" else 0.5)
	var vy: float = p.velocity.y
	if ride_key != null:
		var v = _find(list, ride_key)
		if v == null:
			_leave()
		else:
			var l := to_local(here, v.xz, v.yaw)
			var roof: float = v.base + v.top
			var inside: bool = absf(l.x) <= v.half.x + EDGE and absf(l.y) <= v.half.y + EDGE
			if inside and pos.y <= roof + 0.3 and vy <= 0.5:
				ride_local = l
				ride_yaw = v.yaw
				p.global_position.y = roof
				p.velocity.y = 0.0
				over_top = true
				return
			_leave()  # stepped off the edge, or hopped up
	for v in list:
		var l := to_local(here, v.xz, v.yaw)
		var roof: float = v.base + v.top
		var half: Vector2 = v.half
		var inside: bool = absf(l.x) <= half.x + EDGE and absf(l.y) <= half.y + EDGE
		if inside and _prev_y >= roof - LAND_SLOP and pos.y <= roof + LAND_SLOP and vy <= 0.0:
			ride_key = v.key
			ride_local = l
			ride_yaw = v.yaw
			p.global_position.y = roof
			p.velocity.y = 0.0
			p.on_roof = true
			over_top = true
			landings += 1
			return
		if pos.y >= roof - 0.1 and absf(l.x) <= half.x + r and absf(l.y) <= half.y + r:
			over_top = true  # hopping over it: no side push
			continue
		# Only a step long enough to jump through a car is stopped dead. Everything else is left to Crowd.push_out: with her pace
		# taken away at every touch she could neither steer nor slide along the car, and stood there until she thought of backing up.
		if here.distance_squared_to(_prev_xz) > r * r and _prev_y < roof - 0.1 and overlaps_height(pos.y,v.base,v.top):
			var fraction := sweep_fraction(to_local(_prev_xz,v.xz,v.yaw),l,half+Vector2.ONE*r)
			if fraction < 1.0:
				here = _prev_xz.lerp(here,maxf(0.0,fraction-.001))
				p.global_position.x=here.x; p.global_position.z=here.y
				pos=p.global_position; l=to_local(here,v.xz,v.yaw)
				p.speed=0.0
		if cooldown > 0.0 or p.knock_t > 0.0 or not overlaps_height(pos.y, v.base, v.top):
			continue
		var q := Vector2(clampf(l.x, -half.x, half.x), clampf(l.y, -half.y, half.y))
		var e := l - q
		var dist := e.length()
		if dist >= r + 0.08:
			continue
		var fwd := fw_of(v.yaw)
		var front: bool = l.y > half.y - 0.15 and absf(l.x) < half.x + r * 0.6
		var rt := Vector2(-fwd.y, fwd.x)
		var n: Vector2 = fwd if front else (rt * signf(l.x if l.x != 0.0 else 1.0) if absf(l.x) - half.x > absf(l.y) - half.y else fwd * signf(l.y if l.y != 0.0 else 1.0))
		var pv := Vector2(p.velocity.x, p.velocity.z)
		var car_v: Vector2 = v.vel
		var closing: float = -((pv - car_v).dot(n))
		# b38: ONLY a moving vehicle's FRONT knocks: the rider is ahead of its nose (front arc), the vehicle drives
		# along its own forward vector (not reversing, not parked / stopped) and the relative velocity closes on her.
		# Side, rear, roof and parked / stopped contacts never knock; they stay the gentle Crowd push-out.
		var along: float = car_v.dot(fwd)
		if front and not v.get("parked", false) and along > FRONT_MIN_SPEED and closing > FRONT_MIN_CLOSING:
			knock(v, n)
			return

func knock(v: Dictionary, n: Vector2):
	hits += 1
	cooldown = KNOCK_CD
	var side := 1.0 if (to_local(Vector2(p.global_position.x, p.global_position.z), v.xz, v.yaw).x >= 0.0) else -1.0
	p.knock(n * 3.2, side)
	var audio:=p.get_node_or_null("/root/Audio")
	if p.knock_t>0.0 and audio and audio.has_method("rider_fall"): audio.rider_fall(p,0.0,true)
	var cr := p.get_node_or_null("/root/Crowd")
	if cr and cr.get("traffic") and cr.traffic.has_method("player_down"):
		cr.traffic.player_down(Vector2(p.global_position.x, p.global_position.z), 3.2, p.global_position.y)
	if v.has("car"):
		v.car.v = 0.0

# Segment against an expanded oriented footprint in local space. Starting
# inside is handled by ordinary nearest-face push-out, never by a teleport.
static func sweep_fraction(start: Vector2, finish: Vector2, half: Vector2) -> float:
	if absf(start.x)<=half.x and absf(start.y)<=half.y: return 1.0
	var delta:=finish-start
	var enter:=0.0
	var leave:=1.0
	for axis in 2:
		if absf(delta[axis])<.000001:
			if absf(start[axis])>half[axis]:return 1.0
			continue
		var a:=(-half[axis]-start[axis])/delta[axis]
		var b:=(half[axis]-start[axis])/delta[axis]
		enter=maxf(enter,minf(a,b));leave=minf(leave,maxf(a,b))
		if enter>leave:return 1.0
	return enter if enter>=0.0 and enter<=1.0 else 1.0
