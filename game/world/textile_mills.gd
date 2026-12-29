# Dedicated Greenville Textile Mill landmarks (Woodside, Mills Mill, Monaghan, Brandon, American Spinning).
# Authored from public reference imagery + current adaptive reuse (assets-src/mills/build_mills.py).
# Uses the shared procedural court_square.gdshader (zero external textures) with LOD0 + LOD1 streaming ranges
# and exact -colonly collision hulls aligned 1:1 to buildings.bin footprints and landmarks.json origins.
extends RefCounted

const HOME := "res://assets/v3/mills/"
const MANIFEST := HOME + "mills_manifest.json"
const SHADER := preload("res://world/court_square.gdshader")
const NEAR := 220.0
const FAR := 1500.0
const MARGIN := 8.0

static var _paint: ShaderMaterial
static var _cache: Array = []

static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = SHADER
	return _paint

static func entries() -> Array:
	if _cache.is_empty() and FileAccess.file_exists(MANIFEST):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if parsed is Dictionary and parsed.has("mills"):
			_cache = parsed.mills
	return _cache

static func authored_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for e: Dictionary in entries():
		out.append(str(e.id))
	return out

# True when a buildings.bin footprint centroid belongs to one of the authored mills
# (suppresses generic extruded boxes or duplicate mill_kit stamps on that lot).
static func suppresses(centroid: Vector2) -> bool:
	for e: Dictionary in entries():
		for c: Array in e.get("suppress_centroids", []):
			if centroid.distance_squared_to(Vector2(float(c[0]), float(c[1]))) < 16.0:
				return true
	return false

# Exact world-coordinate footprint polygon rings for every wing, tower, pavilion,
# water tower pad, and smokestack pedestal (never an inflated rotated AABB that swallows streets).
static func keep_rings() -> Array:
	var out := []
	for e: Dictionary in entries():
		for ring_pts: Array in e.get("keep_rings", []):
			if ring_pts.size() < 3:
				continue
			var poly := PackedVector2Array()
			for p: Array in ring_pts:
				poly.append(Vector2(float(p[0]), float(p[1])))
			out.append(poly)
	return out

# Append exact world-coordinate footprint rings to world_builder.lm_keep so scattered trees/props
# stay clear of mill walls and towers without clearing surrounding streets or mill-village yards.
static func reserve(w: Node3D) -> void:
	for poly: PackedVector2Array in keep_rings():
		w.lm_keep.append(poly)
		w._mill_solids[poly] = true

# Instantiate all 5 authored textile mills on the world root with LOD0/LOD1 range switching
# and court_square procedural masonry/glazing shading.
# On dedicated servers (`w.server == true`), keeps only the -colonly physics colliders.
static func install(w: Node3D) -> int:
	if w.get_node_or_null("TextileMills") != null:
		return 0
	var root := Node3D.new()
	root.name = "TextileMills"
	w.add_child(root)
	var placed := 0
	for e: Dictionary in entries():
		var near_path := str(e.model)
		if not ResourceLoader.exists(near_path):
			continue
		var near_scene: PackedScene = load(near_path) as PackedScene
		if near_scene == null:
			continue
		var node := Node3D.new()
		node.name = str(e.id)
		var o: Array = e.origin_world
		var at: Vector3 = w._at(Vector2(float(o[0]), float(o[2]))) if w.has_method("_at") else Vector3(float(o[0]), float(o[1]), float(o[2]))
		node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-float(e.heading_deg))), at)

		var inst: Node3D = near_scene.instantiate()
		inst.name = "near"
		for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			if w.server:
				m.queue_free()
				continue
			m.material_override = paint()
			m.visibility_range_end = NEAR
			m.visibility_range_end_margin = MARGIN
		node.add_child(inst)

		var far_path := str(e.get("lod1", ""))
		if not w.server and not far_path.is_empty() and ResourceLoader.exists(far_path):
			var far_scene: PackedScene = load(far_path) as PackedScene
			if far_scene != null:
				var far_inst: Node3D = far_scene.instantiate()
				far_inst.name = "far"
				for b: Node in far_inst.find_children("*", "CollisionObject3D", true, false):
					b.get_parent().remove_child(b)
					b.free()
				for m: MeshInstance3D in far_inst.find_children("*", "MeshInstance3D", true, false):
					m.material_override = paint()
					m.visibility_range_begin = NEAR
					m.visibility_range_begin_margin = MARGIN
					m.visibility_range_end = FAR
					m.visibility_range_end_margin = MARGIN
				node.add_child(far_inst)

		root.add_child(node)
		if not w.server and w.has_method("_track_site_meshes"):
			w._track_site_meshes(inst, near_path)
			if node.has_node("far"): w._track_site_meshes(node.get_node("far"), far_path)
		placed += 1
	return placed
