# The Honor Tower's plaza at Unity Park, drawn after the drone pictures of its dedication (December 2026 round; the older one was a
# dark disc with sawtooth edges). assets-src/december24/unity/plaza.py makes the paving, beds and planting (honor_plaza.glb, already
# lying on the terrain) and says where lamps and young trees stand (honor_plaza.json). Called from world_builder._landmarks.
extends RefCounted

const HOME := "res://assets/v3/unity/"
const PAINT := preload("res://world/park_grounds.gdshader")
const Canopy = preload("res://world/canopy.gd")
const TREE := "res://assets/v2/foliage/canopy/%s_limbed_medium.glb"
const NEAR := 58.0      # a sixth of the garden: every leaf up to here, plain tufts beyond
const FAR := 230.0
static var _paint: ShaderMaterial

static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = PAINT
	return _paint

static func plan() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(HOME + "honor_plaza.json"))

# The plaza's outline and the walk to Mayberry Street: no scattered tree, bush or prop on it (world_builder's keep rings).
static func keep_ring() -> PackedVector2Array:
	var ring := PackedVector2Array()
	for p: Array in plan().keep: ring.append(Vector2(p[0], p[1]))
	return ring

# How high the paving lies at a place, NAN beside it: world_builder.ground_y asks, so nobody is set down ankle-deep in concrete.
static var _floor: Dictionary = plan().floor      # read when the script loads: ground_y is also asked from worker threads
static var _floor_cm := PackedInt32Array(_floor.cm)
static var _floor_box := Rect2(_floor.x, _floor.z, _floor.wide - 1, _floor.deep - 1)

static func floor_y(at: Vector2) -> float:
	if not _floor_box.has_point(at): return NAN
	var q := at - _floor_box.position
	var i := int(q.x)
	var j := int(q.y)
	var wide := int(_floor.wide)
	if _floor_cm[roundi(q.y) * wide + roundi(q.x)] == 0: return NAN
	var sum := 0.0
	var share := 0.0
	for c in 4:     # along an edge only the corners that are paved count
		var cm := _floor_cm[(j + c / 2) * wide + i + c % 2]
		if cm == 0: continue
		var part := absf(1.0 - c % 2 - (q.x - i)) * absf(1.0 - c / 2 - (q.y - j))
		sum += part * cm
		share += part
	return sum / share * .01

static func add(w: Node3D, _lm: Dictionary, node: Node3D):
	if w.server or not w.HONOR_PLAZA: return
	var plaza: Node3D = load(HOME + "honor_plaza.glb").instantiate()
	plaza.name = "honor_plaza"
	plaza.position = node.position
	for m: MeshInstance3D in plaza.find_children("*", "MeshInstance3D", true, false):
		m.material_override = paint()
		var garden: bool = m.name.begins_with("honor_garden")
		if not garden:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 700.0
		elif m.name.ends_with("_far"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_begin = NEAR
			m.visibility_range_end = FAR
		else:
			m.visibility_range_end = NEAR
	w.add_child(plaza)
	var name_board: Node3D = load(HOME + "tower_sign.glb").instantiate()   # its name in clear letters, lights under the beam
	for m: MeshInstance3D in name_board.find_children("*", "MeshInstance3D", true, false):
		m.material_override = paint()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 240.0
		if m.name == "tower_panes":
			m.visible = false
			m.visibility_range_end = 600.0
			m.add_to_group("night_only")
	node.add_child(name_board)
	for side in [-1.0, 1.0]: w._pool_mark(node.transform * Vector3(0, 2.4, side * 4.6))
	var d := plan()
	lamps(w, "honor_lamps", d.lamps)
	for i in d.trees.size():
		tree(w, Vector2(d.trees[i][0], d.trees[i][1]), "dogwood", 4.6 + fmod(i * 1.7, 1.4), i * 2.1)

# Unity Park's own lamps, one draw for a row of them, lit from the shared pool of lights.
static func lamps(w: Node3D, title: String, spots: Array):
	var src: Node3D = load(HOME + "park_lamp.glb").instantiate()
	var body := StaticBody3D.new()
	body.name = title + "_solid"
	var centre := Vector3.ZERO
	var at: Array[Vector3] = []
	for p: Array in spots:
		at.append(Vector3(p[0], w.terrain.height(p[0], p[1]), p[1]))
		centre += at[-1] / spots.size()
	for part in ["park_lamp", "park_lamp_far"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (src.find_child(part, true, false) as MeshInstance3D).mesh
		mm.instance_count = at.size()
		for i in at.size(): mm.set_instance_transform(i, Transform3D(Basis(), at[i] - centre))
		var row := MultiMeshInstance3D.new()
		row.name = title + ("_far" if part.ends_with("far") else "")
		row.multimesh = mm
		row.material_override = paint()
		row.position = centre
		row.visibility_range_begin = 70.0 if part.ends_with("far") else 0.0
		row.visibility_range_end = 320.0 if part.ends_with("far") else 70.0
		w.add_child(row)
	src.free()
	for p in at:
		var c := CollisionShape3D.new()
		c.shape = CylinderShape3D.new()
		c.shape.radius = .16
		c.shape.height = 4.0
		c.position = p + Vector3.UP * 2.0
		body.add_child(c)
		w._pool_mark(p + Vector3.UP * 3.9)
	w.add_child(body)

static func tree(w: Node3D, p: Vector2, species: String, height: float, yaw: float):
	var path := TREE % species
	if not ResourceLoader.exists(path): return
	var t: Node3D = load(path).instantiate()
	t.name = "park_tree"
	t.scale *= height / maxf(1.0, Canopy.limbed_height(path.get_file().get_basename()))
	t.rotation.y = yaw
	t.position = Vector3(p.x, w.terrain.height(p.x, p.y) - .05, p.y)
	for part: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
		part.material_override = Canopy.material(path, Canopy.season)
		part.visibility_range_end = 190.0
	for b in t.find_children("*", "CollisionObject3D", true, false):
		b.get_parent().remove_child(b)
		b.free()
	w.add_child(t)
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = CylinderShape3D.new()
	c.shape.radius = .18
	c.shape.height = 3.0
	c.position.y = 1.5
	body.add_child(c)
	body.position = t.position
	w.add_child(body)
