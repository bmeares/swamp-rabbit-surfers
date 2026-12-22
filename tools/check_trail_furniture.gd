# After importing the game, run godot --headless --path game -s ../tools/check_trail_furniture.gd
extends SceneTree

# Imported collider triangle counts and seat names in WorldBuilder.SEAT_MARKS order.
const COLLIDERS := {
	"bench": 24, "picnic_table": 12, "park_swing_set": 164, "picnic_shelter": 92,
	"little_free_library": 48, "drinking_fountain": 144, "bike_rack": 452,
}
const SEATS := {
	"bench": ["seat_0", "seat_1"],
	"picnic_table": ["seat_front", "seat_back"],
	"park_swing_set": ["seat_1", "seat_2"],
}

func _initialize():
	var world = load("res://world/world_builder.gd").new()
	var passed := true
	for id in COLLIDERS:
		var path := "res://assets/v2/props/%s.glb" % id
		var prop = load(path).instantiate()
		if not check(world, prop, id, path):
			push_error("Trail furniture check failed for " + id)
			passed = false
		prop.free()
	world.free()
	if passed:
		print("Trail furniture passed. Surfaces, collisions, seating, lights, water and placement.")
	quit(0 if passed else 1)

func check(world, prop: Node3D, id: String, path: String):
	var meshes := prop.find_children("*", "MeshInstance3D", true, false)
	assert(meshes.size() == 1 and meshes[0].mesh.get_surface_count() == 1, id)
	var mesh: ArrayMesh = meshes[0].mesh
	var paint = mesh.surface_get_material(0)
	assert(paint.vertex_color_use_as_albedo and paint.emission_enabled, id)
	assert(mesh.surface_get_array_index_len(0) <= 6500 * 3, id)
	var indices := 0
	for shape in prop.find_children("*", "CollisionShape3D", true, false):
		indices += shape.shape.get_faces().size()
	assert(indices == 3 * COLLIDERS[id], id)
	if id in SEATS:
		var triangles := mesh.get_faces()
		for j in SEATS[id].size():
			var mark = prop.find_child(SEATS[id][j], true, false)
			assert(mark.position.is_equal_approx(world.SEAT_MARKS[id][j]), id)
			# Straddle the narrow joint between the two boards on the picnic bench.
			for side in [-1, 1]:
				assert(has_support(triangles, mark.position + side * 0.03 * Vector3.BACK), id)
	if id == "drinking_fountain":
		assert(prop.get_node("water").position.is_equal_approx(Vector3(0, 1.03, -0.04)))
		assert(prop.get_node("water_lower").position.is_equal_approx(Vector3(0.42, 0.79, -0.04)))
	if id == "picnic_shelter":
		var xf := Transform3D(Basis(Vector3.UP, 0.18), Vector3(4, 0.21, 7))
		world._dress(id, xf, prop, path)
		assert(world.anchors[id].light.is_equal_approx(xf * Vector3(0, 2.6, 3.5)))
		assert(world.anchors[id].light_2.is_equal_approx(xf * Vector3(0, 2.6, -3.5)))
		assert(has_support(mesh.get_faces(), Vector3(0, 0.12, 0)), id)
	else:
		var spec = world._mm_source(path, "", null)
		assert(spec[0] == mesh and spec[1].is_equal_approx(Transform3D.IDENTITY), id)
	return true

func has_support(faces: PackedVector3Array, at: Vector3) -> bool:
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(
			at + Vector3.UP * 0.003, at - Vector3.UP * 0.015,
			faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			return true
	return false
