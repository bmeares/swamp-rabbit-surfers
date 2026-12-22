# Ambient life (Codex game/assets/v2/wildlife/, small fixed pools around the player, re-targeted once a second):
#  birds (blue jay, cardinal, mockingbird): up to 24 perched in willow oaks / red maples within 60 m, short
#    hops between trees, most at dawn, none at night; Audio plays single calls from the nearest perched birds;
#  mallards: floating on the Reedy (drifting downstream) and Furman lake;
#  great blue herons: one per 400 m of river in the shallows, take off when the player comes within 8 m;
#  grey squirrels: in parks, run up the nearest tree when approached;
#  dog walkers: 25% of walking NPCs (by id; build 3, was 10%) get a dog on a leash that trots to keep up and sits with them;
#  butterflies: over wildflowers in spring and summer by day;
#  swamp rabbits: a small procedural rabbit (no Codex glb yet) on the grass above the Reedy's banks at dawn, dusk and
#    night, nibbling, hopping off when the player comes within 6 m;
#  sliders: Codex turtle_on_log basking at the Reedy's edge and on Furman lake on warm days;
#  white-tailed deer (does and a buck; external CC0, Quaternius Ultimate Animated Animals): dawn and dusk, grazing on
#    open ground at a forest edge away from town (Paris Mountain, Furman, the upper trail), alert at 30 m, bound off at 18 m;
#  red fox (same pack): at night, trotting the trail edge outside town, off into the brush at 15 m.
# SPECIES is the wildlife journal's page (ui/journal.gd); sightable() feeds interact/sightings.gd.
extends Node3D

const SPECIES := [
	{"id": "cardinal", "name": "Northern Cardinal", "seen": "All year in the willow oaks and maples; busiest at dawn",
		"fact": "Both the male and the female sing, and a pair will trade phrases back and forth across a yard."},
	{"id": "blue_jay", "name": "Blue Jay", "seen": "All year in the willow oaks and maples; busiest at dawn",
		"fact": "Jays bury acorns by the thousand and forget plenty of them, which is how a lot of oaks get planted."},
	{"id": "mockingbird", "name": "Northern Mockingbird", "seen": "All year in the trees; loudest at dawn",
		"fact": "A mockingbird can learn the songs of dozens of other birds and string them together for minutes."},
	{"id": "mallard", "name": "Mallard", "seen": "All year, drifting on the Reedy and Furman Lake",
		"fact": "Only the hen gives the loud classic quack; the green-headed drakes talk in a soft, raspy murmur."},
	{"id": "great_blue_heron", "name": "Great Blue Heron", "seen": "All year, one to a stretch of the Reedy's shallows",
		"fact": "It can stand motionless in the shallows for minutes, then strike faster than you can blink."},
	{"id": "grey_squirrel", "name": "Eastern Gray Squirrel", "seen": "All year in the parks, by day",
		"fact": "It buries each nut in its own spot and finds most of them again by memory and smell."},
	{"id": "butterfly_monarch", "name": "Monarch", "seen": "Spring and summer days, over the wildflowers",
		"fact": "Monarchs passing through the Upstate in the fall are bound for the mountains of central Mexico."},
	{"id": "butterfly_swallowtail", "name": "Eastern Tiger Swallowtail", "seen": "Spring and summer days, over the wildflowers",
		"fact": "It has been South Carolina's state butterfly since 1994."},
	{"id": "dog", "name": "Trail Dog", "seen": "All year, out walking with their people",
		"fact": "Dogs are welcome on the Swamp Rabbit Trail on a leash, and plenty of them know every water bowl on it."},
	{"id": "swamp_rabbit", "name": "Swamp Rabbit", "seen": "Dawn, dusk and night, on the grass above the Reedy",
		"fact": "The largest cottontail in North America, it swims well and takes to the water to get away."},
	{"id": "turtle", "name": "Yellow-bellied Slider", "seen": "Warm days, basking on logs in the Reedy and Furman Lake",
		"fact": "Sliders haul out on logs to warm up in the sun and slip into the water at the first footstep."},
	{"id": "white_tailed_deer", "name": "White-tailed Deer", "seen": "Dawn and dusk at the forest edges, Paris Mountain and the upper trail",
		"fact": "When a deer bolts it flips up its tail to flash the white underside, a signal the rest of the group follows."},
	{"id": "red_fox", "name": "Red Fox", "seen": "At night along the trail edges outside town",
		"fact": "A fox hears a mouse squeak from across a field and pounces on it through the grass, nose first."},
]

const LOAD_GATE = preload("res://world/load_gate.gd")
const W = "res://assets/v2/wildlife/%s.glb"
const BIRDS = ["blue_jay", "cardinal", "mockingbird"]
const BIRD_POOL = 24
const BIRD_R = 60.0
const DUCK_POOL = 10
const HERON_EVERY = 400.0
const SQUIRREL_POOL = 6
const BUTTERFLY_POOL = 16
const RABBIT_POOL = 4
const TURTLE_POOL = 4
const DEER_POOL = 3
const FOX_POOL = 1
const DOG_KINDS = ["dog", "dog_shiba", "dog_husky"]  # dog walkers' breeds (shiba / husky: external CC0)
const WILD_TOWN := 3000.0  # deer and foxes stay this far from Main St

var main: Node
var world: Node3D
var birds := []      # {node, anim, tree, state, t, from, to}
var ducks := []      # {node, pos, dir}
var herons := []     # {node, anim, home, state, t}
var squirrels := []  # {node, anim, pos, state, t, tree}
var butterflies := []
var dogs := {}       # npc id -> {node, anim, leash}
const DOG_NEAR_M := 140.0
const DOG_FAR_M := 180.0
var _dog_scan_t := 0.0
var dog_metrics := {"censuses": 0, "ground_updates": 0, "sleeping": 0}
var rabbits := []    # {node, pos, state, t, away, hops}
var turtles := []    # {node, state}
var deer := []       # {node, anim, kind, state (off / graze / alert / run / gone), t, pos, away}
var foxes := []      # {node, anim, kind, state (off / walk / run / gone), t, pos, dir}
var _t := 0.0
var perch_trees := PackedInt32Array()  # tree_spots indices of willow oaks and red maples
var river_pts := []  # [pos Vector2, flow dir Vector2]
const FALLS_POOL := [Vector3(28, -10.9, 72.5), Vector3(23.5, -10.9, 73), Vector3(15, -10.9, 72)]  # mallards below the falls: the map's line runs over the rock beside the water there
var lake_pts := []   # [pos Vector2, y]
var heron_homes := []

func _ready():
	name = "Wildlife"
	world = main.get_node("World")
	# perch trees (willow oaks, red maples) are found near the player through world.trees_near (perf round: the scan
	# of every tree index each second was a ~100 ms hitch once the canopy forest joined tree_spots)
	var wj: Dictionary = main.wj
	var dist := 0.0
	for line in wj.river:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if a.distance_to(b) < 0.1:
				continue
			var d := (b - a).normalized()
			river_pts.append([a, d])
			dist += a.distance_to(b)
			if dist >= HERON_EVERY:  # heron in the shallows, 5 m off the centerline
				dist = 0.0
				heron_homes.append(a + d.orthogonal() * 5.0)
	var fl: Vector2 = Vector2(main.lm.furman_lake.x, main.lm.furman_lake.z) if main.lm.has("furman_lake") else Vector2.INF
	for poly in wj.water:
		if poly.size() >= 3 and Vector2(poly[0][0], poly[0][1]).distance_to(fl) < 500.0:
			var lo := INF
			for q in poly:
				lo = minf(lo, world.terrain.height(q[0], q[1]))
			var pts := PackedVector2Array(poly.map(func(q): return Vector2(q[0], q[1])))
			var r := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				r = r.expand(q)
			for k in 30:
				var p := r.position + Vector2(randf(), randf()) * r.size
				if Geometry2D.is_point_in_polygon(p, pts):
					lake_pts.append([p, lo + 0.12])
	for h in heron_homes:
		herons.append({"home": h, "state": "off", "t": 0.0, "node": null, "anim": null})
	# perf round (load time): the animal pools are filled lazily, a few glbs per physics frame
	# (_fill, from the title's first frames on), not all 64 before the title
	for i in BIRD_POOL:
		var bk: String = BIRDS[i % 3]
		_queue_spawn(bk, func(): birds.append(_spawn(bk, {"state": "off", "t": 0.0})))
	for i in DUCK_POOL:
		var dk: String = "mallard_hen" if i % 2 else "mallard"
		_queue_spawn(dk, func(): ducks.append(_spawn(dk, {"state": "off"})))  # hens: every other
	for i in SQUIRREL_POOL:
		_queue_spawn("grey_squirrel", func(): squirrels.append(_spawn("grey_squirrel", {"state": "off", "t": 0.0})))
	for i in BUTTERFLY_POOL:
		var bfk: String = "butterfly_monarch" if i % 2 == 0 else "butterfly_swallowtail"
		_queue_spawn(bfk, func(): butterflies.append(_spawn(bfk, {"state": "off", "t": randf() * 10.0})))
	for i in RABBIT_POOL:
		_queue_spawn("swamp_rabbit", func():
			if ResourceLoader.exists(W % "swamp_rabbit"):  # the rigged glb (sit / nibble / hop / run)
				rabbits.append(_spawn("swamp_rabbit", {"state": "off", "t": 0.0, "hops": 0}))
				return
			var r := {"node": rabbit_visual(), "state": "off", "t": 0.0, "kind": "swamp_rabbit", "anim": null, "hops": 0}
			r.node.visible = false
			add_child(r.node)
			rabbits.append(r))
	for i in TURTLE_POOL:
		_queue_spawn("turtle_on_log", func(): turtles.append(_spawn("turtle_on_log", {"state": "off"})))
	for i in DEER_POOL:
		var drk: String = "white_tailed_deer" if i % 3 else "white_tailed_buck"
		_queue_spawn(drk, func(): deer.append(_spawn(drk, {"state": "off", "t": 0.0, "pos": Vector2.ZERO})))
	for i in FOX_POOL:
		_queue_spawn("red_fox", func(): foxes.append(_spawn("red_fox", {"state": "off", "t": 0.0, "pos": Vector2.ZERO, "dir": Vector2.RIGHT})))

var _todo: Array[Callable] = []
var _todo_kinds: Array[String] = []
var _scenes := {}
var _leash_mesh: CylinderMesh
var _leash_mat: StandardMaterial3D
var _flower_grid := {}   # Vector2i (64 m cell) -> Array[Vector3]
var _flower_indexed := {} # species id -> indexed count

func _queue_spawn(kind: String, fn: Callable):
	_todo.append(fn)
	_todo_kinds.append(kind)

func _async_allowed() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name() != "headless"

func _scene_ready(kind: String) -> bool:
	if _scenes.has(kind):
		return true
	var path := W % kind
	if not ResourceLoader.exists(path):
		_scenes[kind] = null
		return true
	if ResourceLoader.has_cached(path) or not _async_allowed():
		_scenes[kind] = load(path)
		return true
	var status := LOAD_GATE.status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_scenes[kind] = LOAD_GATE.fetch(path)
		return true
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		LOAD_GATE.request(path)
		return false
	if status == ResourceLoader.THREAD_LOAD_FAILED:
		_scenes[kind] = load(path)
		return true
	return false

# Fill the pools: FILL_PER_FRAME spawns a physics frame; true when all are there (the animals start then).
const FILL_PER_FRAME := 1
func _fill() -> bool:
	for i in FILL_PER_FRAME:
		if _todo.is_empty():
			return true
		if not _todo_kinds.is_empty():
			if not _scene_ready(_todo_kinds[0]):
				return false
			_todo_kinds.pop_front()
		_todo.pop_front().call()
	return _todo.is_empty()

func fill_now():  # checks: every pool at once
	while not _todo.is_empty():
		if not _todo_kinds.is_empty():
			_todo_kinds.pop_front()
		_todo.pop_front().call()

static func species(id: String) -> Dictionary:
	for s in SPECIES:
		if s.id == id:
			return s
	return {}

# [journal species id, node] for every animal showing now (interact/sightings.gd).
func sightable() -> Array:
	var out := []
	for e in birds:
		if e.state != "off": out.append([e.kind, e.node])
	for e in ducks:
		if e.state == "on": out.append(["mallard", e.node])
	for e in herons:
		if e.node != null and is_instance_valid(e.node): out.append(["great_blue_heron", e.node])
	for e in squirrels:
		if e.state != "off": out.append(["grey_squirrel", e.node])
	for e in butterflies:
		if e.state == "on": out.append([e.kind, e.node])
	for id in dogs:
		out.append(["dog", dogs[id].node])
	for e in rabbits:
		if e.state != "off": out.append(["swamp_rabbit", e.node])
	for e in turtles:
		if e.state == "on": out.append(["turtle", e.node])
	for e in deer:
		if e.state in ["graze", "alert", "run"]: out.append(["white_tailed_deer", e.node])
	for e in foxes:
		if e.state in ["walk", "run"]: out.append(["red_fox", e.node])
	return out

# A swamp rabbit, ~0.45 m long, from primitives: brown body and haunch, head, long ears, dark eyes, the pale tail.
# Faces -Z like the Codex wildlife. ponytail: a Codex swamp_rabbit.glb (sit / nibble / hop) would replace it.
static func rabbit_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "swamp_rabbit"
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color("#6E5238")
	fur.roughness = 1.0
	var belly := StandardMaterial3D.new()
	belly.albedo_color = Color("#B79B78")
	belly.roughness = 1.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#1A120C")
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color("#EFE7DA")
	tail.roughness = 1.0
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	for part in [["torso", Vector3(0, 0.14, 0.02), Vector3(0.15, 0.13, 0.22), fur], ["haunch", Vector3(0, 0.12, 0.11), Vector3(0.17, 0.12, 0.13), fur],
			["chest", Vector3(0, 0.12, -0.1), Vector3(0.1, 0.09, 0.08), belly], ["head", Vector3(0, 0.23, -0.15), Vector3(0.085, 0.08, 0.1), fur],
			["tail", Vector3(0, 0.16, 0.2), Vector3(0.045, 0.045, 0.04), tail], ["eye_l", Vector3(-0.042, 0.25, -0.18), Vector3(0.014, 0.014, 0.014), dark],
			["eye_r", Vector3(0.042, 0.25, -0.18), Vector3(0.014, 0.014, 0.014), dark]]:
		var m := MeshInstance3D.new()
		m.name = part[0]
		m.mesh = SphereMesh.new()
		m.mesh.radius = 1.0
		m.mesh.height = 2.0
		m.mesh.radial_segments = 12
		m.mesh.rings = 6
		m.position = part[1]
		m.scale = part[2]
		m.material_override = part[3]
		m.visibility_range_end = 80.0
		body.add_child(m)
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		ear.name = "ear"
		ear.mesh = CapsuleMesh.new()
		ear.mesh.radius = 0.022
		ear.mesh.height = 0.12
		ear.mesh.radial_segments = 8
		ear.mesh.rings = 2
		ear.position = Vector3(0.025 * sx, 0.31, -0.12)
		ear.rotation = Vector3(0.45, 0, 0.18 * sx)
		ear.material_override = fur
		ear.visibility_range_end = 80.0
		body.add_child(ear)
	return root

func _spawn(kind: String, e: Dictionary) -> Dictionary:
	var sc: PackedScene
	if _scenes.has(kind):
		sc = _scenes[kind]
	elif ResourceLoader.exists(W % kind):
		sc = load(W % kind)
		_scenes[kind] = sc
	else:
		_scenes[kind] = null
	var n: Node3D = sc.instantiate() if sc != null else Node3D.new()
	n.visible = false
	for b in n.find_children("*", "CollisionObject3D", true, false):
		b.free()  # a hidden spawn waits at the world origin (under the Liberty Bridge): its log's collider stood 4 m over the pool
	add_child(n)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	e.node = n
	e.anim = aps[0] if aps else null
	e.kind = kind
	if e.anim:
		for c in e.anim.get_animation_list():
			e.anim.get_animation(c).loop_mode = Animation.LOOP_NONE if c in ["takeoff", "slide"] else Animation.LOOP_LINEAR
	return e

func _clip(e: Dictionary, c: String):
	if e.anim and e.anim.has_animation(c) and e.anim.current_animation != c:
		e.anim.play(c, 0.2)

# 0 at night .. 1 at dawn; birds are busiest around sunrise
func bird_share() -> float:
	var el: float = main.env.sun_elevation() if main.env else 20.0
	if el < -4.0:
		return 0.0
	var h: float = main.hour
	return 1.0 if h < 9.5 else (0.6 if el > 10.0 else 0.35)

func _physics_process(dt):
	var pt := Time.get_ticks_usec()
	_wild_tick(dt)
	PerfTelemetry.add(&"wildlife", Time.get_ticks_usec() - pt)

func _wild_tick(dt):
	# Give collision and starting scenery the worker/IO budget during startup.
	if main.begin_pending: return
	if not _todo.is_empty() and not _fill():  # bounded model activation after required startup finishes
		return
	var p: Node3D = main.me()
	if p == null:
		return
	var here := p.global_position
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_retarget(here)
	for e in birds:
		_bird_tick(e, dt)
	for e in ducks:
		if e.state == "on":
			e.t = e.get("t", 0.0) + dt  # up and down a few metres of water, never off it (lake ducks have dir 0: they stay)
			e.node.global_position = Vector3(e.pos.x, e.y, e.pos.y) + Vector3(e.dir.x, 0.0, e.dir.y) * 3.0 * sin(e.t * 0.08)
			if e.dir != Vector2.ZERO:
				var way: Vector2 = e.dir * signf(cos(e.t * 0.08))
				e.node.rotation.y = rotate_toward(e.node.rotation.y, atan2(-way.x, -way.y), dt)
	for e in herons:
		_heron_tick(e, here, dt)
	for e in squirrels:
		_squirrel_tick(e, here, dt)
	for e in rabbits:
		_rabbit_tick(e, here, dt)
	for e in deer:
		_deer_tick(e, here, dt)
	for e in foxes:
		_fox_tick(e, here, dt)
	for e in butterflies:
		if e.state == "on":
			e.t += dt
			e.node.global_position = e.center + Vector3(sin(e.t * 0.9) * 1.5, 0.6 + 0.3 * sin(e.t * 2.3), cos(e.t * 0.7) * 1.5)
			e.node.rotation.y = e.t * 0.9
	_dogs(dt)

func _retarget(here: Vector3):
	var h2 := Vector2(here.x, here.z)
	# birds: the nearest perch trees within 60 m, as many as the time of day allows
	var want := int(BIRD_POOL * bird_share())
	var near := []
	for i in _perches(h2, BIRD_R):
		near.append(i)
	near.sort_custom(func(a, b): return world.tree_spots[a].distance_squared_to(h2) < world.tree_spots[b].distance_squared_to(h2))
	for k in birds.size():
		var e: Dictionary = birds[k]
		if k < mini(want, near.size()):
			if e.state == "off" or e.tree not in near:
				e.tree = near[k]
				e.state = "perch"
				e.t = randf_range(4.0, 14.0)
				e.node.global_position = _perch(e.tree)
				e.node.visible = true
				_clip(e, "perch")
		elif e.state != "off":
			e.state = "off"
			e.node.visible = false
	# mallards: river points within 250 m (daytime and night: they sleep on the water), Furman lake if near
	var spots := []
	for q: Vector3 in FALLS_POOL:
		if Vector2(q.x, q.z).distance_to(h2) < 250.0: spots.append([Vector2(q.x, q.z), Vector2.RIGHT, q.y + 0.085])
	for rp in river_pts:
		if rp[0].distance_to(h2) < 250.0 and not world._in_falls(rp[0]):
			spots.append([rp[0] + rp[1].orthogonal() * randf_range(-3, 3), rp[1], (world.river_level(rp[0], rp[1]) if world.has_method("river_level") else world.terrain.height(rp[0].x, rp[0].y)) + 0.1 + 0.085])  # b40: the flat river level
	for lp in lake_pts:
		if lp[0].distance_to(h2) < 400.0:
			spots.append([lp[0], Vector2.ZERO, lp[1] + 0.085])
	for k in ducks.size():
		var e: Dictionary = ducks[k]
		if k < spots.size() and (e.state == "off" or e.pos.distance_to(h2) > 300.0):
			var s: Array = spots[(k * 7) % spots.size()]
			e.pos = s[0]; e.dir = s[1]; e.y = s[2]; e.state = "on"
			e.node.visible = true
			e.node.rotation.y = atan2(-e.dir.x, -e.dir.y) if e.dir != Vector2.ZERO else randf() * TAU
			_clip(e, "float")
		elif k >= spots.size() and e.state == "on":
			e.state = "off"
			e.node.visible = false
	# herons: instantiate only near the player
	for e in herons:
		var d: float = e.home.distance_to(h2)
		if d < 200.0 and e.node == null and e.state != "gone":
			if not _scene_ready("great_blue_heron"):
				continue
			var ne := _spawn("great_blue_heron", {})
			e.node = ne.node; e.anim = ne.anim; e.state = "stand"
			e.node.global_position = Vector3(e.home.x, world.terrain.height(e.home.x, e.home.y) + 0.05, e.home.y)
			e.node.rotation.y = randf() * TAU
			e.node.visible = true
			_clip(e, "fish" if randf() < 0.5 else "stand")
		elif d > 260.0 and e.node != null:
			e.node.queue_free()
			e.node = null
			e.state = "off"
	# squirrels: park points within 80 m
	var parks: Array = main.content.places.get("parks", []) if main.content else []
	var park_near := parks.filter(func(pk): return Vector2(pk.c[0], pk.c[1]).distance_to(h2) < 150.0)
	for k in squirrels.size():
		var e: Dictionary = squirrels[k]
		if park_near and e.state == "off":
			var pk: Dictionary = park_near[k % park_near.size()]
			e.pos = Vector2(pk.c[0], pk.c[1]) + Vector2.from_angle(randf() * TAU) * randf_range(4, 25)
			e.state = "sit"
			e.node.global_position = main.ground(e.pos)
			e.node.visible = true
			_clip(e, "sit")
		elif not park_near and e.state != "off":
			e.state = "off"
			e.node.visible = false
	# butterflies: wildflowers within 40 m, spring / summer daytime only
	var fl := []
	if main.env and main.env.season in ["spring", "summer"] and main.env.sun_elevation() > 5.0:
		for id in ["wildflowers_black_eyed_susan", "wildflowers_coneflower"]:
			var arr: Array = world.nature.get(id, [])
			var done_n: int = int(_flower_indexed.get(id, 0))
			if done_n > arr.size():
				_flower_grid.clear()
				_flower_indexed.clear()
				done_n = 0
			for idx in range(done_n, arr.size()):
				var o: Vector3 = (arr[idx] as Transform3D).origin
				var cell := Vector2i(floori(o.x / 64.0), floori(o.z / 64.0))
				if not _flower_grid.has(cell): _flower_grid[cell] = []
				_flower_grid[cell].append(o)
			_flower_indexed[id] = arr.size()
		var cx0 := floori((h2.x - 40.0) / 64.0)
		var cx1 := floori((h2.x + 40.0) / 64.0)
		var cz0 := floori((h2.y - 40.0) / 64.0)
		var cz1 := floori((h2.y + 40.0) / 64.0)
		for cx in range(cx0, cx1 + 1):
			for cz in range(cz0, cz1 + 1):
				var bucket: Array = _flower_grid.get(Vector2i(cx, cz), [])
				for o: Vector3 in bucket:
					var dx := o.x - h2.x
					var dz := o.z - h2.y
					if dx * dx + dz * dz < 1600.0:
						fl.append(o)
	for k in butterflies.size():
		var e: Dictionary = butterflies[k]
		e.state = "on" if k < fl.size() else "off"
		e.node.visible = e.state == "on"
		if e.state == "on":
			e.center = fl[k]
			_clip(e, "flutter")
	_retarget_rabbits(h2)
	_retarget_turtles(h2)
	_retarget_deer(h2)
	_retarget_foxes(h2)

# Swamp rabbits: dawn, dusk and night (sun under 12 deg, or before 9:00), on dry grass 11-14 m off the river centreline
# (outside the 14 m river ribbon) within 120 m. Once one has run off it stays gone until the player moves on (300 m).
func _retarget_rabbits(h2: Vector2):
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el < 12.0 or main.hour < 9.0
	var spots := []
	if want:  # on the river segments near the player (vertices alone missed long straight reaches: no rabbits at all)
		for i in river_pts.size() - 1:
			var a: Vector2 = river_pts[i][0]
			var b: Vector2 = river_pts[i + 1][0]
			if a.distance_to(b) > 400.0:
				continue  # the next line
			var d: Vector2 = river_pts[i][1]
			for t in [-20.0, 0.0, 20.0]:
				var c: Vector2 = Geometry2D.get_closest_point_to_segment(h2, a, b) + d * t
				if c.distance_to(h2) < 120.0 and spots.size() < 16:
					spots.append(c + d.orthogonal() * (12.5 if (i + int(t)) % 2 == 0 else -12.5))
	for k in rabbits.size():
		var e: Dictionary = rabbits[k]
		if e.state == "gone":
			if e.pos.distance_to(h2) > 300.0: e.state = "off"
			continue
		if k < spots.size() and e.state == "off":
			e.pos = spots[(k * 5) % spots.size()]
			e.state = "sit"
			e.t = randf() * 3.0
			e.node.global_position = main.ground(e.pos)
			e.node.rotation.y = randf() * TAU
			e.node.visible = true
		elif (k >= spots.size() or not want) and e.state in ["sit", "hop"]:
			e.state = "off"
			e.node.visible = false

func _rabbit_tick(e: Dictionary, here: Vector3, dt: float):
	if e.state == "off" or e.state == "gone":
		return
	e.t += dt
	var body: Node3D = e.node.get_child(0) if e.anim == null else null  # the procedural fallback animates its body
	if e.state == "sit":  # nibbling: the head dips, the ears twitch
		if body:
			body.rotation.x = -0.12 * maxf(0.0, sin(e.t * 2.6))
		else:
			_clip(e, "nibble" if fmod(e.t, 5.0) < 3.0 else "sit")
		if e.node.global_position.distance_to(here) < 6.0:
			var away := Vector2(e.node.global_position.x - here.x, e.node.global_position.z - here.z)
			e.away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			e.state = "hop"
			e.hops = 0
			e.t = 0.0
			e.node.rotation.y = atan2(-e.away.x, -e.away.y)
			if body:
				body.rotation.x = 0.0
			else:
				_clip(e, "hop")
	elif e.state == "hop":  # hops of 1.1 m (the glb's in-place hop cycle, 0.375 s), eight of them, then into the cover
		var hop_s := 0.32 if body else 0.375
		var u: float = e.t / hop_s
		if u >= 1.0:
			e.t -= hop_s
			e.hops += 1
			e.pos += e.away * 1.1
			u = e.t / hop_s
			if e.hops >= 8:
				e.state = "gone"
				e.node.visible = false
				rabbits_fled += 1
				return
		var xz: Vector2 = e.pos + e.away * 1.1 * u
		e.node.global_position = main.ground(xz) + (Vector3.UP * sin(u * PI) * 0.28 if body else Vector3.ZERO)  # the clip has its own bound
		if body:
			body.rotation.x = lerpf(0.35, -0.3, u)
var rabbits_fled := 0

# Sliders: warm seasons by day, on logs at the river's edge (6 m off the centreline) and on Furman lake, within 150 m.
func _retarget_turtles(h2: Vector2):
	var warm: bool = main.env != null and main.env.season != "winter" and main.env.sun_elevation() > 8.0
	var spots := []
	if warm:
		for i in range(1, river_pts.size(), 5):
			var rp: Array = river_pts[i]
			if rp[0].distance_to(h2) < 150.0 and not world._in_falls(rp[0]):  # the falls: the heightmap is uncut there (a log 4 m over the pool)
				spots.append([rp[0] + rp[1].orthogonal() * (6.0 if i % 2 == 0 else -6.0), world.terrain.height(rp[0].x, rp[0].y) + 0.1, rp[1]])
		for lp in lake_pts:
			if lp[0].distance_to(h2) < 150.0:
				spots.append([lp[0], lp[1], Vector2.RIGHT])
	for k in turtles.size():
		var e: Dictionary = turtles[k]
		if k < spots.size() and e.state == "off":
			var s: Array = spots[(k * 3) % spots.size()]
			e.state = "on"
			e.node.global_position = Vector3(s[0].x, s[1], s[0].y)
			e.node.rotation.y = atan2(-s[2].x, -s[2].y)
			e.node.visible = true
		elif k >= spots.size() and e.state == "on":
			e.state = "off"
			e.node.visible = false

func _perches(at: Vector2, r: float) -> Array:  # willow oak / red maple tree_spots indices within r
	var out := []
	for i in world.trees_near(at, r):
		var sp: String = world.tree_species[i]
		if sp.begins_with("willow_oak") or sp.begins_with("red_maple"):
			out.append(i)
	return out

func _perch(i: int) -> Vector3:
	var tp: Vector2 = world.tree_spots[i]
	var sp: String = world.tree_species[i]
	var h := 5.0 if sp.ends_with("young") else (8.0 if sp.ends_with("medium") else 11.0)
	var off := Vector2.from_angle(float(i % 17)) * 1.8
	return Vector3(tp.x + off.x, world.terrain.height(tp.x, tp.y) + h, tp.y + off.y)

func _bird_tick(e: Dictionary, dt: float):
	if e.state == "off":
		return
	e.t -= dt
	if e.state == "perch" and e.t <= 0.0:  # hop to another perch tree within 25 m
		var here: Vector2 = world.tree_spots[e.tree]
		var cand := []
		for i in _perches(here, 25.0):
			if i != e.tree:
				cand.append(i)
		if cand:
			e.from = e.node.global_position
			e.tree = cand[randi() % cand.size()]
			e.to = _perch(e.tree)
			e.state = "fly"
			e.t = 0.0
			e.node.rotation.y = atan2(-(e.to.x - e.from.x), -(e.to.z - e.from.z))
			_clip(e, "fly")
		else:
			e.t = randf_range(6.0, 14.0)
	elif e.state == "fly":
		e.t += dt / maxf(e.from.distance_to(e.to) / 7.0, 0.3)  # ~7 m/s
		var u := minf(e.t, 1.0)
		e.node.global_position = e.from.lerp(e.to, u) + Vector3.UP * sin(u * PI) * 2.0
		if u >= 1.0:
			e.state = "perch"
			e.t = randf_range(5.0, 15.0)
			_clip(e, "perch")

func _heron_tick(e: Dictionary, here: Vector3, dt: float):
	if e.node == null:
		return
	if e.state in ["stand"] and e.node.global_position.distance_to(here) < 8.0:
		e.state = "takeoff"
		e.t = 0.0
		_clip(e, "takeoff")
	elif e.state == "takeoff":
		e.t += dt
		var away: Vector3 = e.node.global_position - here
		away.y = 0
		e.node.global_position += (away.normalized() * 6.0 + Vector3.UP * 3.0) * dt * clampf(e.t, 0.0, 1.0)
		if e.t > 6.0:
			e.node.queue_free()
			e.node = null
			e.state = "gone"  # returns next session / when you come back later
			herons_flown += 1
var herons_flown := 0

func _squirrel_tick(e: Dictionary, here: Vector3, dt: float):
	if e.state == "sit" and e.node.global_position.distance_to(here) < 6.0:
		var best := -1
		for i in world.trees_near(e.pos, 20.0):  # the nearest tree within 20 m
			if best < 0 or world.tree_spots[i].distance_to(e.pos) < world.tree_spots[best].distance_to(e.pos):
				best = i
		if best >= 0:
			e.tree = world.tree_spots[best]
			e.state = "run"
			_clip(e, "run")
		else:
			e.state = "off"
			e.node.visible = false
	elif e.state == "run":
		var tp: Vector2 = e.tree
		if e.pos.distance_to(tp) > 0.4:
			var d: Vector2 = (tp - e.pos).normalized()
			e.pos += d * 4.0 * dt
			e.node.global_position = main.ground(e.pos)
			e.node.rotation.y = atan2(-d.x, -d.y)
		else:  # up the trunk, then gone
			e.node.global_position += Vector3.UP * 2.5 * dt
			e.node.rotation.x = -PI / 2
			if e.node.global_position.y > world.terrain.height(tp.x, tp.y) + 5.0:
				e.node.visible = false
				e.node.rotation.x = 0.0
				e.state = "off"
				squirrels_climbed += 1
var squirrels_climbed := 0

# Canopy % at p (the world's NLCD canopy raster), 0 without it.
func _cover(p: Vector2) -> float:
	var c: Dictionary = world.get("_canopy") if world.get("_canopy") != null else {}
	if c.is_empty():
		return 0.0
	return (c.im as Image).get_pixelv(Vector2i(((p - c.o) / c.px).floor()).clamp(Vector2i.ZERO, c.top)).r * 255.0

func _wild(p: Vector2) -> bool:  # far enough from Main St for deer and foxes
	var ms: Vector3 = main.lm.get("main_street", Vector3.ZERO)
	return p.distance_to(Vector2(ms.x, ms.z)) > WILD_TOWN

# Deer: dawn and dusk (sun between -6 and 14 deg, morning or evening), open ground (canopy < 30 %) with forest (> 50 %)
# 20 m to one side, 50-150 m from the player, off the roads and footprints. Gone once they bolt until the player moves 400 m.
func _retarget_deer(h2: Vector2):
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el > -6.0 and el < 14.0 and _wild(h2)
	for e in deer:
		if e.state == "gone":
			if e.pos.distance_to(h2) > 400.0: e.state = "off"
			continue
		if not want and e.state != "off":
			e.state = "off"
			e.node.visible = false
		elif want and e.state == "off" and randf() < 0.5:
			var herd: Array = deer.filter(func(o): return o.state == "graze")
			var at := Vector2.INF
			if herd:  # near the others: a small group
				var c: Vector2 = herd[0].pos + Vector2.from_angle(randf() * TAU) * randf_range(3.0, 8.0)
				if world._free_spot(c):
					at = c
			else:
				for k in 12:
					var c := h2 + Vector2.from_angle(randf() * TAU) * randf_range(50.0, 150.0)
					if _cover(c) >= 30.0 or not _wild(c) or not world._free_spot(c):
						continue
					var d := Vector2.from_angle(randf() * TAU)
					if _cover(c + d * 20.0) > 50.0 or _cover(c - d * 20.0) > 50.0:
						at = c
						break
			if at != Vector2.INF:
				e.pos = at
				e.state = "graze"
				e.t = randf() * 4.0
				e.node.global_position = main.ground(at)
				e.node.rotation.y = randf() * TAU
				e.node.visible = true
				_clip(e, "graze")

func _deer_tick(e: Dictionary, here: Vector3, dt: float):
	if e.state in ["off", "gone"]:
		return
	e.t += dt
	var to: Vector2 = Vector2(here.x, here.z) - e.pos
	var d: float = to.length()
	if e.state == "graze":
		_clip(e, "graze" if fmod(e.t, 9.0) < 7.0 else "look")
		if d < 30.0:
			e.state = "alert"
			e.node.rotation.y = atan2(-to.x, -to.y)
			_clip(e, "alert")
	elif e.state == "alert":
		if d < 18.0:
			e.state = "run"
			e.t = 0.0
			e.away = (-to).normalized() if d > 0.01 else Vector2.RIGHT
			e.node.rotation.y = atan2(-e.away.x, -e.away.y)
			_clip(e, "run")
		elif d > 40.0:
			e.state = "graze"
	elif e.state == "run":  # 9 m/s for 5 s, into the trees
		e.pos += e.away * 9.0 * dt
		e.node.global_position = main.ground(e.pos)
		if e.t > 5.0:
			e.state = "gone"
			e.node.visible = false
			deer_fled += 1
var deer_fled := 0

# Foxes: at night (sun under -4 deg), 6 m off the trail outside town, 40-120 m from the player; they trot along the edge,
# stop to look, and run off into the brush at 15 m.
func _retarget_foxes(h2: Vector2):
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el < -4.0 and _wild(h2)
	for e in foxes:
		if e.state == "gone":
			if e.pos.distance_to(h2) > 400.0: e.state = "off"
			continue
		if not want and e.state != "off":
			e.state = "off"
			e.node.visible = false
		elif want and e.state == "off":
			# b36: sample along every segment (rural trail vertices are ~60 m apart, so testing every 4th vertex for a
			# 40-120 m window almost never found one and foxes never came out)
			var found := false
			for l in main.wj.trail:
				for i in l.size() - 1:
					var a := Vector2(l[i][0], l[i][1])
					var b := Vector2(l[i + 1][0], l[i + 1][1])
					var sl := a.distance_to(b)
					if sl < 0.5 or Geometry2D.get_closest_point_to_segment(h2, a, b).distance_to(h2) > 120.0:
						continue
					var dir := (b - a) / sl
					var steps := maxi(1, int(sl / 10.0))
					for k in steps:
						var q := a + dir * (sl * (float(k) + 0.5) / float(steps))
						var dd := q.distance_to(h2)
						if dd < 40.0 or dd > 120.0:
							continue
						e.pos = q + dir.orthogonal() * (6.0 if randf() < 0.5 else -6.0)
						e.dir = dir if randf() < 0.5 else -dir
						if world._free_spot(e.pos):
							e.state = "walk"
							e.t = 0.0
							e.node.global_position = main.ground(e.pos)
							e.node.visible = true
							found = true
							break
					if found: break
				if found: break

func _fox_tick(e: Dictionary, here: Vector3, dt: float):
	if e.state in ["off", "gone"]:
		return
	e.t += dt
	var to: Vector2 = Vector2(here.x, here.z) - e.pos
	if e.state == "walk":
		var pausing := fmod(e.t, 12.0) > 9.0
		_clip(e, "look" if pausing else "walk")
		if not pausing:
			e.pos += e.dir * 1.2 * dt
			e.node.global_position = main.ground(e.pos)
		e.node.rotation.y = atan2(-e.dir.x, -e.dir.y)
		if to.length() < 15.0:
			e.state = "run"
			e.t = 0.0
			e.dir = (-to).normalized() if to.length() > 0.01 else e.dir
			e.node.rotation.y = atan2(-e.dir.x, -e.dir.y)
			_clip(e, "run")
	elif e.state == "run":
		e.pos += e.dir * 8.0 * dt
		e.node.global_position = main.ground(e.pos)
		if e.t > 3.0:
			e.state = "gone"
			e.node.visible = false

# Dog walkers: NPC ids with hash % 4 == 0 (build 3: was % 10) while they are out walking (not seated).
func _dogs(dt: float):
	if main.content == null:
		return
	var observers: Array = main.local_riders().map(func(p): return p.global_position)
	var camera := get_viewport().get_camera_3d()
	if camera: observers.append(camera.global_position)
	_dog_scan_t -= dt
	if _dog_scan_t <= 0.0:
		_dog_scan_t = 0.25
		_scan_dogs(observers)
	dog_metrics.sleeping = 0
	for id in dogs.keys():
		var e: Dictionary = dogs[id]
		if not is_instance_valid(e.npc):
			e.node.queue_free()
			e.leash.queue_free()
			dogs.erase(id)
			continue
		var npc: Node3D = e.npc
		var was_awake: bool = e.node.visible
		var radius := DOG_FAR_M if was_awake else DOG_NEAR_M
		var awake := _dog_near(npc.global_position, observers, radius)
		e.node.visible = awake
		e.leash.visible = awake
		if e.anim: e.anim.active = awake
		if not awake:
			dog_metrics.sleeping += 1
			continue
		# A sleeping dog follows its owner without simulating a trip across town.
		if not was_awake or e.node.global_position.distance_squared_to(npc.global_position) > DOG_FAR_M * DOG_FAR_M:
			e.node.global_position = main.ground(Vector2(npc.global_position.x, npc.global_position.z))
			dog_metrics.ground_updates += 1
		var want := npc.global_position + npc.global_basis * Vector3(0.9, 0, -0.4)
		var d := Vector2(want.x - e.node.global_position.x, want.z - e.node.global_position.z)
		var moving := d.length() > 0.3
		if moving:
			var step := d.normalized() * minf(d.length(), 2.2 * dt)
			e.node.global_position = main.ground(Vector2(e.node.global_position.x, e.node.global_position.z) + step)
			dog_metrics.ground_updates += 1
			e.node.rotation.y = atan2(-d.x, -d.y)
		var npc_ap: AnimationPlayer = npc.get_child(0).get_meta("anim") if npc.get_child_count() and npc.get_child(0).has_meta("anim") else null
		var npc_clip: String = npc_ap.current_animation if npc_ap else "idle"
		_clip(e, "trot" if moving else ("sit" if npc_clip in ["idle", "talk", "wave", "sit"] else "walk"))
		var hand := npc.global_position + Vector3.UP * 0.95 + npc.global_basis * Vector3(0.25, 0, 0)
		var col: Vector3 = e.node.global_position + Vector3.UP * 0.45
		var lm: Node3D = e.leash
		lm.global_position = (hand + col) / 2
		lm.scale = Vector3(1, hand.distance_to(col), 1)
		if hand.distance_to(col) > 0.01:
			lm.look_at(col, Vector3.UP if absf((col - hand).normalized().y) < 0.99 else Vector3.RIGHT)
			lm.rotate_object_local(Vector3.RIGHT, PI / 2)

static func _dog_near(at: Vector3, observers: Array, radius: float) -> bool:
	for point: Vector3 in observers:
		if at.distance_squared_to(point) < radius * radius: return true
	return false

func _scan_dogs(observers: Array):
	dog_metrics.censuses += 1
	var spawned := false
	for id in main.content.npcs:
		var npc: Node3D = main.content.npcs[id]
		var has: bool = absi(hash(id)) % 4 == 0 and not npc.get_meta("sit", false)
		if has and not dogs.has(id):
			if spawned or not _dog_near(npc.global_position, observers, DOG_NEAR_M): continue
			var kind: String = DOG_KINDS[(absi(hash(id)) / 4) % DOG_KINDS.size()]
			var resolved_kind := kind if ResourceLoader.exists(W % kind) else "dog"
			if not _scene_ready(resolved_kind):
				spawned = true
				continue
			var e := _spawn(resolved_kind, {})
			e.node.visible = true
			e.node.global_position = npc.global_position + npc.global_basis * Vector3(0.9, 0, 0.6)
			if _leash_mesh == null:
				_leash_mesh = CylinderMesh.new()
				_leash_mesh.top_radius = 0.008
				_leash_mesh.bottom_radius = 0.008
				_leash_mesh.height = 1.0
			if _leash_mat == null:
				_leash_mat = StandardMaterial3D.new()
				_leash_mat.albedo_color = Color("#8A2B1E")
			var leash := MeshInstance3D.new()
			leash.mesh = _leash_mesh
			leash.material_override = _leash_mat
			add_child(leash)
			e.leash = leash
			e.npc = npc
			dogs[id] = e
			spawned = true  # one model activation per census, rather than a whole city's dogs
		elif not has and dogs.has(id):
			dogs[id].node.queue_free()
			dogs[id].leash.queue_free()
			dogs.erase(id)

func counts() -> Dictionary:
	var c := {"birds": birds.filter(func(b): return b.state != "off").size(), "mallard": ducks.filter(func(d): return d.state == "on").size(),
		"heron": herons.filter(func(h): return h.node != null).size(), "squirrel": squirrels.filter(func(s): return s.state != "off").size(),
		"butterfly": butterflies.filter(func(b): return b.state == "on").size(), "dog": dogs.size(),
		"swamp_rabbit": rabbits.filter(func(r): return r.state in ["sit", "hop"]).size(), "turtle": turtles.filter(func(t): return t.state == "on").size(),
		"deer": deer.filter(func(d): return d.state in ["graze", "alert", "run"]).size(), "fox": foxes.filter(func(f): return f.state in ["walk", "run"]).size()}
	for k in BIRDS:
		c[k] = birds.filter(func(b): return b.state != "off" and b.kind == k).size()
	return c
