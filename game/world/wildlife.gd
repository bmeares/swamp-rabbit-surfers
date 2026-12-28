# Ambient life (Codex game/assets/v2/wildlife/, small fixed pools around the player, re-targeted once a second):
#  birds (cardinal, Carolina wren, blue jay, mockingbird): up to 24 on the limbs of willow oaks and red maples within
#    60 m, short flights between them, most at dawn, none at night. One of each kind keeps to the low limbs near the rider,
#    dogwoods too, where it can be seen from the bike. Audio plays single calls from the nearest perched birds;
#  mallards: drifting on the Reedy and Furman Lake, paddling after a passing rider for a few seconds;
#  great blue herons: one per 400 m of river in the shallows, standing and fishing. A fast rider sees one off at 10 m, a quiet
#    one may come up to 4.5 m; it flies away along the river;
#  grey squirrels: in parks, run up a tree when approached. One may come closer to a quiet sitter;
#  dog walkers: 25% of walking NPCs (by id; build 3, was 10%) get a dog on a leash that trots to keep up and sits with them;
#  butterflies: over wildflowers in spring and summer by day, now and then down on a flower;
#  swamp rabbits: crossing the trail in pairs, or by the Reedy and visiting quiet benches from dusk to dawn;
#  sliders: two on a log near the Reedy's bank and on Furman lake on warm days; they slip into the water when somebody
#    comes close, and are back in the sun when it is quiet again;
#  white-tailed deer (two does, a buck, in spring and summer a fawn): dawn and dusk, grazing on open ground at a forest
#    edge away from town (Paris Mountain, Furman, the upper trail). They look up at a rider and bound off with their
#    tails up: at 18 m from one who comes fast, at 8 m from a quiet one. Beside one who waits they graze on;
#  red fox: from dusk to first light, hunting along the trail edge outside town, off into the brush at 15 m (quiet: 9 m).
# SPECIES is the wildlife journal's page (ui/journal.gd); sightable() feeds interact/sightings.gd.
extends Node3D

const SPECIES := [
	{"id": "cardinal", "name": "Northern Cardinal", "seen": "All year in the willow oaks and maples; busiest at dawn",
		"fact": "Both the male and the female sing, and a pair will trade phrases back and forth across a yard."},
	{"id": "blue_jay", "name": "Blue Jay", "seen": "All year in the willow oaks and maples; busiest at dawn",
		"fact": "Jays bury acorns by the thousand and forget plenty of them, which is how a lot of oaks get planted."},
	{"id": "mockingbird", "name": "Northern Mockingbird", "seen": "All year in the trees; loudest at dawn",
		"fact": "A mockingbird can learn the songs of dozens of other birds and string them together for minutes."},
	{"id": "carolina_wren", "name": "Carolina Wren", "seen": "All year, low in the maples and dogwoods; busiest at dawn",
		"fact": "South Carolina's state bird since 1948. The loud song, tea-kettle, tea-kettle, is always the male's."},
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
		"fact": "Dogs on a leash are welcome on the trail. The brown Boykin spaniel has been the state dog since 1985."},
	{"id": "swamp_rabbit", "name": "Swamp Rabbit", "seen": "Along the trail, and by the Reedy at dawn, dusk and night",
		"fact": "The largest cottontail in North America, it swims well and takes to the water to get away."},
	{"id": "turtle", "name": "Yellow-bellied Slider", "seen": "Warm days, basking on logs in the Reedy and Furman Lake",
		"fact": "Sliders haul out on logs to warm up in the sun and slip into the water at the first footstep."},
	{"id": "white_tailed_deer", "name": "White-tailed Deer", "seen": "Dawn and dusk at the forest edges, Paris Mountain and the upper trail",
		"fact": "When a deer bolts it flips up its tail to flash the white underside, a signal the rest of the group follows."},
	{"id": "red_fox", "name": "Red Fox", "seen": "From dusk to first light along the trail edges outside town",
		"fact": "A fox hears a mouse squeak from across a field and pounces on it through the grass, nose first."},
]

const LOAD_GATE = preload("res://world/load_gate.gd")
const PLANTED = preload("res://camera/canopy.gd")       # how a tree of the city was planted
const SEATS = preload("res://world/perches.gd").PLACES  # where in it a bird can sit
const W = "res://assets/v2/wildlife/%s.glb"
const BIRDS = ["cardinal", "carolina_wren", "blue_jay", "mockingbird"]
const BIRD_POOL = 24
const BIRD_R = 60.0
const DUCK_POOL = 10
const DUCK_RANGE := 150.0
const FOLLOW_S := 4.5
const REST_S := 17.5
const TRAIL = preload("res://explore/trail_way.gd")
const HERON_EVERY = 400.0
const SQUIRREL_POOL = 6
const BUTTERFLY_POOL = 16
const RABBIT_POOL = 4
const TURTLE_POOL = 4
const DEER_POOL = 3
const FOX_POOL = 1
const BREEDS = preload("res://crowd/breeds.gd")
const LEASH = preload("res://crowd/leash.gd")
const DOG_KINDS = BREEDS.KINDS
# Whose dog is whose, and what they call it (their own words: data/content/neighbor_lines.json). Anybody else has one by their id.
const DOG_OWNERS := {"walt_pruitt": ["dog_golden", "Sawdust"], "cab_hannah": ["dog_golden", "Encore"], "june_okafor": ["dog_corgi", "Crumb"],
	"kim_yarbrough": ["dog_corgi", "Crimp"], "hollis_kemp": ["dog_boykin", "Thicket"], "otis_greer": ["dog_boykin", "Scholar"],
	"louise_farr": ["dog_husky", "Maestro"], "cab_pete": ["dog_husky", "Parcel"], "nan_whitaker": ["dog_shiba", "Biscuit"],
	"sam_hartsell": ["dog_shiba", "Chapter"], "odessa_pike": ["dog", "Turnip"], "ana_beltran": ["dog", "Nap"]}
const HEEL := Vector3(0.9, 0, -0.4)      # a dog's place, from its owner
const HELLO_M := 2.6         # somebody who comes this near is somebody to get up for
const HELLO_S := 5.0         # s; then it sits down again
const WILD_TOWN := 3000.0  # deer and foxes stay this far from Main St

var main: Node
var world: Node3D
var birds := []      # {node, anim, kind, low, state (off / perch / fly), t, tree, seat, look, from}
var ducks := []      # {node, pos, dir}
var herons := []     # {node, anim, home, mid, flow, k, state (off / stand / air / gone), t}
var squirrels := []  # {node, anim, pos, state, t, tree}
var butterflies := []
var dogs := {}       # npc id -> {node, anim, leash}
const DOG_NEAR_M := 140.0
const DOG_FAR_M := 180.0
var _dog_scan_t := 0.0
var dog_metrics := {"censuses": 0, "ground_updates": 0, "sleeping": 0}
var rabbits := []    # {node, pos, state, t, away, hops}
var turtles := []    # {node, anim, pos, state (off / on / away), t}
var deer := []       # {node, anim, kind, state (off / graze / alert / run / gone), t, pos, away}
var foxes := []      # {node, anim, kind, state (off / walk / run / gone), t, pos, dir}
var _t := 0.0
var river_pts := []  # [pos Vector2, flow dir Vector2, end Vector2]
var log_spots := []  # the same, every LOG_EVERY m of the river: here a log can lie off one bank or the other
const FALLS_POOL := [Vector3(28, -10.9, 72.5), Vector3(23.5, -10.9, 73), Vector3(15, -10.9, 72)]  # mallards below the falls: the map's line runs over the rock beside the water there
var lake_pts := []   # [pos Vector2, y]
var _duck_grid := {} # cell -> [anchor, current, water height (NAN: sample on arrival)]
var heron_homes := []

func _ready():
	name = "Wildlife"
	world = main.get_node("World")
	# perch trees (willow oaks, red maples) are found near the player through world.trees_near (perf round: the scan
	# of every tree index each second was a ~100 ms hitch once the canopy forest joined tree_spots)
	var wj: Dictionary = main.wj
	var dist := 0.0
	var log_dist := 0.0
	for line in wj.river:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if a.distance_to(b) < 0.1:
				continue
			var d := (b - a).normalized()
			river_pts.append([a, d, b])
			log_dist += a.distance_to(b)
			while log_dist > LOG_EVERY:
				log_dist -= LOG_EVERY
				log_spots.append([b - d * log_dist, d])
			dist += a.distance_to(b)
			if dist >= HERON_EVERY:  # heron in the shallows, 5 m off the centerline
				dist = 0.0
				heron_homes.append(a + d.orthogonal() * 5.0)
				herons.append({"home": heron_homes[-1], "mid": a, "flow": d, "k": river_pts.size() - 1, "state": "off", "t": 0.0, "node": null, "anim": null})
	for h: Dictionary in FALLS_HERONS:
		herons.append(h.duplicate())
		heron_homes.append(h.home)
		for k in river_pts.size():
			if river_pts[k][0].distance_to(h.home) < river_pts[herons[-1].k][0].distance_to(h.home): herons[-1].k = k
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
	_index_ducks()
	# perf round (load time): the animal pools are filled lazily, a few glbs per physics frame
	# (_fill, from the title's first frames on), not all 64 before the title
	for i in BIRD_POOL:
		var bk: String = BIRDS[i % BIRDS.size()] + ("" if i < LOW_BIRDS else "_lod1")  # nobody gets close to those high in the trees
		_queue_spawn(bk, func():
			var b := _spawn(bk, {"state": "off", "t": 0.0, "low": i < LOW_BIRDS})
			if not b.low: _no_shadow(b)
			birds.append(b))
	for i in DUCK_POOL:
		var dk: String = "mallard_hen" if i % 2 else "mallard"
		_queue_spawn(dk, func(): ducks.append(_spawn(dk, {"state": "off"})))  # hens: every other
	for i in SQUIRREL_POOL:
		_queue_spawn("grey_squirrel", func(): squirrels.append(_spawn("grey_squirrel", {"state": "off", "t": 0.0})))
	for i in BUTTERFLY_POOL:
		var bfk: String = "butterfly_monarch" if i % 2 == 0 else "butterfly_swallowtail"
		_queue_spawn(bfk, func():
			var f := _spawn(bfk, {"state": "off", "t": randf() * 60.0, "sit": 0.0, "down": 0.0, "look": 0.0})
			_no_shadow(f)
			butterflies.append(f))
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
		_queue_spawn("turtle_on_log", func():
			turtles.append(_spawn("turtle_on_log", {"state": "off", "t": 0.0, "pos": Vector2.ZERO}))
			for m: GeometryInstance3D in turtles[-1].node.find_children("*", "MeshInstance3D", true, false): m.lod_bias = 4.0)  # small, and looked at from the bank
	for i in DEER_POOL:
		var drk: String = "white_tailed_deer" if i % 3 else "white_tailed_buck"
		_queue_spawn(drk, func(): deer.append(_spawn(drk, {"state": "off", "t": 0.0, "pos": Vector2.ZERO})))
	_queue_spawn("white_tailed_fawn", func(): deer.append(_spawn("white_tailed_fawn", {"state": "off", "t": 0.0, "pos": Vector2.ZERO})))
	for i in FOX_POOL:
		_queue_spawn("red_fox", func(): foxes.append(_spawn("red_fox", {"state": "off", "t": 0.0, "pos": Vector2.ZERO, "dir": Vector2.RIGHT})))

var _todo: Array[Callable] = []
var _todo_kinds: Array[String] = []
var _scenes := {}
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
	if is_inside_tree():
		for visitor in get_tree().get_nodes_in_group("basket_visitors"):
			if not visitor.is_queued_for_deletion(): out.append([visitor.kind, visitor])
		for guide in get_tree().get_nodes_in_group("trail_rabbits"):
			if guide.is_visible_in_tree() and not guide.is_queued_for_deletion(): out.append(["swamp_rabbit", guide])
	for id in dogs:
		out.append(["dog", dogs[id].node])
	for e in rabbits:
		if _is_out(e): out.append(["swamp_rabbit", e.node])
	for e in turtles:
		if e.state == "on": out.append(["turtle", e.node])
	for e in deer:
		if e.state in ["graze", "alert", "run"]: out.append(["white_tailed_deer", e.node])
	for e in foxes:
		if e.state in ["walk", "run"]: out.append(["red_fox", e.node])
	return out

static func _is_out(e: Dictionary) -> bool:
	return e.state not in ["off", "gone"]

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
	e.kind = kind.trim_suffix("_lod1")
	if e.anim:
		for c in e.anim.get_animation_list():
			e.anim.get_animation(c).loop_mode = Animation.LOOP_NONE if c in ["takeoff", "slide", "jump", "sing"] else Animation.LOOP_LINEAR
	return e

func _clip(e: Dictionary, c: String, blend := 0.2):
	if e.anim and e.anim.has_animation(c) and e.anim.current_animation != c:
		e.anim.play(c, blend)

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
	var going := Vector2(p.velocity.x, p.velocity.z).limit_length(9.0) if p is CharacterBody3D else Vector2.ZERO
	if going.length() < 1.0: going = Vector2(-p.global_basis.z.x, -p.global_basis.z.z) * 0.5  # who stands looks that way
	_watch_riders(dt)
	_crossing_wait -= dt
	_visit_wait -= dt
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_retarget_birds(here, going)
		_retarget(here)
	elif _t <= 0.5 and _t + dt > 0.5: _retarget_deer(Vector2(here.x, here.z))  # not all in one frame
	elif _t <= 0.25 and _t + dt > 0.25: _retarget_foxes(Vector2(here.x, here.z))
	for e in birds:
		_bird_tick(e, here, going, dt)
	for e in ducks:
		if e.state == "on": _duck_tick(e, dt)
	for e in herons:
		if e.node != null: _heron_tick(e, dt)
	for e in turtles:
		if e.state != "off": _turtle_tick(e, dt)
	for e in squirrels:
		_squirrel_tick(e, dt)
	for e in rabbits:
		_rabbit_tick(e, dt)
	for e in deer:
		_deer_tick(e, dt)
	for e in foxes:
		_fox_tick(e, dt)
	for e in butterflies:
		if e.state == "on": _butterfly_tick(e, here, dt)
	_dogs(dt)

# Include the long reaches between river vertices. Keep the per-second
# search local even when riders are on different sides of town.
func _index_ducks():
	for q: Vector3 in FALLS_POOL:
		var at := Vector2(q.x, q.z)
		_duck_grid.get_or_add(Vector2i((at / DUCK_RANGE).floor()), []).append([at, Vector2.RIGHT, q.y + .085])
	for rp in river_pts:
		var length: float = rp[0].distance_to(rp[2])
		var n := ceili(length / 25.0)
		for i in n:
			var at: Vector2 = rp[0].lerp(rp[2], (i + .5) / n)
			if not world._in_falls(at):
				_duck_grid.get_or_add(Vector2i((at / DUCK_RANGE).floor()), []).append([at, rp[1], NAN])
	for lp in lake_pts:
		_duck_grid.get_or_add(Vector2i((lp[0] / DUCK_RANGE).floor()), []).append([lp[0], Vector2.ZERO, lp[1] + .085])

func _retarget_ducks():
	var seen := {}
	var spots := []
	for player in _paces:
		var cell := Vector2i((_paces[player][0] / DUCK_RANGE).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell + Vector2i(x, y)
				if seen.has(key): continue
				seen[key] = true
				for spot in _duck_grid.get(key, []):
					var gap := _rider_gap(spot[0])
					if gap < DUCK_RANGE: spots.append(spot + [gap])
	spots.sort_custom(func(a, b): return a[3] < b[3])
	# Reuse distant ducks as new water comes into view, never a duck close
	# to someone else. Allow a margin so the flock stays put at the boundary.
	var keep := DUCK_RANGE
	if spots.size() >= ducks.size() and not ducks.is_empty():
		keep = maxf(48.0, spots[ducks.size() - 1][3])
	var taken := {}
	for e in ducks:
		if e.state == "on" and _rider_gap(e.pos) > keep + 15.0:
			e.state = "off"
			_show(e, false)
		if e.state == "on": taken[e.pos] = true
	for e in ducks:
		if e.state != "off": continue
		while spots and taken.has(spots[0][0]): spots.pop_front()
		if not spots: break
		var s: Array = spots.pop_front()
		taken[s[0]] = true
		e.merge({"pos": s[0], "dir": s[1], "y": s[2], "state": "on", "t": 0.0,
			"offset": Vector2.ZERO, "target": Vector2.ZERO, "follow": null, "rest": 0.0, "check": 0.0}, true)
		if is_nan(e.y): e.y = world.river_level(e.pos, e.dir) + .185
		e.node.global_position = Vector3(e.pos.x, e.y, e.pos.y)
		e.node.rotation.y = _facing(e.dir) if e.dir != Vector2.ZERO else randf() * TAU
		e.node.reset_physics_interpolation()
		_show(e, true)
		_clip(e, "float")

# Pick a short step four times per second. A mallard stays in its own pool
# and glides back to its drift after the rider has passed or left the game.
func _duck_tick(e: Dictionary, dt: float):
	e.t += dt
	e.rest -= dt
	e.check -= dt
	if e.check <= 0.0:
		e.check = .25
		if e.rest <= 0.0:
			var closest := 19.0
			for p in _paces:
				var gap: float = _paces[p][0].distance_to(e.pos)
				if gap >= closest or absf(p.global_position.y - e.y) > 5.0 or _paces[p][2].length() < 1.0: continue
				closest = gap
				e.follow = p
				e.rest = REST_S + FOLLOW_S
		if e.rest < REST_S or not is_instance_valid(e.follow) or not _paces.has(e.follow) or _paces[e.follow][0].distance_to(e.pos) > 25.0:
			e.follow = null
		e.target = e.dir * 3.0 * sin(e.t * .08)
		if e.follow:
			var rider: Array = _paces[e.follow]
			var to: Vector2 = rider[0] - e.pos - rider[2].normalized() * 1.5
			if e.dir != Vector2.ZERO: to = to.project(e.dir)
			e.target = to.limit_length(6.5)
		var next: Vector2 = e.pos + e.offset.move_toward(e.target, .6)
		if not (world._in_pond(next) if e.dir == Vector2.ZERO else world._in_river_water(next, -.3)):
			e.target = e.offset if e.follow else Vector2.ZERO
	var delta: Vector2 = e.target - e.offset
	if delta.length_squared() > .00001:
		e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(delta), dt * 3.5)
		var speed := 1.85 if e.follow else minf(.85, delta.length() * 3.0)
		e.offset = e.offset.move_toward(e.target, dt * speed)
	var at: Vector2 = e.pos + e.offset
	e.node.global_position = Vector3(at.x, e.y, at.y)

func _retarget(here: Vector3):
	var h2 := Vector2(here.x, here.z)
	_retarget_ducks()
	for e in herons:  # instantiated only near the player
		var d: float = e.home.distance_to(h2)
		if e.state == "gone":
			if d > 400.0: e.state = "off"
		elif e.node == null:
			if d < 200.0 and _scene_ready("great_blue_heron"): _heron_comes(e)
		elif d > 260.0 and e.state == "stand":
			_heron_goes(e, "off")
	# squirrels: park points within 80 m
	var parks: Array = main.content.places.get("parks", []) if main.content else []
	var park_near := parks.filter(func(pk): return Vector2(pk.c[0], pk.c[1]).distance_to(h2) < 150.0)
	for k in squirrels.size():
		var e: Dictionary = squirrels[k]
		if e.state == "visit": continue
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
				var plant: Transform3D = arr[idx]
				var o: Vector3 = plant * BLOOMS[id][idx % 3 * 2]  # one flower head of each plant
				var cell := Vector2i(floori(o.x / 64.0), floori(o.z / 64.0))
				if not _flower_grid.has(cell): _flower_grid[cell] = []
				_flower_grid[cell].append_array([o, plant.basis * BLOOMS[id][idx % 3 * 2 + 1]])
			_flower_indexed[id] = arr.size()
		var cx0 := floori((h2.x - 40.0) / 64.0)
		var cx1 := floori((h2.x + 40.0) / 64.0)
		var cz0 := floori((h2.y - 40.0) / 64.0)
		var cz1 := floori((h2.y + 40.0) / 64.0)
		for cx in range(cx0, cx1 + 1):
			for cz in range(cz0, cz1 + 1):
				var bucket: Array = _flower_grid.get(Vector2i(cx, cz), [])
				for k in range(0, bucket.size(), 2):
					var o: Vector3 = bucket[k]
					var dx := o.x - h2.x
					var dz := o.z - h2.y
					if dx * dx + dz * dz < 1600.0:
						fl.append([o, bucket[k + 1]])
	for e in butterflies:  # each stays with its flower while the rider is about
		if e.state == "on" and (fl.is_empty() or Vector2(e.center.x - h2.x, e.center.z - h2.y).length() > 50.0):
			e.state = "off"
			_show(e, false)
		if e.state == "off" and not fl.is_empty():
			var f: Array = fl.pop_at(randi() % fl.size())
			if butterflies.any(func(b): return b.state == "on" and b.center == f[0]): continue
			var up: Vector3 = f[1].normalized()
			e.merge({"state": "on", "center": f[0], "sit": 0.0, "down": e.t + randf_range(2.0, 14.0), "tilt": Basis.looking_at(Vector3.UP.slide(up), up).get_rotation_quaternion()}, true)
			_show(e, true)
			_clip(e, "flutter")
			if e.anim: e.anim.seek(randf())
	_retarget_rabbits(h2)
	_seat_visitor()
	_retarget_turtles(h2)

# Squirrels and rabbits only use short, dry runs without a wall, road or
# steep drop in the way. Check once at the start, never on every step.
func _open_run(a: Vector2, b: Vector2) -> bool:
	var start: Vector3 = main.ground(a)
	var end: Vector3 = main.ground(b)
	for i in 7:
		var f := i / 6.0
		var q := a.lerp(b, f)
		if not _dry(q) or world.in_carriageway(q, .5) or not world.trees_near(q, .45).is_empty(): return false
		if absf(main.ground(q).y - lerpf(start.y, end.y, f)) > .55: return false
	if absf(start.y - end.y) > 1.25: return false
	var ray := PhysicsRayQueryParameters3D.create(start + Vector3.UP * .42, end + Vector3.UP * .42, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# The last two rabbits wait on opposite verges a few metres apart. Lay the
# crossings along the real trail, including its bends, ahead of either rider.
var _crossing_wait := 5.0
func _trail_pair():
	if _crossing_wait > 0.0 or rabbits.size() < 2 or main.travel_pending: return
	if rabbits[-1].state != "off" or rabbits[-2].state != "off": return
	var race := main.get_node_or_null("ExploreSecrets/SwampRabbitRace")
	if race and (race.out or race.phase != "idle"): return
	var trail := TRAIL.new()
	var players := _paces.keys()
	if players.size() > 1: players.shuffle()
	for player in players:
		var v: Vector2 = _paces[player][2]
		if v.length() < 2.0: continue
		var d := clampf(v.length() * 2.0 + 14.0, 27.0, 52.0)
		if not trail.lay(main, _paces[player][0], v.normalized(), d + 9.0) or trail.length < d + 7.0: continue
		_crossing_wait = 2.0
		var pair := []
		for side: float in [-1.0, 1.0]:
			var way := trail.heading(d)
			var across := (way.orthogonal() * side + way * .24).normalized()
			var start := trail.at(d) - across * 4.4
			if _rider_gap(start) < 20.0 or not _open_run(start, start + across * 8.8): break
			pair.append([start, across])
			d += 5.0
		if pair.size() < 2: continue
		for i in pair.size():
			var e: Dictionary = rabbits[-1 - i]
			e.merge({"state": "sit", "t": float(i), "pos": pair[i][0], "across": pair[i][1]}, true)
			e.node.global_position = main.ground(e.pos)
			e.node.rotation.y = _facing(e.across)
			e.node.reset_physics_interpolation()
			_show(e, true)
		_crossing_wait = randf_range(32.0, 55.0)
		return

# Swamp rabbits: dawn, dusk and night (sun under 12 deg, or before 9:00), on dry grass 11-14 m off the river centreline
# (outside the 14 m river ribbon) within 120 m. Once one has run off it stays gone until the player moves on (300 m).
func _retarget_rabbits(h2: Vector2):
	_trail_pair()
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el < 12.0 or main.hour < 9.0
	var spots := []
	if want:  # on the river segments near the player (vertices alone missed long straight reaches: no rabbits at all)
		for i in river_pts.size():
			var a: Vector2 = river_pts[i][0]
			var b: Vector2 = river_pts[i][2]
			var d: Vector2 = river_pts[i][1]
			var closest := Geometry2D.get_closest_point_to_segment(h2, a, b)
			if closest.distance_to(h2) > 140.0: continue
			for t in [-20.0, 0.0, 20.0]:
				var c: Vector2 = closest + d * t
				if c.distance_to(h2) < 120.0 and spots.size() < 16:
					spots.append(c + d.orthogonal() * (12.5 if (i + int(t)) % 2 == 0 else -12.5))
	for k in rabbits.size():
		var e: Dictionary = rabbits[k]
		if e.state == "visit": continue
		if k >= rabbits.size() - 2:
			if e.state != "off" and _rider_gap(e.pos) > 75.0:
				e.state = "off"
				_show(e, false)
			continue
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

func _rabbit_tick(e: Dictionary, dt: float):
	if e.state == "off" or e.state == "gone":
		return
	if e.state == "visit":
		_visit_tick(e, dt)
		return
	e.t += dt
	var body: Node3D = e.node.get_child(0) if e.anim == null else null  # the procedural fallback animates its body
	if e.state == "sit":  # nibbling: the head dips, the ears twitch
		if body:
			body.rotation.x = -0.12 * maxf(0.0, sin(e.t * 2.6))
		else:
			_clip(e, "nibble" if fmod(e.t, 5.0) < 3.0 else "sit")
		var near := _nearest_rider(e.pos)
		var crossing: bool = e.get("across", Vector2.ZERO) != Vector2.ZERO
		if near[0].length() < (maxf(11.0, near[1] * 2.0 + 5.0) if crossing else 6.0):
			var away: Vector2 = -near[0]
			e.away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			if crossing: e.away = e.across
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
				if e.get("across", Vector2.ZERO) != Vector2.ZERO:
					e.across = Vector2.ZERO
					e.state = "sit"
					e.t = 0.0
					e.node.global_position = main.ground(e.pos)
					return
				e.state = "gone"
				e.node.visible = false
				rabbits_fled += 1
				return
		var xz: Vector2 = e.pos + e.away * 1.1 * u
		e.node.global_position = main.ground(xz) + (Vector3.UP * sin(u * PI) * 0.28 if body else Vector3.ZERO)  # the clip has its own bound
		if body:
			body.rotation.x = lerpf(0.35, -0.3, u)
var rabbits_fled := 0

# --- birds in the trees (models and clips: assets-src/wildlife/birds.py; the places on the limbs: assets-src/wildlife/perches.py)
# The first of each kind keep to low limbs beside the rider's way, where they can be seen from the bike; the others have
# the whole crown. When a rider comes close at speed a low one flies on ahead, for a quiet one it stays where it is.
const LOW_BIRDS := 4
const LOW := [1.4, 5.6]  # m over the ground
const LOW_R := 42.0      # a low bird farther off than this comes after the rider
const BIRD_PACE := 8.0   # m/s
var _shapes := {}        # tree id -> [the places of the mesh it wears near the player, its size in that mesh], [] without any
var _seats := {}         # tree -> [its spot, its seats]

static func _no_shadow(e: Dictionary):  # too high up or too small for anybody to miss it
	for m: MeshInstance3D in e.node.find_children("*", "MeshInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shape(id: String) -> Array:
	if not _shapes.has(id):
		if world._tt_h.is_empty(): return []
		var mesh := id
		var size := 1.0
		if not SEATS.has(id):  # world_builder._near_ref: near the player every age wears the medium mesh
			mesh = id.substr(0, id.rfind("_")) + "_medium"
			size = float(world._tt_h.get(id, 0.0)) / float(world._tt_h.get(mesh, 1.0))
		_shapes[id] = [SEATS[mesh], size] if SEATS.has(mesh) and size > 0.0 else []
	return _shapes[id]

# world/canopy.gdshader makes each tree a little wider or taller than it was planted (`variety`): the same numbers.
static func _grown(at: Vector2) -> Vector3:
	var wide := 1.0 + (fposmod(52.9829189 * fposmod(at.x * 0.06711056 + at.y * 0.00583715, 1.0), 1.0) - 0.5) * 0.24
	var high := 1.0 + (fposmod(52.9829189 * (fposmod(at.x * 0.00583715 + at.y * 0.06711056, 1.0) + 0.37), 1.0) - 0.5) * 0.12
	return Vector3(wide, high, wide)

# Where a bird can sit in tree i, low places first: [place, the way it looks there (rotation.y), can it look the other way
# too, m over the ground, the sides from which it is seen, the tree's turn]. Worked out once for each tree.
func _seats_in(i: int) -> Array:
	var at: Vector2 = world.tree_spots[i]
	var known: Array = _seats.get(i, [])
	if known and known[0] == at: return known[1]
	var out := []
	var shape := _shape(world.tree_species[i])
	var stand: Array = PLANTED.planted(world, i)
	if world.forest_stands.has(i):
		var f: Vector3 = world.forest_stands[i]
		stand = [f.x, f.y, f.z]
	if shape and stand.size() > 2:
		var foot := Vector3(at.x, stand[0], at.y)
		var turn := Basis(Vector3.UP, stand[2])
		var size: Vector3 = _grown(at) * stand[1] * shape[1]
		for s: Array in shape[0]:
			var place := Vector3(s[0], s[1], s[2]) * size
			out.append([foot + turn * place + Vector3.DOWN * 0.004, stand[2] + s[3], s[4] == 1, place.y, s[5], stand[2]])
	_seats[i] = [at, out]
	return out

static func _in_view(seat: Array, eye: Vector3) -> bool:  # neither the trunk nor a limb hides it from there
	var side := roundi((atan2(seat[0].x - eye.x, seat[0].z - eye.z) - seat[5]) / (PI / 4.0))
	return seat[4] >> posmod(side, 8) & 1 == 1

func _perches(at: Vector2, r: float, dogwoods := false) -> Array:  # trees with a limb to sit on within r, nearest first
	var far := []
	for i in world.trees_near(at, r):
		var id: String = world.tree_species[i]
		if (dogwoods or id.begins_with("willow_oak") or id.begins_with("red_maple")) and _shape(id):
			far.append([world.tree_spots[i].distance_squared_to(at), i])
	far.sort()
	return far.map(func(f): return f[1])

func _free_seats(e: Dictionary, i: int) -> Array:
	return _seats_in(i).filter(func(s):
		if e.low and (s[3] < LOW[0] or s[3] > LOW[1]): return false
		return not birds.any(func(o): return o != e and o.state != "off" and o.seat[0].distance_squared_to(s[0]) < (20.0 if e.low and o.low else 0.6)))

func _retarget_birds(here: Vector3, going: Vector2):
	var h2 := Vector2(here.x, here.z)
	var want := int(BIRD_POOL * bird_share())
	var near := _perches(h2, BIRD_R) if want else []
	for k in birds.size():
		var e: Dictionary = birds[k]
		if k >= want or not e.low and k - LOW_BIRDS >= near.size():  # one to a tree, beside the low ones
			if e.state != "off":
				e.state = "off"
				_show(e, false)
		elif e.low:
			var to: Vector2 = Vector2(e.seat[0].x, e.seat[0].z) - h2 if e.state != "off" else Vector2.INF
			if to.length() > LOW_R or going.length() > 2.5 and to.length() > 12.0 and to.dot(going) < 0.0: _low_bird(e, here, going)
		elif e.state == "off" or e.tree not in near:
			var i: int = near[k - LOW_BIRDS]
			var free := _free_seats(e, i)
			if free: _sit(e, i, free.pick_random(), Vector3.INF)
		if e.state != "perch": continue
		var off: float = e.seat[0].distance_squared_to(here)
		if e.anim: e.anim.active = off < 2500.0  # nobody sees a small bird turn its head farther off
		if off < 200.0 and going.length() < 2.0 and e.seat[2] and e.hop <= 0.0 and absf(angle_difference(e.look, atan2(e.seat[0].x - here.x, e.seat[0].z - here.z))) > 1.9:
			e.look += PI  # somebody stopped behind its back: it hops round to have a look
			e.hop = 1.0

# A low limb beside the rider's way, some way ahead of one who rides and close by one who stands: a place that is in full
# view from a few metres before the tree. Rather on the left: on the right of the picture are the map and the cards.
func _low_bird(e: Dictionary, here: Vector3, going: Vector2) -> bool:
	var h2 := Vector2(here.x, here.z)
	var pace := going.length()
	var way := going.normalized()
	var order := []
	for i: int in _perches(h2, LOW_R, true):
		var to: Vector2 = world.tree_spots[i] - h2
		var along := to.dot(way)
		if along > (9.0 if pace > 2.5 else -5.0):
			var aside := to.cross(way)
			order.append([absf(along - 6.0 - 3.0 * pace) + 1.5 * absf(absf(aside) - 3.0) + (3.0 if aside < 0.0 else 0.0) + randf() * 3.0, i, along])
	order.sort()
	for o: Array in order.slice(0, 10):
		var eye := here + Vector3(way.x, 0, way.y) * maxf(o[2] - 6.0, 0.0)
		var best := []
		var least := INF
		for s: Array in _free_seats(e, o[1]):
			var score: float = absf(s[3] - 2.6) + 0.3 * eye.distance_to(s[0]) + randf()
			if score < least and _in_view(s, eye) and (e.state == "off" or s[0] != e.seat[0]):
				least = score
				best = s
		if best:
			_sit(e, o[1], best, eye)
			return true
	if e.state != "off" and e.seat[0].distance_to(here) > BIRD_R:
		e.state = "off"
		_show(e, false)
	return false

# On to that seat: through the air when there is somebody to see it, else it sits there already.
func _sit(e: Dictionary, i: int, seat: Array, seen_from: Vector3):
	var new: bool = e.state == "off"
	var back: bool = seat[2] and randf() < 0.5
	if seat[2] and seen_from.is_finite():  # with its face to the rider
		back = absf(angle_difference(seat[1], atan2(seat[0].x - seen_from.x, seat[0].z - seen_from.z))) > PI / 2
	e.tree = i
	e.seat = seat
	e.look = seat[1] + (PI if back else 0.0)
	_show(e, true)
	if new or not seen_from.is_finite():
		_alight(e)
		if e.anim: e.anim.seek(randf() * 8.0, true)
		return
	e.from = e.node.global_position
	if e.from.distance_to(seat[0]) > 30.0:  # it was left behind: it comes in over the trees beyond
		var beyond: Vector3 = (seat[0] - seen_from).slide(Vector3.UP).normalized()
		e.from = seat[0] + beyond.rotated(Vector3.UP, randf_range(-0.7, 0.7)) * 10.0 + Vector3.UP * 4.5
	e.state = "fly"
	e.t = 0.0
	_clip(e, "fly", 0.08)

func _alight(e: Dictionary):
	e.state = "perch"
	e.t = randf_range(16.0, 40.0) if e.low else randf_range(5.0, 15.0)
	e.hop = 0.0
	e.node.global_position = e.seat[0]
	e.node.rotation = Vector3(0, e.look, 0)
	_clip(e, "perch", 0.12)

func sing(id: int, call: String):  # audio/audio.gd: this call has begun, and it is the bird with this node that is heard
	for e in birds:
		if e.state == "perch" and e.anim and e.node.get_instance_id() == id and call.trim_prefix("bird_") == e.kind.trim_prefix("carolina_"):
			_clip(e, "sing", 0.15)
			e.anim.clear_queue()
			e.anim.queue("perch")

func _bird_tick(e: Dictionary, here: Vector3, going: Vector2, dt: float):
	if e.state == "perch":
		e.t -= dt
		if e.hop > 0.0:
			e.hop = maxf(e.hop - dt / 0.3, 0.0)
			e.node.rotation.y = e.look - PI * smoothstep(0.0, 1.0, e.hop)
			e.node.global_position = e.seat[0] + Vector3.UP * 0.07 * sin(e.hop * PI)
		if e.low and e.t > 1.0 and going.length() > 3.2 and e.seat[0].distance_squared_to(here) < 36.0:
			if _low_bird(e, here, going): return
			e.t = 1.0
		if e.t > 0.0: return
		if e.low:
			if not _low_bird(e, here, going): e.t = 8.0
			return
		var i: int = e.tree  # to another limb, or to another tree within 25 m
		if randf() < 0.65:
			var others := _perches(world.tree_spots[i], 25.0)
			if others: i = others.pick_random()
		var free := _free_seats(e, i).filter(func(s): return s[0] != e.seat[0])
		if free: _sit(e, i, free.pick_random(), here)
		else: e.t = randf_range(3.0, 8.0)
	elif e.state == "fly":
		var span: float = e.from.distance_to(e.seat[0])
		e.t = minf(e.t + dt * BIRD_PACE / maxf(span, 2.5), 1.0)
		var u := lerpf(e.t, smoothstep(0.0, 1.0, e.t), 0.6)
		var at: Vector3 = e.from.lerp(e.seat[0], u) + Vector3.UP * sin(u * PI) * minf(span * 0.12, 1.8)
		var step: Vector3 = at - e.node.global_position
		var land := smoothstep(0.8, 1.0, e.t)  # it turns onto the limb and brakes with its breast up
		e.node.global_position = at
		e.node.rotation.y = lerp_angle(atan2(e.from.x - e.seat[0].x, e.from.z - e.seat[0].z), e.look, land)
		e.node.rotation.x = clampf(atan2(step.y, maxf(Vector2(step.x, step.z).length(), 0.001)), -0.6, 0.6) * 0.7 * (1.0 - land) + 0.45 * sin(land * PI)
		if e.t >= 1.0: _alight(e)

# --- herons: up to the ankles in the shallows, side on to the bank. They take their time: they stand, on one leg if nobody
# hurries them, and they fish. One that was disturbed flies off along the river and is back when the rider has been elsewhere.
# Falls Park has two of its own: one above the falls, across from the brick path, and one at the lip of the pool below them,
# for whoever slides down the rope from the Liberty Bridge (it leaves downriver, under the bridge).
const FALLS_HERONS := [
	{"home": Vector2(10.4, 25.0), "mid": Vector2(15.4, 24.6), "flow": Vector2(0.3, 0.95), "k": 0, "state": "off", "t": 0.0, "node": null, "anim": null},
	{"home": Vector2(25.1, 78.9), "mid": Vector2(25.1, 74.0), "flow": Vector2.RIGHT, "k": 0, "pool": -10.9, "up": 8.0, "state": "off", "t": 0.0, "node": null, "anim": null}]
const HERON_FLEE := [4.5, 10.0]
const HERON_LOOPS := {"stand": 9.0, "fish": 10.0}  # s
const WADE := 0.16         # m of water round its feet
const HERON_PACE := 7.0    # m/s in the air
const HERON_UP := 12.0     # m over the water: above the trail's bridges
var herons_flown := 0

func _heron_comes(e: Dictionary):
	var side: Vector2 = (e.home - e.mid).normalized()
	var water: float = e.pool if e.has("pool") else world.river_level(e.mid, e.flow) + world.Y.river
	var at: Vector2 = e.home
	var y := water - WADE
	if not e.has("pool"):  # (the heightmap knows nothing of the pool)
		for off: float in [5.0, 4.0, 3.0, 2.0]:  # where the bank reaches out into the river it stands farther in
			at = e.mid + side * off
			if world.terrain.height(at.x, at.y) < water - 0.05: break
		y = maxf(world.terrain.height(at.x, at.y), y)
	var new := _spawn("great_blue_heron", {})
	e.merge({"node": new.node, "anim": new.anim, "state": "stand", "t": 0.0, "until": 0.0, "act": "stand", "still": 0.0, "water": water}, true)
	e.node.global_position = Vector3(at.x, y, at.y)
	e.node.rotation.y = _facing((e.flow if randf() < 0.5 else -e.flow) - side * 0.45)
	_show(e, true)
	_heron_act(e, "fish" if randf() < 0.5 else "stand")
	if e.anim: e.anim.seek(randf() * 3.0)

func _heron_act(e: Dictionary, act: String):
	e.act = act
	e.until = e.t + HERON_LOOPS[act] * (1 if act == "fish" else randi_range(1, 2))
	_clip(e, act, 0.4)
	if e.anim: e.anim.seek(0.0)

func _heron_goes(e: Dictionary, state: String):
	e.node.queue_free()
	e.merge({"node": null, "anim": null, "state": state}, true)

func _heron_tick(e: Dictionary, dt: float):
	e.t += dt
	var node: Node3D = e.node
	var at := Vector2(node.global_position.x, node.global_position.z)
	var near := _nearest_rider(at)
	var d: float = near[0].length()
	if e.state == "stand":
		e.still = e.still + dt if near[1] < 0.7 else (0.0 if near[1] > 2.0 else e.still)
		if d < _flee_at(HERON_FLEE, near[1]) and e.still < FORGIVEN:
			e.merge({"state": "air", "t": 0.0, "way": 1 if e.has("pool") or e.flow.dot(near[0]) < 0.0 else -1}, true)
			_clip(e, "takeoff", 0.1)
			if e.anim: e.anim.queue("fly")  # its first pose is the last one of the take-off
			herons_flown += 1
		elif e.t > e.until:
			_heron_act(e, "fish" if e.act == "stand" or randf() < 0.3 else "stand")
		return
	var next: Array = river_pts[clampi(e.k + e.way, 0, river_pts.size() - 1)]
	if next[0].distance_to(at) < 14.0: e.k = clampi(e.k + e.way, 0, river_pts.size() - 1)
	var to: Vector2 = next[0] - at if next[0].distance_to(at) < 400.0 else Vector2(-sin(node.rotation.y), -cos(node.rotation.y))
	var off := smoothstep(0.3, 2.2, e.t)  # the feet leave the water 0.3 s into the leap
	var turn := clampf(angle_difference(node.rotation.y, _facing(to)) * 1.5, -0.9, 0.9) * off
	node.rotation.y += turn * dt
	node.rotation.z = lerpf(node.rotation.z, turn * 0.35, 1.0 - exp(-3.0 * dt))
	var up: float = e.get("up", HERON_UP)
	var climb := 2.4 * smoothstep(0.3, 0.7, e.t) * (1.0 - smoothstep(up - 3.0, up, node.global_position.y - e.water))
	node.global_position += Vector3(-sin(node.rotation.y) * HERON_PACE * off, climb, -cos(node.rotation.y) * HERON_PACE * off) * dt
	if e.t > 5.0 and d > 130.0 or e.t > 30.0: _heron_goes(e, "gone")

# --- sliders: warm seasons by day, two to a log, on the Reedy and on Furman lake, within 150 m. On the river the log lies off
# the far bank with its front to the rider: over the near bank nobody on the trail can look down on the water.
const SLIDE_AT := [4.5, 10.0]
const LOG_DRAFT := 0.085   # m of the log under water
const LOG_EVERY := 60.0

func _retarget_turtles(h2: Vector2):
	var warm: bool = main.env != null and main.env.season != "winter" and main.env.sun_elevation() > 8.0
	var spots := []  # [place, water, the way to the rider]
	if warm:
		for rp: Array in log_spots:
			if rp[0].distance_to(h2) < 150.0 and not world._in_falls(rp[0]):  # the falls: the heightmap is uncut there (a log 4 m over the pool)
				var side: Vector2 = rp[1].orthogonal()
				if side.dot(rp[0] - h2) < 0.0: side = -side
				var water: float = world.river_level(rp[0], rp[1]) + world.Y.river
				for off: float in [5.0, 4.0, 3.0, 2.0]:
					var at: Vector2 = rp[0] + side * off
					if world.terrain.height(at.x, at.y) < water - 0.05:
						spots.append([at, water, -side])
						break
		for lp in lake_pts:
			if lp[0].distance_to(h2) < 150.0: spots.append([lp[0], lp[1], h2 - lp[0]])
	for e in turtles:
		if e.state != "off" and (not warm or e.pos.distance_to(h2) > 170.0):
			e.state = "off"
			_show(e, false)
		if e.state == "off" and spots:
			var s: Array = spots.pop_at(randi() % spots.size())
			if turtles.any(func(o): return o.state != "off" and o.pos.distance_to(s[0]) < 20.0): continue  # (or its twin off the other bank)
			e.merge({"state": "on", "pos": s[0], "t": 0.0}, true)
			e.node.global_position = Vector3(s[0].x, s[1] - LOG_DRAFT, s[0].y)
			e.node.rotation.y = _facing(s[2]) + randf_range(-0.25, 0.25)
			_show(e, true)
			_clip(e, "bask", 0.0)
			if e.anim: e.anim.seek(randf() * 12.0)

func _turtle_tick(e: Dictionary, dt: float):
	e.t += dt
	var near := _nearest_rider(Vector2(e.node.global_position.x, e.node.global_position.z))
	var d: float = near[0].length()
	if e.state == "on":
		if d < _flee_at(SLIDE_AT, near[1]):
			e.state = "away"
			e.t = 0.0
			_clip(e, "slide", 0.1)
		return
	for s: float in SPLASH_S:
		if e.t >= s and e.t - dt < s:
			var audio := get_node_or_null("/root/Audio")
			if audio: audio.play_event("party_duck_splash", e.node.global_position, -10.0, 1.25)
	if e.t > 25.0 and d > 28.0:
		e.state = "on"
		_clip(e, "bask", 0.0)
const SPLASH_S := [0.6, 1.1]

# --- butterflies: round and round their flower, and every little while down onto it with the wings opening and closing
const BLOOMS := {  # three flower heads of each mesh in world/market: the top of its cone, the way it looks
	"wildflowers_black_eyed_susan": [Vector3(0.007, 0.680, 0.111), Vector3(0.04, 0.81, 0.59), Vector3(-0.523, 0.546, 0.078), Vector3(-0.83, 0.54, 0.12), Vector3(0.512, 0.436, 0.346), Vector3(0.64, 0.64, 0.43)],
	"wildflowers_coneflower": [Vector3(0.007, 0.783, 0.123), Vector3(0.04, 0.75, 0.66), Vector3(-0.535, 0.627, 0.079), Vector3(-0.86, 0.49, 0.13), Vector3(0.522, 0.684, 0.353), Vector3(0.67, 0.59, 0.45)]}
const FLUTTER := 1.7  # times life size: as wide as a flower here, to be seen from the bike

func _butterfly_tick(e: Dictionary, here: Vector3, dt: float):
	e.t += dt
	if e.t > e.down + 14.0 or e.sit > 0.0 and e.center.distance_squared_to(here) < 1.0: e.down = e.t + randf_range(6.0, 16.0)
	e.sit = move_toward(e.sit, 1.0 if e.t > e.down else 0.0, dt / 1.8)
	var on := smoothstep(0.0, 1.0, e.sit)
	var round_ := Vector3(sin(e.t * 0.9) * 1.3, 0.35 + 0.28 * sin(e.t * 2.3), cos(e.t * 0.7) * 1.3)
	var at: Vector3 = e.center + round_ * (1.0 - on)
	var way: Vector3 = at - e.node.global_position
	if e.sit < 1.0 and Vector2(way.x, way.z).length_squared() > 0.000001: e.look = lerp_angle(e.look, atan2(-way.x, -way.z), 1.0 - exp(-5.0 * dt))
	e.node.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, e.look).slerp(e.tilt, on)).scaled(Vector3.ONE * FLUTTER), at)  # on the flower it lies as the flower does, head up
	_clip(e, "rest" if e.sit >= 1.0 else "flutter", 0.15)

# Sit and Watch has already allowed time for the camera to settle. A squirrel
# by day or a rabbit at dusk comes in, looks around, then retraces its run.
var _visit_wait := 0.0
func _seat_visitor():
	if _visit_wait > 0.0: return
	var sit := get_node_or_null("/root/Interact/explore/sit")
	if not sit or not sit.watching or sit.idle < 5.0: return
	var p: Node3D = main.me()
	if not p or not p.parked or main.travel_pending: return
	_visit_wait = randf_range(34.0, 58.0)
	var at := Vector2(p.global_position.x, p.global_position.z)
	var front := -Vector2(p.global_basis.z.x, p.global_basis.z.z).normalized()
	var stop := at + front * 3.6
	if absf(main.ground(stop).y - p.global_position.y) > 1.2: return
	var spare := {}
	# Prefer one the player can already see. Otherwise borrow a distant
	# member of the pool and let it enter from the side of the bench.
	var visitors: Array = rabbits.slice(0, 2) if main.env and main.env.sun_elevation() < 5.0 else squirrels
	for e in visitors:
		if e.state == "off" or (e.state == "sit" and _rider_gap(e.pos) >= 25.0):
			spare = e
		elif e.state == "sit" and front.dot(e.pos - at) > 0.0 and e.pos.distance_to(stop) < 10.0 and _open_run(e.pos, stop):
			_visit(e, p, e.pos, stop)
			return
	if spare.is_empty(): return
	var side := front.orthogonal() * (1.0 if randf() < .5 else -1.0)
	for hand: float in [-1.0, 1.0]:
		var start := stop + side * hand * 7.0 + front
		if _rider_gap(start) < 6.0 or not _open_run(start, stop): continue
		_visit(spare, p, start, stop)
		return

func _visit(e: Dictionary, p: Node3D, start: Vector2, stop: Vector2):
	e.merge({"state": "visit", "sitter": p, "home": start, "pos": start, "stop": stop, "t": 4.0}, true)
	e.node.global_position = main.ground(start)
	e.node.rotation = Vector3(0, _facing(stop - start), 0)
	e.node.reset_physics_interpolation()
	_show(e, true)
	_clip(e, "hop" if e.kind == "swamp_rabbit" else "run")

func _visit_tick(e: Dictionary, dt: float):
	if not is_instance_valid(e.sitter) or not e.sitter.parked or not _paces.has(e.sitter) or _paces[e.sitter][0].distance_to(e.stop) > 5.0:
		e.t = 0.0
	for p in _paces:
		if p != e.sitter and _paces[p][0].distance_to(e.pos) < 5.0: e.t = 0.0
	if e.t > 0.0 and e.pos == e.stop:
		e.t -= dt
		_clip(e, "sit")
		e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(_paces[e.sitter][0] - e.pos), dt * 6.0)
		return
	var target: Vector2 = e.home if e.t <= 0.0 else e.stop
	_clip(e, "hop" if e.kind == "swamp_rabbit" and e.t > 0.0 else "run")
	e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(target - e.pos), dt * 14.0)
	e.pos = e.pos.move_toward(target, (4.0 if e.t <= 0.0 else 2.4) * dt)
	e.node.global_position = main.ground(e.pos)
	if e.t <= 0.0 and e.pos == e.home:
		e.state = "sit"
		e.sitter = null
		_clip(e, "sit")

func _squirrel_tick(e: Dictionary, dt: float):
	if e.state == "visit":
		_visit_tick(e, dt)
	elif e.state == "sit" and _rider_gap(e.pos) < 6.0:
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

# --- deer and foxes (models and clips: assets-src/wildlife/forest.py, whose PACE and POUNCE are the speeds here)
# How near a rider may come depends on how the rider moves: [m when quiet, m at speed]. Whoever has stood still for
# FORGIVEN seconds is part of the scenery: deer graze on, the fox hunts on, and a few slow steps up to PATIENT are allowed.
const DEER_FLEE := [8.0, 18.0]
const FOX_FLEE := [9.0, 15.0]
const FORGIVEN := 5.0
const PATIENT := 5.0
const LEAP_S := 1.04               # the deer's first leap from standing; the run takes over from it
const POUNCE := [0.92, 1.62, 2.1]  # the fox is in the air between these seconds of its jump, and this far
var _paces := {}                   # rider -> [place, recent m/s, current velocity]; braking late still counts
var deer_fled := 0

func _show(e: Dictionary, on: bool):  # a hidden animal's player sleeps too
	e.node.visible = on
	if e.anim: e.anim.active = on

static func _facing(way: Vector2) -> float:
	return atan2(-way.x, -way.y)

static func _ahead(e: Dictionary) -> Vector2:
	return Vector2(-sin(e.node.rotation.y), -cos(e.node.rotation.y))

func _watch_riders(dt: float):
	var before := _paces
	_paces = {}
	for p: Node3D in main.local_riders():
		var at := Vector2(p.global_position.x, p.global_position.z)
		var was: Array = before.get(p, [at, 0.0])
		var velocity := Vector2.ZERO
		if p is CharacterBody3D and not p.get("parked") and not p.get("indoors") and p.get("mode") not in ["plane", "jetpack"]:
			velocity = Vector2(p.velocity.x, p.velocity.z)
		_paces[p] = [at, maxf(minf(at.distance_to(was[0]) / maxf(dt, 0.001), 12.0), was[1] - 4.0 * dt), velocity]

func _rider_gap(at: Vector2) -> float:
	var best := INF
	for p in _paces:
		best = minf(best, at.distance_squared_to(_paces[p][0]))
	return sqrt(best)

func _nearest_rider(at: Vector2) -> Array:  # [way to the rider, m/s]
	var best := [Vector2(9999, 0), 0.0]
	for r: Array in _paces.values():
		if (r[0] - at).length_squared() < best[0].length_squared(): best = [r[0] - at, r[1]]
	return best

# How long the nearest rider has stood still; slow steps use it up again, anything faster spends it at once.
static func _patience(e: Dictionary, pace: float, dt: float) -> float:
	return 0.0 if pace > 2.0 else clampf(e.still + (dt if pace < 0.7 else -dt), 0.0, 12.0)

static func _flee_at(near: Array, pace: float) -> float:
	return remap(clampf(pace, 2.5, 6.0), 2.5, 6.0, near[0], near[1])

func _dry(at: Vector2) -> bool:  # an animal can run here: no wall, no water (a road it may cross)
	return world._free_spot(at, false) and not world._in_pond(at) and not world._in_river_water(at)

func _clear(at: Vector2) -> bool:  # a place to stand: no wall, road, trail, water or trunk
	return world._free_spot(at) and not world._in_pond(at) and not world._in_river_water(at) and world.trees_near(at, 1.5).is_empty()

func _meadow(at: Vector2) -> bool:  # clear, and dry and fairly level for three metres around: nobody grazes on a bank
	if not _clear(at): return false
	var y: float = main.ground(at).y
	for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		if not _dry(at + side * 3.0) or absf(main.ground(at + side * 3.0).y - y) > 0.8: return false
	return true

func _open_way(at: Vector2, way: Vector2, metres: float) -> Vector2:  # way, or the smallest turn from it that is clear and not steep
	var y: float = main.ground(at).y
	for a: float in [0.0, 0.7, -0.7, 1.5, -1.5, PI]:
		var w := way.rotated(a)
		if _clear(at + w * metres * 0.5) and _clear(at + w * metres) and absf(main.ground(at + w * metres).y - y) < metres * 0.3: return w
	return Vector2.ZERO

func _past_rider(at: Vector2, way: Vector2, metres: float) -> Vector2:  # nobody strolls straight up to a rider
	var to: Vector2 = _nearest_rider(at)[0]
	return -way if to.length() < metres and way.dot(to) > 0.0 else way

# On the ground at e.pos and leaning with the slope: read from the way it has just gone, or, standing, from the ground
# under its fore and hind feet.
func _on_ground(e: Dictionary, went := 0.0):
	var at: Vector3 = main.ground(e.pos)
	if went > 0.0:
		e.lean = lerpf(e.lean, clampf(atan2(at.y - e.node.global_position.y, went), -0.5, 0.5), 0.1)
	else:
		var f := _ahead(e) * 0.3
		e.lean = clampf(atan2(main.ground(e.pos + f).y - main.ground(e.pos - f).y, 0.6), -0.5, 0.5)
	e.node.global_position = at
	e.node.rotation.x = e.lean

func _step(e: Dictionary, way: Vector2, metres: float):
	e.pos += way * metres
	_on_ground(e, metres)

func _turn_to(e: Dictionary, to: Vector2, pace: float, dt: float) -> bool:  # steps round on the spot; true once it faces that way
	var turn := angle_difference(e.node.rotation.y, _facing(to))
	if absf(turn) < (0.25 if e.act == "turn" else 0.7):
		return true
	e.act = "turn"
	e.act_t = 0.0
	e.node.rotation.y += clampf(turn, -pace * dt, pace * dt)
	_on_ground(e)
	_clip(e, "walk", 0.2)
	return false

# Where it runs: away from the rider, to where the most trees are, if nothing stands in the way.
func _to_cover(at: Vector2, away: Vector2) -> Vector2:
	var ways := []
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var way := away.rotated(a)
		ways.append([minf(_cover(at + way * 25.0) + _cover(at + way * 45.0), 120.0) - absf(a) * 25.0, way])
	ways.sort_custom(func(p, q): return p[0] > q[0])
	var best: Vector2 = ways[0][1]
	var most := 0
	for w: Array in ways:
		var open := 0
		for metres: float in [6.0, 14.0, 26.0]:
			if not _dry(at + w[1] * metres): break
			open += 1
		if open == 3: return w[1]
		if open > most:
			most = open
			best = w[1]
	return best

func _flight(e: Dictionary, way: Vector2, near: Array, dt: float) -> Vector2:  # on the run it goes round trunks and other deer, and turns off before a wall or water
	if int(e.t / 0.15) == int((e.t - dt) / 0.15):  # it looks ahead seven times a second
		return way
	var posts := []
	for i in world.trees_near(e.pos + way * 4.0, 3.8): posts.append(world.tree_spots[i])
	for o in deer:
		if _is_out(o) and not is_same(o, e) and o.pos.distance_to(e.pos + way * 3.0) < 2.8: posts.append(o.pos)
	for post: Vector2 in posts:
		var rel: Vector2 = post - e.pos
		var side := way.cross(rel)
		if absf(side) < 1.1 and rel.dot(way) > 0.5:
			way = way.rotated((absf(side) - 1.1) / maxf(rel.dot(way), 1.5) * (1.0 if side > 0.0 else -1.0))
	return way if _dry(e.pos + way * 6.0) else _to_cover(e.pos, -near[0].normalized())

# Out of sight: that far off among the trees, or twice as far. An animal that vanished in the open would be seen to vanish.
func _slipped_away(e: Dictionary, near: Array, metres: float) -> bool:
	var d: float = near[0].length()
	return d > metres * 2.0 or d > metres and _cover(e.pos) > 50.0 or e.t > 12.0

# Deer: dawn and dusk (sun between -6 and 14 deg, morning or evening), open ground (canopy < 30 %) with forest (> 50 %)
# 20 m to one side, 50-150 m from the player, off the roads and footprints. Gone once they bolt until the player moves 400 m.
# A doe's fawn is there in spring and summer; in spring the bucks have no antlers yet, so ours stays away.
func _retarget_deer(h2: Vector2):
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el > -6.0 and el < 14.0 and _wild(h2)
	var season: String = main.env.season if main.env else "fall"
	var looks := 2  # places looked at closely in one go: each costs half a millisecond
	for e in deer:
		var far: float = e.pos.distance_to(h2)
		if e.state == "gone":
			if far > 400.0: e.state = "off"
			continue
		var fawn: bool = e.kind == "white_tailed_fawn"
		var due: bool = want and (season in ["spring", "summer"] if fawn else season != "spring" or e.kind != "white_tailed_buck")
		if e.state != "off":
			if e.state != "run" and far > (260.0 if due else 90.0):  # nobody sees it go
				e.state = "off"
				_show(e, false)
			continue
		if not due:
			continue
		var herd: Array = deer.filter(func(o): return o.state == "graze" and o.kind != "white_tailed_fawn")
		var at := Vector2.INF
		if fawn:
			for o in herd:
				if o.kind == "white_tailed_deer":
					e.mother = o
					at = o.pos + Vector2.from_angle(randf() * TAU) * 1.7
					break
		elif looks > 0 and herd:  # near the others: a small group; in summer the buck keeps a little apart
			var apart: bool = season == "summer" and "white_tailed_buck" in [e.kind, herd[0].kind]
			at = herd[0].pos + Vector2.from_angle(randf() * TAU) * (randf_range(9.0, 14.0) if apart else randf_range(3.0, 8.0))
			looks -= 1
			if not _has_room(e, at) or not _meadow(at): at = Vector2.INF
		elif looks > 0:
			at = _deer_ground(h2, looks)
			looks = 0
		if at != Vector2.INF:
			e.merge({"pos": at, "home": at, "state": "graze", "t": 0.0, "act": "graze", "act_t": randf_range(2.0, 9.0), "still": 0.0, "lean": 0.0}, true)
			e.node.rotation.y = randf() * TAU
			_on_ground(e)
			_show(e, true)
			_clip(e, "graze")
			if e.anim: e.anim.seek(randf() * 8.0)  # never two in step

func _deer_ground(h2: Vector2, looks: int) -> Vector2:  # open ground beside forest that can be seen from here, cheap questions first
	var ahead := _view()
	for k in 40:
		var way := Vector2.from_angle(randf() * TAU)
		var c := h2 + way * randf_range(_unseen(way, ahead, 50.0, 100.0), 150.0)
		if _cover(c) >= 30.0 or _cover(h2.lerp(c, 0.4)) > 50.0 or _cover(h2.lerp(c, 0.7)) > 50.0 or not _wild(c):
			continue
		var d := Vector2.from_angle(randf() * TAU) * 20.0
		if _cover(c + d) <= 50.0 and _cover(c - d) <= 50.0:
			continue
		if _meadow(c): return c
		looks -= 1
		if looks <= 0: break
	return Vector2.INF

func _view() -> Vector2:  # where the camera looks
	var cam := get_viewport().get_camera_3d()
	return -Vector2(cam.global_basis.z.x, cam.global_basis.z.z).normalized() if cam else Vector2.ZERO

static func _unseen(way: Vector2, ahead: Vector2, near: float, far: float) -> float:  # nobody pops up close by in front of the camera
	return far if way.dot(ahead) > 0.4 else near

func _has_room(e: Dictionary, at: Vector2) -> bool:  # no other deer stands there
	return deer.all(func(o): return is_same(o, e) or not _is_out(o) or o.pos.distance_to(at) > 2.4)

# What a deer does while nothing worries it: it grazes, looks about, goes a few steps on. A fawn keeps to its doe and
# often lies down in the grass.
func _deer_calm(e: Dictionary, dt: float):
	var fawn: bool = e.kind == "white_tailed_fawn"
	var back: Vector2 = (e.mother.pos if fawn else e.home) - e.pos
	e.act_t -= dt
	if e.act == "walk":
		e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(e.way), 1.8 * dt)
		_step(e, _ahead(e), 0.75 * dt)
	elif fawn and back.length() > 3.5:
		e.act_t = minf(e.act_t, 0.8)
	if e.act_t > 0.0:
		return
	var was: String = e.act
	var dice := randf()
	if fawn:
		e.act = "walk" if back.length() > 2.6 else ("lie" if dice < 0.4 else ("graze" if dice < 0.6 else ("look" if dice < 0.8 else "idle")))
	elif was == "graze":
		e.act = "look" if dice < 0.45 else ("walk" if dice < 0.85 else "idle")
	else:
		e.act = "walk" if was != "walk" and dice < 0.3 else "graze"
	if e.act == "walk":
		e.way = back.normalized() if back.length() > (2.6 if fawn else 7.0) else _open_way(e.pos, _past_rider(e.pos, Vector2.from_angle(randf() * TAU), 12.0), 3.0)
		if e.way == Vector2.ZERO or not fawn and not _has_room(e, e.pos + e.way * 2.5): e.act = "graze"
	e.act_t = {"graze": 9.0 * randi_range(1, 2), "look": 6.4, "idle": 6.4, "lie": 7.0 * randi_range(2, 4),
		"walk": clampf((back.length() - 1.6) / 0.75, 0.8, 6.0) if fawn else randf_range(1.6, 3.6)}[e.act]
	if was in ["walk", "turn"] and e.act != "walk": _on_ground(e)
	_clip(e, e.act, 0.8)

func _deer_tick(e: Dictionary, dt: float):
	if e.state in ["off", "gone"]:
		return
	e.t += dt
	var near := _nearest_rider(e.pos)
	var to: Vector2 = near[0]
	var d: float = to.length()
	if e.state == "run":
		_deer_run(e, near, dt)
		return
	e.still = _patience(e, near[1], dt)
	var trust: bool = e.still >= FORGIVEN
	var flee := PATIENT if trust else _flee_at(DEER_FLEE, near[1])
	if d < flee:
		_deer_bolt(e.pos, -to)
	elif e.state == "graze" or e.t < 0.0:
		_deer_calm(e, dt)
		if e.state == "graze" and d < flee + 12.0 and not trust:
			e.state = "alert"
			e.t = randf_range(-0.5, 0.0)  # one head after the other
	else:
		if _turn_to(e, to, 2.0, dt) and e.act != "alert":
			e.act = "alert"
			_clip(e, "alert", 0.3)
		if d > flee + 22.0 or trust:
			e.state = "graze"
			e.act_t = randf_range(0.0, 1.5) if e.act == "alert" else 0.0

func _deer_bolt(from: Vector2, away: Vector2):  # the whole group goes the same way: a doe first, the others a moment later
	var way := _to_cover(from, away.normalized() if away.length() > 0.01 else Vector2.RIGHT)
	for i in deer.size():
		var e: Dictionary = deer[i]
		if e.state not in ["graze", "alert"] or e.pos.distance_to(from) > 40.0:
			continue
		e.state = "run"
		e.act = "alert"
		e.away = way.rotated(randf_range(-0.15, 0.15))
		e.t = {"white_tailed_deer": 0.1 - 0.1 * i, "white_tailed_fawn": -0.12}.get(e.kind, -0.35)
		_clip(e, "alert", 0.1)
		deer_fled += 1

func _deer_run(e: Dictionary, near: Array, dt: float):  # one great leap, then 9 m/s into the trees with the flag up
	if e.t < 0.0:
		return
	if e.act == "alert":
		e.act = "jump"
		_clip(e, "jump", 0.08)
	elif e.act == "jump" and e.t > LEAP_S:
		e.act = "run"
		_clip(e, "run", 0.08)
		if e.anim: e.anim.seek(0.09)
	e.away = _flight(e, e.away, near, dt)
	e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(e.away), 10.0 * dt)
	var speed := 9.0 * clampf((e.t - 0.12) / 0.22, 0.0, 1.0)
	if speed > 0.0: _step(e, e.away, speed * dt)
	if _slipped_away(e, near, 45.0):
		e.state = "gone"
		_show(e, false)

# Foxes: from dusk to first light (sun under 2 deg), 6 m off the trail outside town, 40-120 m from the player. They trot
# along the edge, sniff about, listen, and now and then pounce on a mouse. A rider who comes along gently is watched.
func _retarget_foxes(h2: Vector2):
	var el: float = main.env.sun_elevation() if main.env else 20.0
	var want: bool = el < 2.0 and _wild(h2)
	for e in foxes:
		var far: float = e.pos.distance_to(h2)
		if e.state == "gone":
			if far > 400.0: e.state = "off"
			continue
		if e.state != "off":
			if e.state != "run" and far > (160.0 if want else 90.0):
				e.state = "off"
				_show(e, false)
			continue
		if want:
			var ahead := _view()
			var spots := []  # [on the trail, its way]
			for l in main.wj.trail:
				for i in l.size() - 1:
					if absf(l[i][0] - h2.x) > 500.0 or absf(l[i][1] - h2.y) > 500.0: continue
					var a := Vector2(l[i][0], l[i][1])
					var b := Vector2(l[i + 1][0], l[i + 1][1])
					var q := a.lerp(b, randf())  # anywhere between: out here the vertices are ~60 m apart (b36)
					var dd := q.distance_to(h2)
					if dd < 120.0 and dd > _unseen((q - h2) / maxf(dd, 0.1), ahead, 40.0, 75.0) and a != b: spots.append([q, (b - a).normalized()])
			spots.shuffle()
			for s: Array in spots.slice(0, 2):
				var way: Vector2 = s[1] if randf() < 0.5 else -s[1]
				var at: Vector2 = s[0] + way.orthogonal() * 6.0
				if not _meadow(at): continue
				e.merge({"pos": at, "home": at, "state": "walk", "t": 0.0, "dir": way, "act": "", "act_t": 0.0, "still": 0.0, "lean": 0.0}, true)
				e.node.rotation.y = _facing(way)
				_on_ground(e)
				_show(e, true)
				_fox_act(e, "walk")
				break

const FOX_ACTS := {"graze": 6.4, "look": 6.0, "jump": 2.9, "sit": 12.8}

func _fox_act(e: Dictionary, act: String):
	if act == "walk":  # up and down the trail's edge, never far from where it came out
		var way: Vector2 = e.dir if e.pos.distance_to(e.home) < 25.0 else e.pos.direction_to(e.home)
		way = _open_way(e.pos, _past_rider(e.pos, way.rotated(randf_range(-0.2, 0.2)), 28.0), 9.0)
		if way == Vector2.ZERO: act = "graze"
		else: e.dir = way
	if e.act == "walk" and act != "walk": _on_ground(e)
	e.act = act
	e.act_t = FOX_ACTS.get(act, randf_range(4.0, 7.5))
	_clip(e, act, 0.6 if act == "sit" else 0.3)

func _fox_tick(e: Dictionary, dt: float):
	if e.state in ["off", "gone"]:
		return
	e.t += dt
	e.act_t -= dt
	var near := _nearest_rider(e.pos)
	var to: Vector2 = near[0]
	var d: float = to.length()
	if e.state == "run":  # 8 m/s into the brush
		e.dir = _flight(e, e.dir, near, dt)
		e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(e.dir), 12.0 * dt)
		_step(e, e.dir, 8.0 * clampf(e.t / 0.25, 0.05, 1.0) * dt)
		if _slipped_away(e, near, 35.0):
			e.state = "gone"
			_show(e, false)
		return
	e.still = _patience(e, near[1], dt)
	var trust: bool = e.still >= FORGIVEN + 3.0
	if e.act == "jump" and e.act_t > 0.0:  # whatever comes, it lands first
		var at: float = FOX_ACTS.jump - e.act_t
		if at > POUNCE[0] and at < POUNCE[1]: _step(e, _ahead(e), POUNCE[2] / (POUNCE[1] - POUNCE[0]) * dt)
		return
	if d < (PATIENT if trust else _flee_at(FOX_FLEE, near[1])):
		e.state = "run"
		e.t = 0.0
		e.dir = _to_cover(e.pos, -to.normalized() if d > 0.01 else e.dir)
		_clip(e, "run", 0.12)
		return
	if d < 28.0 and not trust:  # it stops and listens; if the rider stops too, it sits down for a proper look
		if _turn_to(e, to, 3.0, dt):
			if e.still > 2.0 and e.act != "sit": _fox_act(e, "sit")
			elif e.act not in ["look", "sit"]: _fox_act(e, "look")
		return
	if e.act == "walk":
		e.node.rotation.y = rotate_toward(e.node.rotation.y, _facing(e.dir), 3.0 * dt)
		_step(e, _ahead(e), 1.2 * dt)
	if e.act_t > 0.0:
		return
	var dice := randf()
	match e.act:
		"walk": _fox_act(e, "graze" if dice < 0.65 else ("look" if dice < 0.85 else "sit"))
		"graze": _fox_act(e, "jump" if dice < 0.7 and _clear(e.pos + _ahead(e) * POUNCE[2]) else "walk")
		"jump": _fox_act(e, "graze" if dice < 0.35 else "walk")
		_: _fox_act(e, "walk" if dice < 0.6 else "graze")

# Dog walkers: NPC ids with hash % 4 == 0 (build 3: was % 10) while they are out walking (not seated). The dog goes at its owner's
# side, as fast as its paws, round them and not through them; when they stop for a while it sits, and then it lies down.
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
		var awake := npc.visible and _dog_near(npc.global_position, observers, radius)
		e.node.visible = awake
		e.leash.visible = awake
		if e.anim: e.anim.active = awake
		if not awake:
			dog_metrics.sleeping += 1
			continue
		# A sleeping dog follows its owner without simulating a trip across town.
		var heel := npc.global_position + npc.global_basis * HEEL
		if not was_awake or e.node.global_position.distance_squared_to(npc.global_position) > DOG_FAR_M * DOG_FAR_M:
			e.node.global_position = Vector3(heel.x, npc.global_position.y, heel.z)
			e.node.global_position.y = _paws(e, Vector2(heel.x, heel.z), true)
			e.node.rotation.y = npc.global_rotation.y
			e.node.reset_physics_interpolation()
			e.v = 0.0
		var at := Vector2(e.node.global_position.x, e.node.global_position.z)
		var gap := Vector2(heel.x, heel.z) - at
		var far := gap.length()
		var stroked: bool = e.node.has_meta("petted")  # crowd/dogs.gd
		var npc_ap: AnimationPlayer = npc.get_child(0).get_meta("anim") if npc.get_child_count() and npc.get_child(0).has_meta("anim") else null
		var off_they_go: bool = npc_ap != null and npc_ap.current_animation == "walk"
		var her := _beside(e.node.global_position, observers) if not off_they_go else Vector3.INF
		e.by = e.by + dt if her.is_finite() else 0.0
		# They turn on the spot when a rider passes: it does not get up for half a turn, and it does not run from her hand.
		var follows: bool = not stroked and e.by <= 0.0 and far > (0.1 if e.v > 0.0 else (0.4 if off_they_go else 1.3))
		e.v = move_toward(e.v, clampf(far * 2.2, 0.5, 3.4) if follows else 0.0, dt * 6.0)
		if e.v > 0.0 and far > 0.001 and not stroked:
			var way := gap / far
			var away := at - Vector2(npc.global_position.x, npc.global_position.z)
			if away.length() < 0.7 and away.dot(way) < 0.0:  # its owner stands in the way
				var past := away.orthogonal().normalized()
				way = (past * (1.0 if past.dot(way) >= 0.0 else -1.0) + away.normalized() * 0.3).normalized()
			at += way * minf(far, e.v * dt)
			e.node.global_position = Vector3(at.x, _paws(e, at), at.y)
			e.node.rotation.y = lerp_angle(e.node.rotation.y, atan2(-way.x, -way.y), 1.0 - exp(-9.0 * dt))
			e.still = 0.0
		else:
			e.still += dt * e.calm
			if e.by > 0.0 and e.by < HELLO_S and not stroked:
				e.still = minf(e.still, BREEDS.WAITS[0][1] - 0.1)
				e.node.rotation.y = lerp_angle(e.node.rotation.y, atan2(at.x - her.x, at.y - her.z), 1.0 - exp(-5.0 * dt))
			elif e.still < BREEDS.WAITS[0][1] and not stroked: e.node.rotation.y = lerp_angle(e.node.rotation.y, npc.global_rotation.y, 1.0 - exp(-4.0 * dt))
		if e.anim: BREEDS.play(e.anim, e.v if not stroked else 0.0, BREEDS.waits(e.still) if not stroked else "happy")
		e.leash.hold(npc, e.node)

# The height of the ground under a dog, asked for once in 30 cm: whatever its owner walks on (a plaza, a deck), but no bench.
func _paws(e: Dictionary, at: Vector2, at_once := false) -> float:
	if at_once or at.distance_squared_to(e.get("gxz", Vector2.INF)) > 0.09:
		e.gxz = at
		var y: float = e.npc.global_position.y
		var paved: float = main.content._walk_y(at).y if main.content.has_method("_walk_y") else NAN
		var bare: float = paved if absf(paved - y) < 0.4 else main.ground(at).y
		e.gy = bare if absf(bare - y) < 0.9 else y
		dog_metrics.ground_updates += 1
	return e.gy if at_once else lerpf(e.node.global_position.y, e.gy, 0.25)

# Whoever stands next to a dog; INF: nobody.
static func _beside(at: Vector3, observers: Array) -> Vector3:
	var best := Vector3.INF
	var least := HELLO_M
	for point: Vector3 in observers:
		if at.distance_to(point) >= least: continue
		least = at.distance_to(point)
		best = point
	return best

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
			var own: Array = DOG_OWNERS.get(id, [DOG_KINDS[(absi(hash(id)) / 4) % DOG_KINDS.size()], ""])
			var kind: String = own[0]
			var resolved_kind := kind if ResourceLoader.exists(W % kind) else "dog"
			if not _scene_ready(resolved_kind):
				spawned = true
				continue
			var e := _spawn(resolved_kind, {"v": 0.0, "still": 0.0, "by": 0.0, "calm": 0.8 + absi(hash(id)) % 50 * 0.01})
			e.node.set_meta("of", id)  # crowd/dogs.gd
			if own[1] != "": e.node.set_meta("called", own[1])
			var leash := LEASH.new(BREEDS.DYE.get(kind, Color("c8402f")))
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
		"swamp_rabbit": rabbits.filter(_is_out).size(), "turtle": turtles.filter(func(t): return t.state == "on").size(),
		"deer": deer.filter(func(d): return d.state in ["graze", "alert", "run"]).size(), "fox": foxes.filter(func(f): return f.state in ["walk", "run"]).size()}
	for k in BIRDS:
		c[k] = birds.filter(func(b): return b.state != "off" and b.kind == k).size()
	return c
