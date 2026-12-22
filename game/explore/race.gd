extends Node3D
# Race the Swamp Rabbit. It sits beside the middle of the Swamp Rabbit Trail between Unity Park and downtown and looks up when
# she comes. Three thumps of a hind foot, and both are off to a gold ring 420 m on; whoever rolls up gets a flying start. It
# stays close to her: first a little in front, toward the end a little behind, and never slower than a good sprint on foot.
# Whoever is there first, it sits down at the ring, and the way back is the next race. The first win has an ending of its own
# (interact/outing_end.gd). Leaving the trail calls it off. State: save.secrets.race {wins, best}.
const GLINT = preload("res://explore/glint.gd")
const DIFF = preload("res://content/difficulty.gd")  # b39: a quicker rabbit and a bigger prize on Medium / Hard
const ACTOR = preload("res://explore/rabbit_actor.gd")
const PARTY = preload("res://explore/party_pickup.gd")
const GUARD = preload("res://party/input_guard.gd")
const FX = preload("res://content/handwork/fx.gd")
const HAND := 1.0              # it keeps to the right,
const BESIDE := 1.45           # this far from the middle
const THUMPS := [.45, 1.15, 1.85]
const OFF := 2.35              # s after the start: they run
const RING := 6.0              # m
const ROLLING := 4.0           # m/s: whoever comes along that fast does not stop for the start

var sec: Node
var main: Node
var cfg: Dictionary = {}
var path := PackedVector3Array()
var cum := PackedFloat32Array()
var start := Vector3.INF
var length_m := 0.0
var phase := "idle"            # idle | count | run | done
var t := 0.0
var s := 0.0                   # the rabbit's distance along the path
var out := false               # it is somewhere along the trail with her (explore/first_rabbit.gd)
var rabbit: Node3D
var ring: Node3D
var _pace := 0.0
var _thumps := 0
var _turned := false           # the next race goes back the other way
var _built := false
var _look := 0.0

func _ready():
	name = "SwampRabbitRace"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cfg = sec.data.race
	start = Vector3(float(cfg.start[0]), 0.0, float(cfg.start[1]))
	rabbit = ACTOR.new()
	rabbit.main = main
	rabbit.visible = false
	add_child(rabbit)
	_make_ring()

# The SRT polyline nearest the start (world.json trail lines listed in "srt"), from there along the longer way.
func build_path() -> bool:
	var wj: Dictionary = main.wj
	var q := Vector2(start.x, start.z)
	var best_line := []
	var best_i := -1
	var best_d := INF
	var best_c := Vector2.ZERO
	for li in wj.get("srt", []):
		var line: Array = wj.trail[int(li)]
		for i in range(1, line.size()):
			var c := Geometry2D.get_closest_point_to_segment(q, Vector2(line[i - 1][0], line[i - 1][1]), Vector2(line[i][0], line[i][1]))
			var d := c.distance_to(q)
			if d < best_d:
				best_d = d
				best_line = line
				best_i = i
				best_c = c
	if best_i < 0 or best_d > 60.0: return false
	var fwd := [best_c]
	var back := [best_c]
	for i in range(best_i, best_line.size()): fwd.append(Vector2(best_line[i][0], best_line[i][1]))
	for i in range(best_i - 1, -1, -1): back.append(Vector2(best_line[i][0], best_line[i][1]))
	var want := float(cfg.length_m)
	_extend(fwd, best_line, want)
	_extend(back, best_line, want)
	var pts: Array = fwd if _len(fwd) >= _len(back) else back
	path = PackedVector3Array()
	cum = PackedFloat32Array()
	var run := 0.0
	path.append(main.ground(pts[0]))
	cum.append(0.0)
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg := a.distance_to(b)
		var k := 1
		var steps := maxi(1, ceili(seg / 4.0))
		while k <= steps and run < want:
			var c := a.lerp(b, float(k) / steps)
			run += seg / steps
			path.append(main.ground(c))
			cum.append(run)
			k += 1
		if run >= want: break
	length_m = run
	start = path[0]
	_built = path.size() > 2
	return _built

# The trail is split into many OSM ways: carry on along the one that starts (or ends) where this one stops.
func _extend(pts: Array, from_line: Array, want: float):
	var used := [from_line]
	var guard := 0
	while _len(pts) < want and guard < 20:
		guard += 1
		var tip: Vector2 = pts[pts.size() - 1]
		var next := []
		for li in main.wj.get("srt", []):
			var line: Array = main.wj.trail[int(li)]
			if line in used or line.size() < 2: continue
			if Vector2(line[0][0], line[0][1]).distance_to(tip) < 4.0:
				next = line
			elif Vector2(line[line.size() - 1][0], line[line.size() - 1][1]).distance_to(tip) < 4.0:
				next = line.duplicate()
				next.reverse()
			if not next.is_empty():
				used.append(line)
				break
		if next.is_empty(): return
		for i in range(1, next.size()): pts.append(Vector2(next[i][0], next[i][1]))

static func _len(pts: Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()): l += pts[i - 1].distance_to(pts[i])
	return l

func at(d: float) -> Array:  # [position, heading Vector3]
	d = clampf(d, 0.0, length_m)
	var i := cum.bsearch(d)
	i = clampi(i, 1, cum.size() - 1)
	var u := (d - cum[i - 1]) / maxf(0.001, cum[i] - cum[i - 1])
	var dir := path[i] - path[i - 1]
	return [path[i - 1].lerp(path[i], u), Vector3(dir.x, 0.0, dir.z).normalized()]

func end_pos() -> Vector3:
	return path[path.size() - 1] if _built else Vector3.INF

# Where the rabbit waits: the middle of the trail beside it, and which way the race goes.
func seat() -> Array:
	var a := at(0.0)
	return [Vector2(a[0].x, a[0].z), Vector2(a[1].x, a[1].z)]

func ready_for_company() -> bool: return _built and phase == "idle" and not _turned

# The one that has come along with her sits down here and stays (explore/first_rabbit.gd).
func welcome(other: Node3D):
	out = false
	rabbit.visible = true
	rabbit.global_transform = other.global_transform
	_sit(0.0, 10.0)

func prompt_for(p: Node3D):
	if phase == "idle" and _built and rabbit.visible and p.global_position.distance_to(rabbit.global_position) < 12.0:
		sec.offer("F to race it back" if _turned else "F to race the Swamp Rabbit", start_race)

func start_race():
	if GUARD.competition_active(main): return
	if not _built or phase != "idle": return
	t = 0.0
	s = 0.0
	_pace = 0.0
	_thumps = 0
	out = false
	rabbit.visible = true
	ring.visible = true
	ring.global_position = end_pos()
	var rolling: bool = _first_of_them()[1] > ROLLING
	phase = "run" if rolling else "count"
	if rolling:                        # a flying start: it jumps up and is off beside her
		_pace = 6.0
		_thump()
	main.msg = "Off to the gold ring!" if rolling else "Three thumps, and off to the gold ring."

func _process(dt: float):
	if GUARD.competition_active(main): return
	var p: Node3D = main.me()
	if p == null or main.get_node_or_null("World") == null or not main.world_ready: return
	if not _built and not build_path(): return
	_look -= dt
	if phase == "idle":
		if _look <= 0.0:
			_look = .25
			_settle(PARTY.nearest_xz(main, Vector2(start.x, start.z)))
		if rabbit.visible: _sit(0.0, dt)
		return
	t += dt
	match phase:
		"count":
			_sit(0.0, dt)
			if _thumps < THUMPS.size() and t >= THUMPS[_thumps]: _thump()
			if t >= OFF:
				phase = "run"
				t = 0.0
				main.msg = "Go!"
		"run":
			var her := _first_of_them()
			_pace = move_toward(_pace, _wanted(her[0], her[1]), dt * 26.0)
			s = minf(s + _pace * dt, length_m)
			_run(dt)
			if her[2] != null and her[2].global_position.distance_to(end_pos()) < RING: _finish(true, her[2])
			elif s >= length_m: _finish(false, p)
			elif p.global_position.distance_to(rabbit.global_position) > 80.0:
				_over(false)
				main.msg = "The rabbit hopped back to wait for you."
		"done":
			if s > .5 and s < length_m:       # it is no spoilsport and comes in after her
				_pace = maxf(_pace, 9.0)
				s = minf(s + _pace * dt, length_m)
				_run(dt)
			elif s >= length_m: _sit(length_m, dt)
			if t > 3.0 and (s <= .5 or s >= length_m): _rest()
	ring.rotation.y += dt * .6

# --- the rabbit ---------------------------------------------------------------------------------------------------------------
func _seat_at(d: float) -> Array:
	var a := at(d)
	return [Vector2(a[0].x - a[1].z * HAND * BESIDE, a[0].z + a[1].x * HAND * BESIDE), Vector2(a[1].x, a[1].z)]

# Half turned to the trail, looking at whoever comes.
func _sit(d: float, dt: float):
	var a := _seat_at(d)
	var near: Node3D = null
	for r in PARTY.riders(main):
		if near == null or r.global_position.distance_squared_to(rabbit.global_position) < near.global_position.distance_squared_to(rabbit.global_position): near = r
	var far := near.global_position.distance_to(rabbit.global_position) if near else INF
	rabbit.curious = near.global_position + Vector3.UP * 1.3 if far < 32.0 else Vector3.INF
	rabbit.hungry = far > 14.0 and phase == "idle"
	rabbit.step(a[0], a[1].rotated(-.6 * HAND), 0.0, dt)

func _run(dt: float):
	var a := _seat_at(s)
	rabbit.curious = main.me().global_position + Vector3.UP * 1.3 if fmod(t, 5.0) > 4.1 else Vector3.INF
	rabbit.step(a[0], a[1], _pace, dt)

# It is only drawn while somebody can see it, and takes its place again when nobody does.
func _settle(far: float):
	if out and far > 70.0 and sec.first.phase == "": out = false
	if _turned and far > 500.0: _turn()
	var there := not out and far < 160.0
	if there and not rabbit.visible:
		var a := _seat_at(0.0)
		rabbit.put(a[0], a[1])
	rabbit.visible = there

# A hind foot on the ground, the way they do it.
func _thump():
	_thumps += 1
	FX.dust(self, rabbit.global_position)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("step_grass_%d" % _thumps, rabbit.global_position, 5.0, .62)
	for r in PARTY.riders(main):
		if r.get("rumble") and r.global_position.distance_to(rabbit.global_position) < 40.0: r.rumble.give("bump", .4)

# How far along the way the foremost of them is, and how fast: [m, m/s, rider].
func _first_of_them() -> Array:
	var best := [0.0, 0.0, null]
	for r in PARTY.riders(main):
		var q := Vector2(r.global_position.x, r.global_position.z)
		var gap := INF
		var on := 0.0
		for i in range(1, path.size()):
			var a := Vector2(path[i - 1].x, path[i - 1].z)
			var c := Geometry2D.get_closest_point_to_segment(q, a, Vector2(path[i].x, path[i].z))
			if c.distance_squared_to(q) >= gap: continue
			gap = c.distance_squared_to(q)
			on = cum[i - 1] + a.distance_to(c)
		if best[2] == null or on > best[0]: best = [on, Vector2(r.velocity.x, r.velocity.z).length(), r]
	return best

# A little in front of her at first, then beside her, and behind her at the ring.
func _wanted(hers: float, v: float) -> float:
	var slowest: float = DIFF.race_speed(main, float(cfg.speed))
	var ahead := lerpf(7.0, -4.5 / pow(slowest / float(cfg.speed), 6.0), smoothstep(.12, .90, hers / maxf(length_m, 1.0)))
	return clampf(v + (hers + ahead - s) * .9, slowest, 24.0)

# --- how it ends ----------------------------------------------------------------------------------------------------------------
func _finish(won: bool, p: Node3D):
	var time := t
	_over(true)
	if not won:
		main.msg = "The rabbit got there first. It looks pleased with itself."
		return
	var g: Dictionary = sec.state().race
	var first := int(g.get("wins", 0)) == 0
	g.wins = int(g.get("wins", 0)) + 1
	var best := float(g.get("best", 0.0))
	g.best = time if best <= 0.0 else minf(best, time)
	var prize := DIFF.bucks(main, int(cfg.prize_first) if first else int(cfg.prize_again))
	sec.pay(prize, "You beat the Swamp Rabbit!")
	PARTY.announce(main, p, "the gold ring first")
	var ex: Node = sec.explore()
	if ex and ex.minigames: ex.minigames.adventure("rabbit_race", "+%d Rabbit Bucks" % prize, _once_more, "F to race it back")

func _once_more():
	if phase == "done":
		s = length_m      # perhaps it was still on its last few meters
		_rest()
	start_race()

func _over(there: bool):
	phase = "done"
	t = 0.0
	if not there:
		s = 0.0
		rabbit.rustle()
		rabbit.visible = false
		out = true
	FX.stars(self, ring.global_position + Vector3.UP * 2.2)
	ring.visible = false

# Ready for the next one: from the ring back to where this one began.
func _rest():
	phase = "idle"
	t = 0.0
	if s >= length_m: _turn()
	s = 0.0

func _turn():
	_turned = not _turned
	path.reverse()
	cum[0] = 0.0
	for i in range(1, path.size()): cum[i] = cum[i - 1] + Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	length_m = cum[cum.size() - 1]
	start = path[0]

func _make_ring():
	ring = Node3D.new()
	ring.name = "FinishRing"
	add_child(ring)
	var tor := TorusMesh.new()
	tor.inner_radius = 1.9
	tor.outer_radius = 2.15
	tor.rings = 24
	tor.ring_segments = 6
	GLINT._part(ring, tor, Vector3.UP * 2.2, GLINT.gold_mat(1.4), Vector3(90, 0, 0))
	GLINT.beam(ring, Vector3.ZERO, Color(1.0, 0.8, 0.35), 18.0, 500.0)
	GLINT.star(ring, Vector3.UP * 4.6, Color(1.0, 0.85, 0.45), 600.0, 0.8)
	ring.visible = false

# The golden rabbit of the day (explore/secrets.gd): a seated cottontail of primitive spheres, ~0.5 m long at scale 1 (faces -Z).
static func rabbit_parts(parent: Node3D, fur: Material, tail: Material, scale := 1.0):
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	sp.radial_segments = 10
	sp.rings = 6
	var k := scale
	GLINT._part(parent, sp, Vector3(0, 0.17, 0.04) * k, fur, Vector3(-10, 0, 0), Vector3(0.28, 0.3, 0.42) * k)
	GLINT._part(parent, sp, Vector3(0, 0.33, -0.17) * k, fur, Vector3.ZERO, Vector3(0.19, 0.18, 0.21) * k)
	for sx in [-1.0, 1.0]:  # b35 integration: two ears splayed in a V (they read as one from the side before)
		GLINT._part(parent, sp, Vector3(0.075 * sx, 0.52, -0.11) * k, fur, Vector3(12, 14 * sx, -22 * sx), Vector3(0.06, 0.24, 0.03) * k)
		GLINT._part(parent, sp, Vector3(0.077 * sx, 0.515, -0.124) * k, GLINT.flat_mat(Color("e8a7a0")), Vector3(12, 14 * sx, -22 * sx), Vector3(0.032, 0.17, 0.012) * k)
		GLINT._part(parent, sp, Vector3(0.07 * sx, 0.36, -0.25) * k, GLINT.flat_mat(Color("1b1410")), Vector3.ZERO, Vector3(0.03, 0.03, 0.03) * k)
		GLINT._part(parent, sp, Vector3(0.09 * sx, 0.05, 0.12) * k, fur, Vector3.ZERO, Vector3(0.09, 0.08, 0.2) * k)
	GLINT._part(parent, sp, Vector3(0, 0.2, 0.27) * k, tail, Vector3.ZERO, Vector3(0.1, 0.1, 0.1) * k)
