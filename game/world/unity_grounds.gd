# Unity Park's other paved places (December 2026 round): the Auro Bridge's two landings and the picnic shelters with their floors,
# walks and planting. assets-src/december24/unity/grounds.py lays unity_grounds.glb on the terrain and writes where shelters and
# lamps stand; shelter.py makes the shelter after the two that really stand in the park. Called beside honor_plaza.gd.
extends RefCounted

const Plaza = preload("res://world/honor_plaza.gd")
const HOME := "res://assets/v3/unity/"
const PARK := Rect2(-1232, -802, 280, 230)   # no generic picnic shelter in here
const PLAY := Vector2(-975.5, -743.9)
const NEAR := 62.0
const SEATS := [Vector3(-.67, .59, -1.8), Vector3(.77, .59, -1.8), Vector3(-.67, .59, 1.7), Vector3(.77, .59, 1.7)]
static var _plan := {}

static func plan() -> Dictionary:
	if _plan.is_empty(): _plan = JSON.parse_string(FileAccess.get_file_as_string(HOME + "unity_grounds.json"))
	return _plan

static func keep_rings() -> Array:
	return plan().keep.map(func(ring: Array): return PackedVector2Array(ring.map(func(p: Array): return Vector2(p[0], p[1]))))

static func add(w: Node3D):
	if w.server: return
	var grounds: Node3D = load(HOME + "unity_grounds.glb").instantiate()
	grounds.name = "unity_grounds"
	_show(grounds, NEAR, 260.0)
	# The last metres of the walk round the playground lie in the frame of market/unity_walk.res and share its material.
	var join := grounds.get_node("play_walk_join") as MeshInstance3D
	join.material_override = load("res://world/market/unity_walk.res").surface_get_material(0)
	join.position = Vector3(PLAY.x, w.terrain.height(PLAY.x, PLAY.y), PLAY.y)
	w.add_child(grounds)
	var model: PackedScene = load(HOME + "unity_shelter.glb")
	for s: Array in plan().shelters:
		var shelter: Node3D = model.instantiate()
		shelter.name = "unity_shelter"
		_show(shelter, 60.0, 420.0)
		shelter.transform = Transform3D(Basis(Vector3.UP, s[3]), Vector3(s[0], s[1], s[2]))
		w.add_child(shelter)
		for q: Vector3 in SEATS: w.seats.append([shelter.transform * q, s[3] + (PI / 2 if q.x > 0 else -PI / 2)])
		w._pool_mark(shelter.transform * Vector3(-.1, 2.3, 0))
	Plaza.lamps(w, "unity_lamps", plan().lamps)

# "x" is drawn near, "x_far" beyond; whatever has no far version (the floors) stays all the way.
static func _show(node: Node3D, near: float, far: float):
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		m.material_override = Plaza.paint()
		if m.name.ends_with("_far"):
			m.visibility_range_begin = near
			m.visibility_range_end = far
		elif node.has_node(NodePath(m.name + "_far")):
			m.visibility_range_end = near
		else:
			m.visibility_range_end = 600.0
			if m.name.ends_with("landings") or m.name.begins_with("play_"):  m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
