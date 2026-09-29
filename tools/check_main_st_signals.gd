extends SceneTree

class TerrainStub extends Node3D:
	func s_main_bridge_grade(_p: Vector2) -> Vector2: return Vector2.ZERO
	func height(_x: float, _z: float) -> float: return 0.0

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.terrain = TerrainStub.new()
	world.add_child(world.terrain)
	world._main_signal_add(Vector2.ZERO, Vector2(0, 1))
	world._main_signal_add(Vector2(10, 0), Vector2(0, -1))
	var cell := Vector2i.ZERO
	world._main_signal_emit(cell)
	var mesh: ArrayMesh = world._main_signal_mesh
	var triangles := 0
	for surface in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		triangles += vertices.size() / 3
	var labels: Array = world.find_children("*", "Label3D", true, false)
	var visuals: Array = world.find_children("*", "MeshInstance3D", true, false)
	var texts := labels.map(func(label: Label3D): return label.text)
	var capped := visuals.all(func(node: GeometryInstance3D): return node.visibility_range_end <= world.RANGE.props)
	var colliders: int = world._cols.values().reduce(func(n: int, e: Array): return n + e.size() / 2, 0)
	var ok: bool = triangles <= 300 and visuals.size() == 2 and labels.size() == 2 and texts.has("N MAIN ST") and texts.has("S MAIN ST") and capped and colliders == 2
	print("MAIN_ST_SIGNAL %s triangles=%d mesh_instances=%d readable_labels=%s mast_colliders=%d range_capped=%s" % ["PASS" if ok else "FAIL", triangles, visuals.size(), texts, colliders, capped])
	world._cols.clear()
	world._shapes.clear()
	world.free()
	quit(0 if ok else 1)
