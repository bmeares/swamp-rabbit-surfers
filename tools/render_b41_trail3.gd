extends SceneTree
# b41 TRAIL3 stills (a copy of tools/render_b40_trail2.gd): the Paperclip deck and Hampton's water tower. b40 TRAIL2 stills (a copy of tools/render_b40_bridges.gd); b40 BRIDGES stills (a copy of tools/render_b40_hero.gd's harness), was: b40 HERO postcard pass (from render_b40_hero): a fixed shot list over the tier-1 areas (Falls Park/Reedy, Downtown Main St, Unity Park,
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
		# the Paperclip switchbacks (b41 TRAIL3: a built deck with retaining walls and fences)
		["pc_drone_se", A(1712.0, -566.0, 34.0), A(1638.0, -620.0, -6.0), 15.0],
		["pc_drone_nw", A(1590.0, -680.0, 40.0), A(1640.0, -615.0, -8.0), 15.0],
		["pc_top", A(1641.0, -590.0, 62.0), A(1640.0, -618.0, -8.0), 15.0],
		["pc_leg_a", T(1608.0, -616.6, 1.7), T(1640.0, -627.0, 0.8), 15.0],
		["pc_hairpin_e", T(1653.6, -631.6, 1.7), T(1672.0, -626.0, 0.8), 15.0],
		["pc_leg_b", T(1663.3, -620.6, 1.7), T(1630.0, -618.5, 0.6), 15.0],
		["pc_hairpin_w", T(1631.5, -618.8, 1.7), T(1615.0, -606.0, 0.6), 15.0],
		["pc_leg_c", T(1622.2, -602.5, 1.7), T(1660.0, -613.0, 0.8), 15.0],
		["pc_top_end", T(1679.3, -620.3, 1.7), T(1700.0, -634.0, 0.8), 15.0],
		# Hampton Station's water tower on its real spot beside the SRT spur
		["tower_drone", A(-1196.0, -2330.0, 42.0), A(-1257.6, -2280.6, 10.0), 15.0],
		["tower_spur", A(-1236.0, -2318.0, 1.7), A(-1257.6, -2280.6, 12.0), 15.0],
		["tower_lot", A(-1290.0, -2262.0, 1.7), A(-1257.6, -2280.6, 12.0), 15.0],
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
