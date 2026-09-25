# Ambient life (Codex game/assets/v2/wildlife/, small fixed pools around the player, re-targeted once a second):
#  birds (blue jay, cardinal, mockingbird): up to 24 perched in willow oaks / red maples within 60 m, short
#    hops between trees, most at dawn, none at night; the 4 nearest perched birds carry Audio's bird bed;
#  mallards: floating on the Reedy (drifting downstream) and Furman lake;
#  great blue herons: one per 400 m of river in the shallows, take off when the player comes within 8 m;
#  grey squirrels: in parks, run up the nearest tree when approached;
#  dog walkers: 10% of walking NPCs (by id) get a dog on a leash that trots to keep up and sits with them;
#  butterflies: over wildflowers in spring and summer by day.
extends Node3D

const W = "res://assets/v2/wildlife/%s.glb"
const BIRDS = ["blue_jay", "cardinal", "mockingbird"]
const BIRD_POOL = 24
const BIRD_R = 60.0
const DUCK_POOL = 10
const HERON_EVERY = 400.0
const SQUIRREL_POOL = 6
const BUTTERFLY_POOL = 16

var main: Node
var world: Node3D
var birds := []      # {node, anim, tree, state, t, from, to}
var ducks := []      # {node, pos, dir}
var herons := []     # {node, anim, home, state, t}
var squirrels := []  # {node, anim, pos, state, t, tree}
var butterflies := []
var dogs := {}       # npc id -> {node, anim, leash}
var _t := 0.0
var perch_trees := PackedInt32Array()  # tree_spots indices of willow oaks and red maples
var river_pts := []  # [pos Vector2, flow dir Vector2]
var lake_pts := []   # [pos Vector2, y]
var heron_homes := []

func _ready():
	name = "Wildlife"
	world = main.get_node("World")
	for i in world.tree_species.size():
		var sp: String = world.tree_species[i]
		if sp.begins_with("willow_oak") or sp.begins_with("red_maple"):
			perch_trees.append(i)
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
	for i in BIRD_POOL:
		birds.append(_spawn(BIRDS[i % 3], {"state": "off", "t": 0.0}))
	for i in DUCK_POOL:
		ducks.append(_spawn("mallard", {"state": "off"}))
	for h in heron_homes:
		herons.append({"home": h, "state": "off", "t": 0.0, "node": null, "anim": null})
	for i in SQUIRREL_POOL:
		squirrels.append(_spawn("grey_squirrel", {"state": "off", "t": 0.0}))
	for i in BUTTERFLY_POOL:
		butterflies.append(_spawn("butterfly_monarch" if i % 2 == 0 else "butterfly_swallowtail", {"state": "off", "t": randf() * 10.0}))

func _spawn(kind: String, e: Dictionary) -> Dictionary:
	var n: Node3D = load(W % kind).instantiate() if ResourceLoader.exists(W % kind) else Node3D.new()
	n.visible = false
	add_child(n)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	e.node = n
	e.anim = aps[0] if aps else null
	e.kind = kind
	if e.anim:
		for c in e.anim.get_animation_list():
			e.anim.get_animation(c).loop_mode = Animation.LOOP_NONE if c == "takeoff" else Animation.LOOP_LINEAR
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
			e.pos += e.dir * 0.25 * dt  # drift with the flow (lake ducks have dir 0)
			e.node.global_position = Vector3(e.pos.x, e.y, e.pos.y)
	for e in herons:
		_heron_tick(e, here, dt)
	for e in squirrels:
		_squirrel_tick(e, here, dt)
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
	for i in perch_trees:
		var tp: Vector2 = world.tree_spots[i]
		if tp.distance_to(h2) < BIRD_R:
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
	_bird_audio(here)
	# mallards: river points within 250 m (daytime and night: they sleep on the water), Furman lake if near
	var spots := []
	for rp in river_pts:
		if rp[0].distance_to(h2) < 250.0:
			spots.append([rp[0] + rp[1].orthogonal() * randf_range(-3, 3), rp[1], world.terrain.height(rp[0].x, rp[0].y) + 0.1 + 0.085])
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
			for xf: Transform3D in world.nature.get(id, []):
				if Vector2(xf.origin.x, xf.origin.z).distance_to(h2) < 40.0:
					fl.append(xf.origin)
	for k in butterflies.size():
		var e: Dictionary = butterflies[k]
		e.state = "on" if k < fl.size() else "off"
		e.node.visible = e.state == "on"
		if e.state == "on":
			e.center = fl[k]
			_clip(e, "flutter")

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
		for i in perch_trees:
			if i != e.tree and world.tree_spots[i].distance_to(here) < 25.0:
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

var _bird_calls: Array[AudioStreamPlayer3D] = []
func _bird_audio(here: Vector3):  # the 4 nearest perched birds carry the bird bed at their own position
	var audio := get_node_or_null("/root/Audio")
	if audio == null or not audio.has_method("stream"):
		return
	if _bird_calls.is_empty():
		for i in 4:
			var pl := AudioStreamPlayer3D.new()
			pl.unit_size = 6.0
			pl.volume_db = -14.0
			pl.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"
			add_child(pl)
			_bird_calls.append(pl)
	var perched := birds.filter(func(b): return b.state == "perch")
	perched.sort_custom(func(a, b): return a.node.global_position.distance_squared_to(here) < b.node.global_position.distance_squared_to(here))
	var bed: String = "birds_dawn" if main.hour < 9.5 else "birds_day"
	for i in _bird_calls.size():
		var pl := _bird_calls[i]
		if i < perched.size():
			pl.global_position = perched[i].node.global_position
			if not pl.playing:
				pl.stream = audio.stream(bed)
				if pl.stream:
					pl.play(randf() * 5.0)
		elif pl.playing:
			pl.stop()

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
		for i in world.tree_spots.size():  # the nearest tree within 20 m
			if world.tree_spots[i].distance_to(e.pos) < 20.0 and (best < 0 or world.tree_spots[i].distance_to(e.pos) < world.tree_spots[best].distance_to(e.pos)):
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

# Dog walkers: NPC ids with hash % 10 == 0 while they are out walking (not seated).
func _dogs(dt: float):
	if main.content == null:
		return
	for id in main.content.npcs:
		var npc: Node3D = main.content.npcs[id]
		var has: bool = absi(hash(id)) % 10 == 0 and not npc.get_meta("sit", false)
		if has and not dogs.has(id):
			var e := _spawn("dog", {})
			e.node.visible = true
			e.node.global_position = npc.global_position + npc.global_basis * Vector3(0.9, 0, 0.6)
			var leash := MeshInstance3D.new()
			leash.mesh = CylinderMesh.new()
			leash.mesh.top_radius = 0.008
			leash.mesh.bottom_radius = 0.008
			leash.mesh.height = 1.0
			leash.material_override = StandardMaterial3D.new()
			leash.material_override.albedo_color = Color("#8A2B1E")
			add_child(leash)
			e.leash = leash
			e.npc = npc
			dogs[id] = e
		elif not has and dogs.has(id):
			dogs[id].node.queue_free()
			dogs[id].leash.queue_free()
			dogs.erase(id)
	for id in dogs.keys():
		var e: Dictionary = dogs[id]
		if not is_instance_valid(e.npc):
			e.node.queue_free()
			e.leash.queue_free()
			dogs.erase(id)
			continue
		var npc: Node3D = e.npc
		var want := npc.global_position + npc.global_basis * Vector3(0.9, 0, -0.4)
		var d := Vector2(want.x - e.node.global_position.x, want.z - e.node.global_position.z)
		var moving := d.length() > 0.3
		if moving:
			var step := d.normalized() * minf(d.length(), 2.2 * dt)
			e.node.global_position = main.ground(Vector2(e.node.global_position.x, e.node.global_position.z) + step)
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

func counts() -> Dictionary:
	var c := {"birds": birds.filter(func(b): return b.state != "off").size(), "mallard": ducks.filter(func(d): return d.state == "on").size(),
		"heron": herons.filter(func(h): return h.node != null).size(), "squirrel": squirrels.filter(func(s): return s.state != "off").size(),
		"butterfly": butterflies.filter(func(b): return b.state == "on").size(), "dog": dogs.size()}
	for k in BIRDS:
		c[k] = birds.filter(func(b): return b.state != "off" and b.kind == k).size()
	return c
