# Interactive touch. F within 1.8 m of a scattered tree trunk shakes it: a radial pulse in the
# disturbance field bends the crown (and everything around it), leaves fall in fall, blossoms in spring,
# a squirrel may bolt, and once per game day per tree an acorn (oaks) or pecan drops for a few Rabbit
# Bucks (stored as save.shaken {tree index: day}). Sitting is content.gd's (F at world.seats); this adds
# seats from any `seat*` empties Codex puts in gazebo.glb / picnic_shelter.glb (none yet).
extends Node

const SHAKE_R := 1.8
const NUT_BUCKS := {"acorn": 3, "pecan": 5}
const SQUIRREL := "res://assets/v2/wildlife/grey_squirrel.glb"
const SQUIRREL_P := 0.3
const FALL_LEAF := [Color("#C0452A"), Color("#D98A2B"), Color("#B5652A")]
const BLOSSOM := [Color("#F4C6D6"), Color("#FFFFFF"), Color("#E9A3C0")]

var ix: Node
var shakes := 0
var drops := 0
var added_seats := 0
var _grid := {}   # Vector2i (8 m) -> PackedInt32Array tree indices
var rng := RandomNumberGenerator.new()

func bind():
	_grid.clear()
	var ts: PackedVector2Array = ix.world.tree_spots
	for i in ts.size():
		var k := Vector2i((ts[i] / 8.0).floor())
		if not _grid.has(k):
			_grid[k] = PackedInt32Array()
		_grid[k].append(i)
	added_seats = 0
	for n in ix.world.get_children():
		if n.get_meta("module", "") in ["gazebo", "picnic_shelter"]:
			for s: Node3D in n.find_children("seat*", "Node3D", true, false):
				ix.world.seats.append([s.global_position, s.global_rotation.y])
				added_seats += 1

func nearest_tree(at: Vector2, r: float) -> int:
	var best := -1
	var ts: PackedVector2Array = ix.world.tree_spots
	var k := Vector2i((at / 8.0).floor())
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for i in _grid.get(k + Vector2i(dx, dz), PackedInt32Array()):
				if ts[i].distance_to(at) < r and (best < 0 or ts[i].distance_to(at) < ts[best].distance_to(at)):
					best = i
	return best

func tick(_dt: float):
	var p: CharacterBody3D = ix.p
	if not Input.is_action_just_pressed("use") or p.parked or p.mode != "walk" or ix.swim.swimming or ix.glide.active:
		return
	var c = ix.main.content
	if c and (c.talk.visible or c.menu.visible or c.sitting or not c.hammock.is_empty()):
		return
	if c and c.npcs.values().any(func(n): return n.global_position.distance_to(p.global_position) < c.TALK_R):
		return  # F talks to them instead
	var i := nearest_tree(ix.xz(p.global_position), SHAKE_R)
	if i >= 0:
		shake(i)

func shake(i: int) -> String:
	var ts: PackedVector2Array = ix.world.tree_spots
	var base: Vector3 = ix.main.ground(ts[i])
	var species: String = ix.world.tree_species[i] if i < ix.world.tree_species.size() else ""
	shakes += 1
	ix.field.pulse(base + Vector3.UP, 1.2)
	var season: String = ix.main.env.season if ix.main.env else "fall"
	var cols: Array = FALL_LEAF if season == "fall" else (BLOSSOM if season == "spring" else ([Color("#5E7F32")] if season == "summer" else []))
	if cols and not species.begins_with("loblolly"):
		for col in cols:
			var fx: GPUParticles3D = ix.particles(col, 14 if season != "summer" else 5, 3.5, 0.12, Vector3(0.4, -1.2, 0.2), 60.0, Vector2(0.2, 0.8), Vector3(3.0, 1.5, 3.0))
			fx.one_shot = true
			fx.explosiveness = 0.7
			ix.world.add_child(fx)
			fx.global_position = base + Vector3.UP * 5.0
			get_tree().create_timer(4.0).timeout.connect(fx.queue_free)
	if rng.randf() < SQUIRREL_P:
		_squirrel(base)
	ix.play("rustle", base + Vector3.UP * 3.0)
	var s: Dictionary = ix.st()
	var shaken: Dictionary = s.get("shaken", {})
	if int(shaken.get(str(i), -1)) == ix.day():
		ix.main.msg = "You shake the tree. Nothing else falls today."
		return ""
	for k in shaken.keys():  # only today's shakes matter
		if int(shaken[k]) != ix.day():
			shaken.erase(k)
	shaken[str(i)] = ix.day()
	s.shaken = shaken
	var nut := "acorn" if species.contains("oak") else "pecan"  # ponytail: no pecan species in the scatter yet
	drops += 1
	var bead := MeshInstance3D.new()
	bead.mesh = SphereMesh.new()
	bead.mesh.radius = 0.05
	bead.mesh.height = 0.1
	bead.material_override = StandardMaterial3D.new()
	bead.material_override.albedo_color = Color("#6B4A2A")
	ix.world.add_child(bead)
	bead.global_position = ix.p.global_position + Vector3.UP * 0.05
	get_tree().create_timer(1.5).timeout.connect(bead.queue_free)  # ponytail: auto-collected
	ix.award(NUT_BUCKS[nut], "A%s %s dropped! +%d Rabbit Bucks" % ["n" if nut == "acorn" else "", nut, NUT_BUCKS[nut]])
	ix.play("coin_pickup", ix.p.global_position)
	return nut

func _squirrel(at: Vector3):
	var sq: Node3D
	if ResourceLoader.exists(SQUIRREL):
		sq = load(SQUIRREL).instantiate()
		var ap := sq.find_children("*", "AnimationPlayer", true, false)
		if ap and ap[0].has_animation("run"):
			ap[0].get_animation("run").loop_mode = Animation.LOOP_LINEAR
			ap[0].play("run")
	else:
		sq = MeshInstance3D.new()
		sq.mesh = BoxMesh.new()
		sq.mesh.size = Vector3(0.15, 0.2, 0.4)
	ix.world.add_child(sq)
	var dir := Vector2.from_angle(rng.randf() * TAU)
	var to: Vector3 = ix.main.ground(Vector2(at.x, at.z) + dir * 12.0)
	sq.global_position = at + Vector3(dir.x, 0, dir.y) * 0.5
	sq.look_at(to)  # Codex wildlife faces -Z
	var tw := sq.create_tween()
	tw.tween_property(sq, "global_position", to, 1.6)
	tw.tween_callback(sq.queue_free)
