extends SceneTree
# b40 BRIDGES stills (a copy of tools/render_b40_hero.gd's harness), was: b40 HERO postcard pass (from render_b40_hero): a fixed shot list over the tier-1 areas (Falls Park/Reedy, Downtown Main St, Unity Park,
# Cleveland Park), the Swamp Rabbit Trail and the mission destinations. Mac (Metal), High, summer 15:00.
# Godot --path game -s res://../tools/render_b40_hero.gd -- --out=/abs/dir [--tag=before] [--only=prefix,prefix]
# Saves <tag>_<name>.jpg (1280x800, q 0.82).
var host: Node
var w: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 24: await process_frame

func E(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, w.surface_y(Vector2(x, z)) + up, z)

func T(x: float, z: float, up: float) -> Vector3:  # on the trail (under S Main St's deck)
	return Vector3(x, w.surface_y(Vector2(x, z), true) + up, z)

func A(x: float, z: float, up: float) -> Vector3:  # above the terrain only (drone shots)
	return Vector3(x, w.terrain.height(x, z) + up, z)

func shots() -> Array:
	# [name, eye, look, hour]
	return [
		# the SRT under the Auro Bridge (Unity Park), from the south and the north, and from the lawn
		["auro_under_s", T(-1036.3, -615.3, 1.7), T(-1049.8, -644.1, 1.6), 15.0],
		["auro_under_n", T(-1056.0, -652.0, 1.7), T(-1042.7, -632.1, 1.6), 15.0],
		["auro_side", A(-1075.0, -600.0, 9.0), A(-1046.0, -638.0, 2.0), 15.0],
		# the Spinx Bridge's west end, where the SRT junction is
		["spinx_srt_n", T(-1166.0, -750.3, 1.7), T(-1181.3, -773.6, 1.2), 15.0],
		["spinx_side", A(-1200.0, -755.0, 10.0), A(-1170.0, -778.0, 1.0), 15.0],
		# the SRT along the Reedy's bank (Unity, line 10): along it, and from across the river
		["river_edge_along", T(-1066.0, -662.0, 1.8), T(-1092.0, -686.7, 0.6), 15.0],
		["river_edge_across", A(-1068.0, -694.0, 3.5), T(-1083.3, -678.4, 0.0), 15.0],
	]

# --tint=name,name: paint those MeshInstance3D names (substring) flat magenta / cyan / yellow ... (find a mesh in a still)
func tint(names: PackedStringArray):
	var cols := [Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 0), Color(1, 0.3, 0), Color(0.2, 0.3, 1)]
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in names.size():
			if names[i] in str(m.name):
				var sm := StandardMaterial3D.new()
				sm.albedo_color = cols[i % cols.size()]
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.material_override = sm
				m.material_overlay = null

func run():
	var out := ""
	var tag := "shot"
	var only := ""
	var tints := PackedStringArray()
	var res := Vector2i(1280, 720)
	var png := false
	var quality := "High"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
		if a.begins_with("--tint="): tints = a.trim_prefix("--tint=").split(",")
		if a.begins_with("--res="): res = Vector2i(int(a.trim_prefix("--res=").get_slice("x", 0)), int(a.trim_prefix("--res=").get_slice("x", 1)))
		if a == "--png": png = true
		if a.begins_with("--quality="): quality = a.trim_prefix("--quality=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(res)
	root.size = res
	if png and res.y >= 1080:  # true 1080p on the Mac's 1920x1080 screen (a window is clamped by the menu bar)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	RenderingServer.frame_pre_draw.connect(func():  # the HUD re-shows itself every frame: hide it right before each draw
		for l in root.find_children("*", "CanvasLayer", true, false): l.visible = false)
	host.env.load_state({"season": "summer", "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	host.save.owned = ["bike"]
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	w.stream_focus = Vector2(-1080.0, -680.0)
	w.stream([Vector2(-1080.0, -680.0)])
	await settle(40)
	var names: Array = shots().map(func(s): return s[0])
	var cam := Camera3D.new()
	cam.fov = 62
	cam.far = 4000.0
	host.add_child(cam)
	var t0 := Time.get_ticks_msec()
	for nm in names:
		if only != "" and not Array(only.split(",")).any(func(o): return str(nm).begins_with(o)): continue
		# positions are evaluated after the area has streamed (surface_y needs the district/decks loaded)
		var s0: Array = shots().filter(func(x): return x[0] == nm)[0]
		var e0: Vector3 = s0[1]
		w.stream_focus = Vector2(e0.x, e0.z)
		p.global_position = e0
		cam.global_transform = Transform3D(Basis(), e0)
		cam.make_current()
		w.stream([Vector2(e0.x, e0.z)])
		await settle(14)
		var s: Array = shots().filter(func(x): return x[0] == nm)[0]
		var eye: Vector3 = s[1]
		for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
		for l in root.find_children("*", "CanvasLayer", true, false): l.visible = false
		for l in root.find_children("*", "Control", true, false): l.visible = false  # the minimap / prompts too
		host.env.load_state({"season": "summer", "hour": float(s[3]), "frozen": true})
		p.global_position = eye
		cam.global_transform = Transform3D(Basis(), eye).looking_at(s[2], Vector3.UP)
		if not tints.is_empty(): tint(tints)
		await settle(6)
		await RenderingServer.frame_post_draw
		if png: root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, nm]))
		else: root.get_texture().get_image().save_jpg(out.path_join("%s_%s.jpg" % [tag, nm]), 0.82)
		print("B40H STILL %s eye=%s t=%d s" % [nm, eye, (Time.get_ticks_msec() - t0) / 1000])
	print("B40H DONE")
	quit(0)
