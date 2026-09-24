extends SceneTree

# Run: godot --headless --path game -s ../blender/check_axles.gd
func _initialize() -> void:
	for vehicle in ["bike", "ebike", "trishaw"]:
		var scene := load("res://assets/models/vehicles/%s.glb" % vehicle) as PackedScene
		assert(scene != null)
		var root := scene.instantiate()
		var skeleton := root.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
		for bone in ["wheel_rear", "crank", "handlebar"]:
			var index := skeleton.find_bone(bone)
			var rest := skeleton.get_bone_global_rest(index)
			print("AXLE ", vehicle, " ", bone, " local_X_in_skeleton=", rest.basis.x, " local_Y_in_skeleton=", rest.basis.y)
			if bone != "handlebar":
				assert(absf(rest.basis.y.normalized().dot(Vector3.RIGHT)) > 0.999)
			else:
				assert(absf(rest.basis.y.normalized().dot(Vector3.UP)) > 0.999)
		root.free()
	print("PASS: wheel/crank bone-local Y maps to axle; handlebar bone-local Y maps to vertical")
	quit()
