extends SceneTree
# b40 HERO postcard pass (from render_b40_hero): a fixed shot list over the tier-1 areas (Falls Park/Reedy, Downtown Main St, Unity Park,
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
		# Falls Park (first deliverable): the DJI angles, plus golden hour and night
		["falls_liberty_deck", E(-14.0, 104.0, 1.8), E(21.0, 75.6, -2.0), 15.0],
		["falls_below", E(14.0, 128.0, 1.8), E(21.0, 75.6, 2.0), 15.0],
		["falls_below_gold", E(14.0, 128.0, 1.8), E(21.0, 75.6, 2.0), 18.6],
		["falls_below_night", E(14.0, 128.0, 1.8), E(21.0, 75.6, 2.0), 21.5],
		["falls_drone", A(-45.0, 165.0, 42.0), A(18.0, 78.0, 0.0), 16.5],
		["falls_drone_dji", A(40.0, 150.0, 30.0), A(0.0, 80.0, 0.0), 16.5],
		["falls_bridge_down", A(5.0, 120.0, 22.0), A(5.0, 85.0, -8.0), 15.0],
		["falls_lawn_west", E(-70.0, 100.0, 1.8), E(0.0, 95.6, 4.0), 15.0],
		["falls_riverwalk_s", E(60.0, 160.0, 2.0), E(0.0, 95.6, 3.0), 15.0],
		["falls_plunge", E(-5.0, 112.0, 1.6), E(-10.0, 88.0, 0.0), 15.0],
		["falls_liberty_night", A(8.0, 140.0, 4.0), A(0.0, 90.0, 12.0), 21.5],
		["falls_aerial", A(110.0, 260.0, 70.0), A(0.0, 60.0, 0.0), 15.0],
		["srtfix_a", T(-52.0, 158.3, 2.2), T(-57.3, 148.7, 0.5), 15.0],
		["srtfix_a_side", T(-47.5, 147.8, 3.0), T(-55.4, 152.2, 0.0), 15.0],
		["srtfix_b_side", T(-56.3, 132.0, 3.0), T(-64.2, 136.4, 0.0), 15.0],
		["srtfix_f", T(-765.0, -430.0, 2.2), T(-790.0, -445.0, 0.5), 15.0],
		["srtfix_f_side", T(-780.0, -428.0, 4.0), T(-777.0, -437.0, 0.0), 15.0],
		["srtfix_f_high", A(-760.0, -400.0, 18.0), A(-785.0, -440.0, 0.0), 15.0],
		# Main St
		["main_smain_north", E(40.0, -160.0, 2.5), E(0.0, -80.0, 3.0), 15.0],
		["main_pizza", E(52.0, -196.0, 2.2), E(36.0, -210.0, 3.0), 15.0],
		["main_court_square", E(116.0, -330.0, 2.0), E(93.75, -353.0, 3.0), 15.0],
		["main_court_square_eve", E(116.0, -330.0, 2.0), E(93.75, -353.0, 3.0), 20.7],
		["dt_main0_e", E(158.4, -456.8, 1.8), E(168.7, -501.0, 3.0), 15.0],
		["dt_main1_e", E(208.4, -586.8, 1.8), E(218.7, -631.0, 3.0), 15.0],
		["dt_main1_w", E(191.6, -593.2, 1.8), E(213.1, -633.1, 3.0), 15.0],
		["dt_main1_e_eve", E(208.4, -586.8, 1.8), E(218.7, -631.0, 3.0), 20.7],
		["dt_main2_e", E(258.4, -721.8, 1.8), E(268.7, -766.0, 3.0), 15.0],
		["dt_main2_w", E(241.6, -728.2, 1.8), E(263.1, -768.1, 3.0), 15.0],
		["dt_main3_e", E(308.4, -856.8, 1.8), E(318.7, -901.0, 3.0), 15.0],
		["dt_main2_e_night", E(258.4, -721.8, 1.8), E(268.7, -766.0, 3.0), 21.5],
		["dt_main3_e_eve", E(308.4, -856.8, 1.8), E(318.7, -901.0, 3.0), 20.7],
		["dt_main4_w", E(351.6, -1043.2, 1.8), E(373.1, -1083.1, 3.0), 15.0],
		["main_aerial", A(40.0, -300.0, 55.0), A(170.0, -560.0, 0.0), 15.0],
		# Unity Park
		["unity_tower", E(-1147.6, -629.9, 1.8), E(-1129.8, -607.1, 10.0), 15.0],
		["unity_tower_plaza", A(-1150.0, -640.0, 22.0), A(-1129.8, -607.1, 0.0), 15.0],
		["unity_auro", E(-1003.9, -662.8, 1.8), E(-1033.9, -644.9, 3.0), 15.0],
		["unity_play", E(-1060.0, -791.0, 2.0), E(-1074.3, -768.9, 1.0), 15.0],
		["unity_lawn", E(-1069.8, -721.5, 2.0), E(-1130.0, -700.0, 3.0), 15.0],
		# b40 loading-screen stills (--res=1920x1080 --png --quality=Ultra --only=load_)
		["load_falls_gold", A(-6.0, 156.0, 30.0), A(6.0, 88.0, -8.0), 19.6],
		["load_liberty_night", A(8.0, 140.0, 4.0), A(0.0, 90.0, 12.0), 21.5],
		["load_unity_tower", A(-1172.0, -660.0, 8.5), A(-1129.8, -607.1, 21.0), 17.6],
		["load_main_eve", E(258.4, -721.8, 1.8), E(268.7, -766.0, 3.0), 21.0],
		["unity_aerial", A(-990.0, -560.0, 55.0), A(-1100.0, -710.0, 0.0), 15.0],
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
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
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
