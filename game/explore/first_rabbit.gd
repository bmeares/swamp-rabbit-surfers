extends Node3D
# The first minute, and a hello once every real day. A swamp rabbit hops out of the grass a little way ahead, waits until she
# has nearly reached it, and runs in front of her beside the middle of the trail. It looks back, follows the coins, and sits
# down where flowers grow until she comes (explore/trail_finds.gd). The very first time it leads as far as the start of its
# race (explore/race.gd); on other days it is off into the grass after two finds. She can follow or not: it is nothing one
# could ride into, it says nothing, and when she turns off it goes its own way. Story players meet it once their first evening
# at home is over. save.trail_finds: {rabbit: day of the last hello, met}
const ACTOR = preload("res://explore/rabbit_actor.gd")
const WAY = preload("res://explore/trail_way.gd")
const PARTY = preload("res://explore/party_pickup.gd")
const GRASS := 4.7             # m beside the middle: it comes out of the grass here
const NEAR := 1.45             # ... and runs here
const LEAP := .70              # s from one to the other
const TOP := 24.0              # m/s; whoever sprints gets past it
const SOON := 22.0             # m she has ridden before it shows up the first time
const LATER := 90.0            # ... on any other day
const ROW := [0.0, 1.6, 2.35, 1.6, 0.0]      # the arc of a row of coins (explore/trail_finds.gd)

var sec: Node
var main: Node
var rabbit: Node3D
var phase := ""                # "" | out | wait | lead | sit | home | go
var d := 0.0                   # m along the way
var off := 0.0                 # m beside the middle, to her right
var pace := 0.0
var _way := WAY.new()
var _side := 1.0
var _swap := 0.0               # s until it may change to her other side
var _t := 0.0
var _look := 0.0
var _ridden := 0.0
var _finds: Array = []         # what it is going to show her: [{d, hand, id, kind}]
var _end := INF                # where its race begins, the first time
var _road := INF               # the next street on its way
var _lost := 0.0
var _still := 0.0
var _again := 0
var _glance := 3.0
var _met := false              # she has been close to it this time

func _ready():
	name = "FirstRabbit"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rabbit = ACTOR.new()
	rabbit.main = main
	rabbit.visible = false
	add_child(rabbit)

func _process(dt: float):
	var p: Node3D = main.me()
	if p == null or main.get_node_or_null("World") == null or main.travel_pending or PARTY.suspended(main) or (main.lifestyle and main.lifestyle.inside):
		_vanish()
		return
	if phase != "":
		_play(p, dt)
		return
	_look -= dt
	if _look > 0.0: return
	_look = .25
	_watch(p)

# --- when it comes -----------------------------------------------------------------------------------------------------------
func _may(p: Node3D) -> bool:
	if not sec.can_collect(p) or p.parked or p.mode == "car": return false
	var content: Node = main.content
	if content == null or not content.is_free_exploration(): return false
	return main.free_play() or (content.quest_completed("q_mike_pizza") and not content.first_hour.visit.due())

func _watch(p: Node3D):
	var v := Vector2(p.velocity.x, p.velocity.z)
	if v.length() < 2.0 or not _may(p): return
	_ridden += v.length() * .25
	var f: Dictionary = sec.finds.state()
	var first := not bool(f.get("met", false))
	if _ridden < (SOON if first else LATER) or (not first and str(f.get("rabbit", "")) == sec.daily_key()): return
	_ridden = 0.0
	_come(p, v.normalized(), v.length(), first)

func _come(p: Node3D, dir: Vector2, v: float, first: bool):
	if sec.race.phase != "idle" or not _way.lay(main, Vector2(p.global_position.x, p.global_position.z), dir, 900.0) or _way.length < 170.0: return
	var spot := _meadow(clampf(6.0 + v * 1.35, 13.0, 26.0))
	if spot.is_empty(): return
	_finds = sec.finds.ahead(_way, spot[0] + 16.0, _way.length - 40.0)
	_end = INF
	if first and sec.race.ready_for_company():
		var start: Array = sec.race.seat()
		var at := _way.where(start[0], true)
		if _way.away < 4.5 and at > spot[0] + 60.0 and at < _way.length - 5.0 and _way.heading(at).dot(start[1]) > .5: _end = at
	if is_finite(_end): _finds = _finds.filter(func(f): return f.d < _end - 14.0)
	else: _finds = _finds.slice(0, 2)
	if _finds.is_empty() and not is_finite(_end): return
	_way.where(Vector2(p.global_position.x, p.global_position.z), true)
	_again = 0
	_met = false
	_lost = 0.0
	_still = 0.0
	sec.race.out = true
	_out_of_the_grass(spot)

# Open grass beside the trail from `from` metres on: [m along, hand].
func _meadow(from: float) -> Array:
	for on: float in [0.0, 6.0, 12.0, 18.0]:
		for hand: float in [_side, -_side]:
			if from + on < _way.length - 8.0 and _open(from + on, hand): return [from + on, hand]
	return []

func _open(at: float, hand: float) -> bool:
	var world: Node = main.get_node("World")
	var middle := _way.at(at)
	var q := middle + _way.heading(at).orthogonal() * -hand * GRASS
	var y: float = world.ground_y(middle, true)
	if absf(world.terrain.height(q.x, q.y) - y) > .9 or world.in_carriageway(q, 1.5) or world.in_carriageway(middle, 2.0): return false
	var swim: Node = get_node("/root/Interact").get("swim") if has_node("/root/Interact") else null
	if swim and swim.water_at(q).depth > 0.0: return false
	var ray := PhysicsRayQueryParameters3D.create(Vector3(middle.x, y + .9, middle.y), Vector3(q.x, y + .7, q.y))
	ray.exclude = PARTY.riders(main).map(func(r): return r.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _out_of_the_grass(spot: Array):
	d = spot[0]
	_side = spot[1]
	off = _side * GRASS
	pace = 0.0
	phase = "out"
	_t = 0.0
	_road = INF
	var across := _way.heading(d).orthogonal() * _side
	rabbit.put(_place(), across)
	rabbit.visible = true
	rabbit.rustle()

func _place() -> Vector2: return _way.at(d) - _way.heading(d).orthogonal() * off

# --- what it does -------------------------------------------------------------------------------------------------------------
func _play(p: Node3D, dt: float):
	var here := Vector2(p.global_position.x, p.global_position.z)
	var hers := _way.where(here)
	var v := maxf(0.0, Vector2(p.velocity.x, p.velocity.z).dot(_way.heading(hers)))
	var lead := d - hers
	_t += dt
	_look -= dt
	if _look <= 0.0:
		_look = .2
		_road = _next_road()
		if phase in ["wait", "lead", "sit"]: _company(p, lead, v)
	if _way.away > 70.0:
		_vanish()
		return
	if absf(lead) < 9.0: _met = true
	var face := Vector2.ZERO           # where it sits facing
	var want := 0.0
	var beside := _clear_of_her(p, here, dt) if phase in ["lead", "home"] else _side * NEAR
	rabbit.hungry = false
	rabbit.curious = Vector3.INF
	match phase:
		"out":
			var u := clampf(_t / LEAP, 0.0, 1.0)
			off = _side * lerpf(GRASS, NEAR, u)
			beside = off
			if u >= 1.0: _go_on("wait")
		"wait":
			rabbit.curious = p.global_position + Vector3.UP * 1.3
			face = _way.heading(d).rotated(-_side * .9)
			if lead < 4.6 + .18 * v: _go_on("lead")
		"lead", "home": want = _run(p, v, lead)
		"sit":
			rabbit.curious = p.global_position + Vector3.UP * 1.3
			beside = off
			face = _way.heading(d).rotated(float(_finds[0].hand) * .9)
			if lead < 2.4 or not _there(_finds[0]):
				_finds.pop_front()
				_go_on("lead")
		"go":
			beside = _side * (GRASS + 1.6)
			want = 3.0
			if absf(off) > GRASS + .9:
				rabbit.rustle()
				_farewell()
				return
	if phase == "": return
	if phase == "lead" and not _finds.is_empty(): beside = _toward(beside)
	elif phase == "lead" and _end - d < 30.0: beside = sec.race.HAND * sec.race.BESIDE
	pace = move_toward(pace, want, dt * (36.0 if want > pace else 30.0))
	var was := Vector2(rabbit.global_position.x, rabbit.global_position.z)
	d = clampf(d + pace * dt, 0.0, _way.length)
	if phase != "out": off = move_toward(off, beside, dt * (7.0 if phase == "go" else .8 + .38 * pace))
	var now := _place()
	var moved := now - was
	var fast := moved.length() / maxf(dt, .001)
	rabbit.step(now, moved if fast > .5 else face, fast, dt)

# The picture is taken from behind her, and the trail bends: it runs where her back does not hide it.
func _clear_of_her(p: Node3D, here: Vector2, dt: float) -> float:
	var her_way := Vector2(-p.global_basis.z.x, -p.global_basis.z.z).normalized()
	var middle := -(_way.at(d) - here).dot(her_way.orthogonal())       # the middle of the trail beside it, to the right of her line
	_swap -= dt
	if _swap <= 0.0 and absf(middle + _side * NEAR) < 1.1 and absf(middle - _side * NEAR) > 1.7:
		_side = -_side
		_swap = 2.5
	return _side * clampf(1.6 - middle * _side, NEAR, 2.6)

func _go_on(to: String):
	phase = to
	_t = 0.0

# In front of her: never far, never under her wheels. m/s it wants to run.
func _run(p: Node3D, v: float, lead: float) -> float:
	var ahead := 3.7 + .11 * v
	var want := v + (ahead - lead) * 2.2
	if v < .8 and lead > ahead - .8:          # she has stopped: so does the rabbit
		want = 0.0
		rabbit.hungry = _t > 3.0 and fmod(_t, 9.0) > 4.0
		if not rabbit.hungry: rabbit.curious = p.global_position + Vector3.UP * 1.3
	elif pace > 1.0:
		_glance -= get_process_delta_time()
		if _glance < .9: rabbit.curious = p.global_position + Vector3.UP * 1.3
		if _glance <= 0.0: _glance = randf_range(3.5, 6.5)
	var goal := INF
	if phase == "lead":
		while not _finds.is_empty() and (d > _finds[0].d + 12.0 or not _there(_finds[0])): _finds.pop_front()
		if not _finds.is_empty() and _finds[0].kind == "flowers": goal = _finds[0].d + 2.6
		elif _finds.is_empty(): goal = _end
		if _finds.is_empty() and not is_finite(_end): _go_on("home")
	if goal - d < 36.0:                        # there is something: it hurries on and sits down beside it
		want = minf(maxf(v + 4.0, 8.0), sqrt(maxf(0.0, 2.0 * 16.0 * (goal - d))))
		if goal - d < .12:
			if _finds.is_empty(): _at_the_race()
			else: _go_on("sit")
			return 0.0
	if _road - d < 14.0:                       # a street: it waits for her at the curb, and for the cars
		if _road - d > 1.4 and (lead > 7.0 + .2 * v or _car_near()): want = minf(want, sqrt(maxf(0.0, 2.0 * 16.0 * (_road - 1.5 - d))))
		else: want = maxf(want, 9.0)
	if phase == "home" and _t > 1.2 and lead > 4.0 and _open(d + 1.0, _side): _go_on("go")
	elif phase == "home" and _t > 14.0: _go_on("go")
	return clampf(want, 0.0, TOP)

# A row of coins swings out and back again, and it runs right along it.
func _toward(beside: float) -> float:
	var find: Dictionary = _finds[0]
	var on: float = (d - find.d) / 4.2 + 2.0
	if find.kind == "flowers": return find.hand * 1.75 if find.d - d < 16.0 else beside
	if on < -2.0 or on > 6.0: return beside
	var i := clampf(on, 0.0, 3.999)
	return find.hand * maxf(.5, lerpf(ROW[int(i)], ROW[int(i) + 1], fmod(i, 1.0)))

func _there(find: Dictionary) -> bool: return not sec.finds.taken(find.id)

# The next street within a few metres, looked for five times a second.
func _next_road() -> float:
	var world: Node = main.get_node("World")
	if _road < d and world.in_carriageway(_way.at(d), .6):
		var crowd := get_node_or_null("/root/Crowd")
		if crowd and crowd.get("traffic"): crowd.traffic.player_down(_place(), .5, rabbit.global_position.y)      # nobody drives over a rabbit here
		return _road
	for i in 9:
		if world.in_carriageway(_way.at(d + 1.0 + i * 1.6), .6): return d + 1.0 + i * 1.6
	return INF

func _car_near() -> bool:
	var crowd := get_node_or_null("/root/Crowd")
	if crowd == null or not crowd.get("traffic"): return false
	var at := _way.at(_road + 2.5)
	return crowd.traffic.cars.any(func(car): return car.xz.distance_squared_to(at) < 200.0 and absf(float(car.get("v", 0.0))) > .5)

# Is she still with it? Five times a second.
func _company(p: Node3D, lead: float, v: float):
	_lost = _lost + .2 if _way.away > 11.0 or lead > 48.0 else 0.0
	_still = _still + .2 if Vector2(p.velocity.x, p.velocity.z).length() < .5 else 0.0
	if _lost > 3.0 or _still > 75.0: _go_on("home" if absf(lead) < 60.0 else "go")
	elif lead < -9.0:                          # she was faster: it is there again further on
		var hers := d - lead
		var spot := _meadow(hers + clampf(8.0 + v * 1.6, 18.0, 40.0)) if _again < 3 else []
		if spot.is_empty():
			if _again >= 3 or lead < -60.0: _farewell()
			return
		_again += 1
		while not _finds.is_empty() and _finds[0].d < spot[0] + 6.0: _finds.pop_front()
		if _finds.is_empty() and _end < spot[0] + 20.0: _farewell()
		else: _out_of_the_grass(spot)

# --- how it leaves --------------------------------------------------------------------------------------------------------------
# The place where its race begins: the rabbit that sits there from now on is this one.
func _at_the_race():
	sec.race.welcome(rabbit)
	_farewell()

func _farewell():
	if _met:
		var f: Dictionary = sec.finds.state()
		f.met = true
		f.rabbit = sec.daily_key()
		sec.commit(sec.st())
	_vanish()

func _vanish():
	if phase == "": return
	phase = ""
	_finds = []
	_ridden = 0.0
	rabbit.visible = false
