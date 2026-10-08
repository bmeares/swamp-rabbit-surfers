extends SceneTree
# b40 HERO probe: which meshes does a still's pixel look at? (read-only, headless)
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b40_pick.gd -- \
#   --eye=x,z,up --look=x,z,up --px=u,v;u,v [--size=1280,720] [--fov=62]
# Eye / look use the render scripts' E(): surface_y + up. Prints the physics hit and every MeshInstance3D whose world AABB
# the pixel's ray crosses (nearest first) with its material / overlay.
var host: Node
var w: Node
func _initialize(): call_deferred("run")

func v3(s: String) -> Array:
	return Array(s.split(",")).map(func(x): return float(x))

func run():
	var eye_a := []
	var look_a := []
	var pxs := []
	var size := Vector2(1280, 720)
	var fov := 62.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--eye="): eye_a = v3(a.trim_prefix("--eye="))
		if a.begins_with("--look="): look_a = v3(a.trim_prefix("--look="))
		if a.begins_with("--px="):
			for t in a.trim_prefix("--px=").split(";"):
				var q := v3(t)
				pxs.append(Vector2(q[0], q[1]))
		if a.begins_with("--size="):
			var q := v3(a.trim_prefix("--size="))
			size = Vector2(q[0], q[1])
		if a.begins_with("--fov="): fov = float(a.trim_prefix("--fov="))
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var p := Vector2(eye_a[0], eye_a[1])
	await host.teleport(host.ground(p), false)
	host.me().set_physics_process(false)
	var tt := Time.get_ticks_msec() + 30000
	for i in 10: await physics_frame
	while Time.get_ticks_msec() < tt and w.ring_progress(p, 120.0, false) < 1.0: await process_frame
	for i in 30: await physics_frame
	var eye := Vector3(eye_a[0], w.surface_y(Vector2(eye_a[0], eye_a[1])) + eye_a[2], eye_a[1])
	var look := Vector3(look_a[0], w.surface_y(Vector2(look_a[0], look_a[1])) + look_a[2], look_a[1])
	var xf := Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
	w.apply_night(1.0, eye)
	print("PICK main_st_trees=%d string=%s ground=%s shrubs=%s trees=%s" % [w.main_st_trees.size(), w.stats.get("string_lights", "-"), w.stats.get("nature_split"), w.SHRUB_CAP, w.GROUND_CAP])
	print("PICK eye=%s look=%s falls_planting=%s signs=%s srt_south=%s" % [eye, look, w.stats.get("falls_planting", "-"), w.sf_business_stats, w.stats.get("falls_srt_south_px", "-")])
	var space := root.get_world_3d().direct_space_state
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	var th := tan(deg_to_rad(fov) * 0.5)
	for px: Vector2 in pxs:
		var ndc := Vector2((px.x / size.x) * 2.0 - 1.0, 1.0 - (px.y / size.y) * 2.0)
		var dl := Vector3(ndc.x * th * size.x / size.y, ndc.y * th, -1.0).normalized()
		var d: Vector3 = xf.basis * dl
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + d * 2000.0))
		print("PICK px=%s dir=%s hit=%s collider=%s" % [px, d, h.get("position", "-"), (h.collider.get_path() if h.has("collider") and h.collider else "-")])
		var hits := []
		for m: MeshInstance3D in meshes:
			if not m.is_visible_in_tree() or m.mesh == null: continue
			var bb: AABB = m.global_transform * m.get_aabb()
			var r = bb.intersects_ray(eye, d)
			if r == null and not bb.has_point(eye): continue
			var dist := 0.0 if r == null else eye.distance_to(r)
			if dist > 400.0: continue
			var mat = m.material_override if m.material_override else m.get_active_material(0)
			var ms := "-"
			if mat is ShaderMaterial: ms = "SM:" + str(mat.shader.resource_path)
			elif mat is BaseMaterial3D: ms = "BM:%s tex=%s" % [mat.albedo_color, mat.albedo_texture.resource_path if mat.albedo_texture else "-"]
			var ov = m.material_overlay
			hits.append([dist, "%6.1f m  %s  mesh=%s  mat=%s  ov=%s  vis_end=%.0f" % [dist, m.get_path(), m.mesh.resource_name if m.mesh.resource_name != "" else m.mesh.get_class(), ms, (ov.shader.resource_path if ov is ShaderMaterial else str(ov)), m.visibility_range_end]])
		for mmi: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
			if not mmi.is_visible_in_tree() or mmi.multimesh == null or mmi.multimesh.mesh == null: continue
			var gb: AABB = mmi.global_transform * mmi.multimesh.get_aabb()
			if gb.intersects_ray(eye, d) == null and not gb.has_point(eye): continue
			var mab: AABB = mmi.multimesh.mesh.get_aabb()
			for ii in mmi.multimesh.instance_count:
				var ib: AABB = (mmi.global_transform * mmi.multimesh.get_instance_transform(ii)) * mab
				var r2 = ib.intersects_ray(eye, d)
				if r2 == null: continue
				var dist2 := eye.distance_to(r2)
				if dist2 > 150.0: continue
				var mt = mmi.material_override if mmi.material_override else mmi.multimesh.mesh.surface_get_material(0)
				hits.append([dist2, "%6.1f m  MMI %s inst %d mesh=%s mat=%s vis=%.0f..%.0f fade=%d" % [dist2, mmi.get_path(), ii, mmi.multimesh.mesh.resource_path.get_file(), (mt.shader.resource_path if mt is ShaderMaterial else str(mt)), mmi.visibility_range_begin, mmi.visibility_range_end, mmi.visibility_range_fade_mode]])
		hits.sort_custom(func(a, b): return a[0] < b[0])
		for hh in hits.slice(0, 25): print("PICK   ", hh[1])
	for m: MeshInstance3D in meshes:
		if m.name == "falls_park_terrain" and m.material_overlay is ShaderMaterial:
			var o: ShaderMaterial = m.material_overlay
			print("PICK overlay use_lawn=%s tint=%s atlas=%s lawn=%s meta=%s" % [o.get_shader_parameter("use_lawn"), o.get_shader_parameter("lawn_tint"), o.get_shader_parameter("atlas"), o.get_shader_parameter("lawn_tex"), w.has_meta("falls_lawn_mat")])
	quit(0)
