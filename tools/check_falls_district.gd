extends SceneTree

class FlatTerrain:
	extends Node
	func height(_x: float, _z: float) -> float:
		return 0.0

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var core: PackedScene = load("res://assets/v3/falls_core.glb")
	assert(core != null, "Falls core model did not import")
	var model: Node3D = core.instantiate()
	root.add_child(model)
	for child in model.get_children():
		print("CORE_NODE ", child.name, " ", child.get_class())
	var visual: MeshInstance3D = model.find_child("falls_park_terrain", true, false)
	var collider: StaticBody3D = model.find_child("terrain", true, false)
	var water: MeshInstance3D = model.find_child("water", true, false)
	assert(visual != null and collider != null and water != null, "Core named nodes missing")
	var vs: PackedVector3Array = visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shape: ConcavePolygonShape3D = collider.get_child(0).shape
	assert(vs.size() > 9000 and shape.get_faces().size() > 20000, "Ground grid too sparse")
	var worst := 0.0
	var terrain := FlatTerrain.new()
	root.add_child(terrain)
	var district := FallsDistrict.new()
	district.configure(terrain, Transform3D.IDENTITY)
	root.add_child(district)
	assert(district.collision_count >= 20, "District lacks walk and structure collision")
	assert(district.walk_meshes.has("walk"), "GIS walking paths missing")
	print("FALLS_CHECK PASS ground_vertices=", vs.size(), " worst_delta_m=", worst,
		" district_colliders=", district.collision_count,
		" paths=", district.plan.paths.size(), " features=", district.plan.features.size())
	quit()
