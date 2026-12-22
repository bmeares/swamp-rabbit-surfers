# b33: compile-and-draw smoke test of the night-window shaders and the guide arrow shader on a real GPU (the Mac):
# a box on building.gdshader with the windows.gdshader overlay pass, a box on court_square.gdshader (the December buildings), a MultiMesh of
# guide arrows; night = 1. Any shader compile error lands in the log; the PNG shows they draw.
#   Godot --path . --rendering-driver metal -s ../tools/check_b33_shaders.gd -- --out=/abs/file.png
extends SceneTree

func _initialize():
	var out := "/tmp/b33_shaders.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	RenderingServer.global_shader_parameter_set("night", 1.0)
	var root3 := Node3D.new()
	root.add_child(root3)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.look_at_from_position(Vector3(0, 6, 26), Vector3(0, 5, 0))
	cam.make_current()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.02, 0.03, 0.06)
	root3.add_child(env)
	var specs := [["res://world/building.gdshader", Vector3(-8, 0, 0)], ["res://world/court_square.gdshader", Vector3(8, 0, 0)]]
	for sp in specs:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(12, 14, 12)
		mi.mesh = bm
		var m := ShaderMaterial.new()
		m.shader = load(sp[0])
		mi.material_override = m
		mi.position = sp[1] + Vector3(0, 7, 0)
		root3.add_child(mi)
	var kit := MeshInstance3D.new()  # a kit house stand-in with the windows overlay
	var km := BoxMesh.new()
	km.size = Vector3(10, 7, 8)
	kit.mesh = km
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.5, 0.45, 0.4)
	kit.material_override = std
	var ov := ShaderMaterial.new()
	ov.shader = load("res://world/windows.gdshader")
	kit.material_overlay = ov
	kit.position = Vector3(0, 3.5, 6)
	root3.add_child(kit)
	var mm := MultiMeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.6, 2.6)
	var am := ShaderMaterial.new()
	am.shader = load("res://ui/guide_arrow.gdshader")
	pm.material = am
	mm.multimesh = MultiMesh.new()
	mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mm.multimesh.use_custom_data = true
	mm.multimesh.mesh = pm
	mm.multimesh.instance_count = 4
	for i in 4:
		mm.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(-6 + i * 4, 0.2, 14)))
		mm.multimesh.set_instance_custom_data(i, Color(0.25 + 0.25 * i, i * 10.0, 0, 0))
	root3.add_child(mm)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("B33 SHADERS drawn -> ", out)
	quit()
