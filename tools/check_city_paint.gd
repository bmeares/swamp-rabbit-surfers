# Run with godot --headless --path game -s ../tools/check_city_paint.gd
extends SceneTree

const Canopy = preload("res://world/canopy.gd")
const Paint = preload("res://world/city_paint.gd")
var failed := false

func _initialize():
	call_deferred("_check")

func _expect(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _check():
	var env = load("res://world/env.gd").new()
	root.add_child(env)
	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://world/storefront_sign.gdshader")
	fabric.set_shader_parameter("is_sign", false)
	var variants := {}
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/buildings/storefront_catalog.json"))
	for entry in catalog.modules:
		var group := MultiMeshInstance3D.new()
		group.name = "sfawning_" + entry.name + "_0_0"
		group.multimesh = MultiMesh.new()
		group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		group.multimesh.use_custom_data = true
		group.multimesh.mesh = Paint.street_mesh(group.name)   # as the builder does, before it fills the buffer
		group.multimesh.instance_count = 1
		group.multimesh.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(12,4,5)))
		group.multimesh.set_instance_custom_data(0,Color(.25,.125,.75,0))
		var buffer := group.multimesh.buffer
		group.material_override = fabric
		root.add_child(group)
		var mesh := group.multimesh.mesh
		_expect(mesh is ArrayMesh and mesh.get_surface_count() == 1, entry.name + " must use one surface")
		_expect(buffer == group.multimesh.buffer, entry.name + " changed instance placement or atlas offsets")
		var box := mesh.get_aabb()
		var size: Array = entry.footprint_m
		_expect(is_equal_approx(box.position.x, -size[0] * .5 + .14), entry.name + " width mismatch")
		_expect(is_equal_approx(box.position.z, -size[1] * .5 - 1.18), entry.name + " depth mismatch")
		_expect(box.position.y > 2.1, entry.name + " too low over the entrance")
		_expect((box.end.x > size[0] * .5) == (entry.variant == "corner"), entry.name + " incorrect corner")
		_expect(variants.get_or_add(entry.variant, mesh) == mesh, entry.name + " did not reuse its mesh")
		group.free()
	_expect(variants.size() == 3, "Expected narrow, row and corner shop fronts")
	var path := Canopy.DIR + "red_maple_mature.glb"
	var leaves := Canopy.material(path,env.season)
	var tree := MultiMeshInstance3D.new()
	tree.material_override = leaves
	root.add_child(tree)
	env.changed.connect(func(): Canopy.apply_season(env.season))
	for season in ["summer","winter","spring","fall"]:
		env.set_season(season)
		await process_frame
		_expect(leaves.get_meta("paint_season") == season, "Missed " + season + " palette")
		_expect((leaves.get_shader_parameter("thin") > 0.0) == (season == "winter"), "Lost winter crown thinning")
		_expect((leaves.get_shader_parameter("bloom") > 0.0) == (season == "spring"), "Lost spring flowers")
	print("CITY PAINT ", "FAIL" if failed else "PASS", " modules=",catalog.modules.size()," shared meshes=", variants.size())
	quit(1 if failed else 0)
