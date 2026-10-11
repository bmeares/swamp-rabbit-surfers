extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var toys = load("res://party/toy_visuals.gd")
	for kind in ["foam", "paint", "pickleball"]:
		for maker in ["weapon", "stand"]:
			var n: Node3D = toys.call(maker, kind)
			var tris := 0
			var meshes = n.find_children("*", "MeshInstance3D", true, false)
			assert(meshes.size() <= 3)
			for m in meshes:
				assert(m.mesh.surface_get_material(0) != null)
				var arrays = m.mesh.surface_get_arrays(0)
				tris += arrays[Mesh.ARRAY_INDEX].size() / 3 if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size() / 3
			assert(tris < 400)
			print("TOY ", kind, " ", maker, " triangles=", tris, " draws=", meshes.size())
			n.free()
	print("PASS: readable toy geometry stays below 400 triangles and 3 material draws per prop")
	quit()
