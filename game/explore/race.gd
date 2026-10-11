extends Node3D
# b35 Race the Swamp Rabbit: a quick brown rabbit sits on the Swamp Rabbit Trail between Hampton Station and the
# Swamp Rabbit Cafe. F starts a race to a gold ring 420 m up the trail; it hops along at a steady pace (beatable on
# foot with a good sprint, easy on wheels, so it is a good reason to pick the bike). First win pays a prize, later
# wins a small tip and a best time. Leaving the trail (80 m from the rabbit) calls it off. State: save.secrets.race.
const GLINT = preload("res://explore/glint.gd")
const DIFF = preload("res://content/difficulty.gd")  # b39: a quicker rabbit and a bigger prize on Medium / Hard
const FUR := Color("7b6248")
const BELLY := Color("cbb69a")

var sec: Node
var main: Node
var cfg: Dictionary = {}
var path := PackedVector3Array()
var cum := PackedFloat32Array()
var start := Vector3.INF
var length_m := 0.0
var phase := "idle"   # idle | count | run | done
var t := 0.0
var s := 0.0          # the rabbit's distance along the path
var rabbit: Node3D
var ring: Node3D
var _count_shown := -1
var _built := false

func _ready():
	name = "SwampRabbitRace"
	cfg = sec.data.race
	var a: Array = cfg.start
	start = Vector3(float(a[0]), 0.0, float(a[1]))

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

func prompt_for(p: Node3D):
	if not _built or phase != "idle" or rabbit == null: return
	if p.global_position.distance_to(rabbit.global_position) < 4.0:
		sec.offer("F: race the Swamp Rabbit", start_race)

func start_race():
	if preload("res://party/input_guard.gd").competition_active(main): return
	if not _built or phase != "idle": return
	phase = "count"
	t = 0.0
	s = 0.0
	_count_shown = -1
	sec.toast(cfg.name, "To the gold ring", "%s up the trail. %s" % [preload("res://ui/units.gd").distance(length_m), cfg.line], 3.0)
	_make_ring()

func _process(dt: float):
	if preload("res://party/input_guard.gd").competition_active(main): return
	var p: Node3D = main.me()
	if p == null or main.get_node_or_null("World") == null: return
	var near := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length() < 500.0
	if not _built:
		if near: build_path()
		return
	if phase == "idle" and not near:
		if rabbit: rabbit.queue_free()
		rabbit = null
		if _shadow: _shadow.queue_free()
		_shadow = null
		return
	if rabbit == null:
		rabbit = Node3D.new()
		rabbit.name = "SwampRabbit"
		add_child(rabbit)
		var b := Node3D.new()
		b.name = "Body"
		rabbit.add_child(b)
		rabbit_parts(b, GLINT.flat_mat(FUR), GLINT.flat_mat(Color("f2ece0")), 1.3)
		for m: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_shadow = blob_shadow(self)
		GLINT.star(rabbit, Vector3.UP * 1.1, Color(0.95, 0.9, 0.7), 120.0, 0.35)
	t += dt
	match phase:
		"idle":
			var a := at(0.0)
			_place(a[0], a[1], fmod(t, 2.4) < 0.35, fmod(t, 2.4) / 0.35)
		"count":
			var n := 3 - int(t)
			if n != _count_shown and n > 0:
				_count_shown = n
				main.msg = "Race the Swamp Rabbit · %d" % n
			var a := at(0.0)
			_place(a[0], a[1], false, 0.0)
			if t >= 3.0:
				phase = "run"
				t = 0.0
				main.msg = "Go!"
		"run":
			s += DIFF.race_speed(main, float(cfg.speed)) * dt
			var a := at(s)
			_place(a[0], a[1], true, fmod(t * 2.6, 1.0))
			if p.global_position.distance_to(end_pos()) < 6.0:
				_finish(true, p)
			elif s >= length_m:
				_finish(false, p)
			elif p.global_position.distance_to(rabbit.global_position) > 80.0:
				phase = "done"
				t = 0.0
				main.msg = "The swamp rabbit lost you. It hops back to the start."
		"done":
			if t > 3.0:
				phase = "idle"
				t = 0.0
				if ring: ring.queue_free()
				ring = null
	if ring:
		ring.rotation.y += dt * 0.6

# b35 integration: the rabbit sits on the real surface (one ray down onto the trail deck / ground, not the path's
# baked terrain height), with a soft blob shadow that shrinks as it rises, and a proper hop: crouch, stretch and pitch
# nose-up on take-off, nose-down coming in, a squash on landing.
var _shadow: MeshInstance3D
func _place(pos: Vector3, dir: Vector3, hopping: bool, u: float):
	var ground := pos
	var space := rabbit.get_world_3d().direct_space_state if rabbit.is_inside_tree() else null
	if space:
		var rq := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos + Vector3.DOWN * 1.5)
		var me: Node3D = main.me()
		if me is CollisionObject3D: rq.exclude = [(me as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(rq)
		if not hit.is_empty(): ground = hit.position
	var lift := 0.45 * sin(u * PI) if hopping else 0.0
	rabbit.global_position = ground + Vector3.UP * lift
	if dir.length() > 0.1:
		rabbit.rotation.y = atan2(-dir.x, -dir.z)
	var body: Node3D = rabbit.get_node_or_null("Body")
	if body:
		var squash := 0.0
		if hopping and (u < 0.12 or u > 0.9): squash = 1.0 - absf(u - (0.0 if u < 0.5 else 1.0)) / 0.12
		var stretch := sin(u * PI) if hopping else 0.0
		body.scale = Vector3(1.0 + 0.12 * squash - 0.05 * stretch, 1.0 - 0.18 * squash + 0.12 * stretch, 1.0 + 0.1 * stretch)
		body.rotation.x = (0.32 * cos(u * PI)) if hopping else 0.0  # +X pitch lifts the nose (-Z) on the way up
	if _shadow:
		_shadow.global_position = ground + Vector3.UP * 0.03
		var k := 1.0 - 0.45 * clampf(lift / 0.45, 0.0, 1.0)
		_shadow.scale = Vector3(k, 1.0, k)
		_shadow.rotation.y = rabbit.rotation.y
		(_shadow.material_override as StandardMaterial3D).albedo_color.a = 0.42 * k

static func blob_shadow(parent: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var quad := PlaneMesh.new()  # flat on the ground, a soft radial falloff (works without real shadows: mobile / web)
	quad.size = Vector2(0.95, 1.15)
	m.mesh = quad
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.05, 0.04, 0.03, 0.42)
	mat.albedo_texture = tex
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.name = "BlobShadow"
	parent.add_child(m)
	return m

func _finish(won: bool, p: Node3D):
	phase = "done"
	var time := t
	t = 0.0
	if not won:
		main.msg = "The swamp rabbit wins! Try a bike, or a better sprint."
		return
	var g: Dictionary = sec.state().race
	var first := int(g.get("wins", 0)) == 0
	g.wins = int(g.get("wins", 0)) + 1
	var best := float(g.get("best", 0.0))
	g.best = time if best <= 0.0 else minf(best, time)
	var prize := DIFF.bucks(main, int(cfg.prize_first) if first else int(cfg.prize_again))
	sec.pay(prize, "You beat the Swamp Rabbit in %.1f s! +%d Rabbit Bucks" % [time, prize])
	sec.toast(cfg.name, "You win!", "%.1f s · best %.1f s" % [time, float(g.best)], 4.0)
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("quest_complete", null, -4.0)

func _make_ring():
	if ring: ring.queue_free()
	ring = Node3D.new()
	ring.name = "FinishRing"
	add_child(ring)
	ring.global_position = end_pos()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.9
	tor.outer_radius = 2.15
	tor.rings = 24
	tor.ring_segments = 6
	GLINT._part(ring, tor, Vector3.UP * 2.2, GLINT.gold_mat(1.4), Vector3(90, 0, 0))
	GLINT.beam(ring, Vector3.ZERO, Color(1.0, 0.8, 0.35), 18.0, 500.0)
	GLINT.star(ring, Vector3.UP * 4.6, Color(1.0, 0.85, 0.45), 600.0, 0.8)

# A seated cottontail of primitive spheres, ~0.5 m long at scale 1 (rider faces -Z).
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
