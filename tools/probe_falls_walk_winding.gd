# Read-only census of the emitted Falls walk/stone triangle and vertex normals.
extends SceneTree

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	for kind in ["walk", "stone"]:
		var name: String = "gis_%s_walks" % kind
		var matches: Array = world.find_children(name, "MeshInstance3D", true, false)
		if matches.is_empty():
			push_error("MISSING_FALLS_WALK_MESH " + name)
			quit(2)
			return
		var mi: MeshInstance3D = matches[0]
		var up := 0
		var down := 0
		var flat := 0
		var normals_up := 0
		var normals_down := 0
		for surface in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count: int = indices.size() if not indices.is_empty() else vertices.size()
			for i in range(0,count,3):
				var a: Vector3 = mi.global_transform * vertices[indices[i] if not indices.is_empty() else i]
				var b: Vector3 = mi.global_transform * vertices[indices[i+1] if not indices.is_empty() else i+1]
				var c: Vector3 = mi.global_transform * vertices[indices[i+2] if not indices.is_empty() else i+2]
				var y: float = (b-a).cross(c-a).y
				if y > 0.000001: up += 1
				elif y < -0.000001: down += 1
				else: flat += 1
			for normal in normals:
				if normal.y > 0.01: normals_up += 1
				elif normal.y < -0.01: normals_down += 1
		var mat: Material = mi.material_override
		var cull: int = mat.cull_mode if mat is BaseMaterial3D else -1
		print("FALLS_WALK_WINDING kind=%s up=%d down=%d flat=%d normals_up=%d normals_down=%d cull=%d" % [kind,up,down,flat,normals_up,normals_down,cull])
	quit()
