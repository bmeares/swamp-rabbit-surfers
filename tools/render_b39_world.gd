extends SceneTree
# b39 WORLD jank pass: a fixed shot list over the tier-1 areas (Falls Park/Reedy, Downtown Main St, Unity Park,
# Cleveland Park), the Swamp Rabbit Trail and the mission destinations. Mac (Metal), High, summer 15:00.
# Godot --path game -s res://../tools/render_b39_world.gd -- --out=/abs/dir [--tag=before] [--only=prefix,prefix]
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
		# Falls Park on the Reedy
		["falls_liberty_deck", E(-14.0, 104.0, 1.8), E(21.0, 75.6, -2.0), 15.0],
		["falls_below", E(14.0, 128.0, 1.8), E(21.0, 75.6, 2.0), 15.0],
		["falls_drone", A(-45.0, 165.0, 42.0), A(18.0, 78.0, 0.0), 16.5],
		["falls_lawn_west", E(-70.0, 100.0, 1.8), E(0.0, 95.6, 4.0), 15.0],
		["falls_riverwalk_s", E(60.0, 160.0, 2.0), E(0.0, 95.6, 3.0), 15.0],
		["falls_smain_arch", E(-62.0, -16.0, 2.0), E(-20.0, -52.0, 6.0), 15.0],
		["falls_srt_under_arch", Vector3(-38.7, w.surface_y(Vector2(-38.7, -27.2), true) + 1.8, -27.2), E(-6.8, -70.1, 1.5), 15.0],
		["falls_td_stage", E(-20.0, -150.0, 15.0), E(-74.8, -176.7, 0.0), 15.0],
		["falls_aerial", A(110.0, 260.0, 70.0), A(0.0, 60.0, 0.0), 15.0],
		["falls_district_site", E(120.0, 20.0, 12.0), E(166.3, 73.3, 0.0), 15.0],
		# Downtown Main St
		["main_smain_north", E(40.0, -160.0, 2.5), E(0.0, -80.0, 3.0), 15.0],
		["main_pizza", E(52.0, -196.0, 2.2), E(36.0, -210.0, 3.0), 15.0],
		["main_wyche", E(-58.0, -128.0, 2.0), E(-83.0, -145.0, 3.0), 15.0],
		["main_court_square", E(116.0, -330.0, 2.0), E(93.75, -353.0, 3.0), 15.0],
		["main_tour_n", E(150.0, -520.0, 3.0), E(180.0, -590.0, 4.0), 15.0],
		["main_tour_s", E(150.0, -520.0, 3.0), E(120.0, -440.0, 4.0), 15.0],
		["main_hyatt", A(300.0, -800.0, 25.0), A(370.5, -862.9, 5.0), 15.0],
		["main_aerial", A(40.0, -300.0, 55.0), A(170.0, -560.0, 0.0), 15.0],
		["main_reedy_rides", A(50.0, -610.0, 15.0), A(15.0, -652.0, 0.0), 15.0],
		["heritage_green", A(10.0, -1190.0, 22.0), A(-62.1, -1240.9, 0.0), 15.0],
		# Cleveland Park + zoo
		["clev_quarry", E(700.0, 340.0, 1.8), E(740.0, 370.0, 1.0), 15.0],
		["clev_meadow", E(790.0, 503.0, 2.0), E(737.0, 519.4, 2.0), 15.0],
		["clev_shade", E(743.9, 422.4, 2.0), E(700.0, 450.0, 2.0), 15.0],
		["clev_srt", E(629.4, 438.1, 1.8), E(560.0, 452.0, 1.5), 15.0],
		["clev_zoo_gate", E(1150.0, -14.0, 2.0), E(1176.1, -20.6, 3.0), 15.0],
		["clev_aerial", A(640.0, 300.0, 50.0), A(760.0, 460.0, 0.0), 15.0],
		# West End / Fluor / McHan
		["west_end_windows", E(-270.0, 112.0, 2.0), E(-292.0, 120.0, 3.0), 15.0],
		["fluor_field", E(-597.4, 249.4, 2.0), E(-637.0, 349.2, 6.0), 15.0],
		["mchan_st", A(-270.0, 870.0, 12.0), A(-321.0, 905.0, 0.0), 15.0],
		["springer_tunnel", E(30.0, 790.0, 2.0), E(43.1, 823.1, 2.0), 15.0],
		["srt_west_end", E(-588.9, -333.3, 1.8), E(-540.0, -312.0, 1.5), 15.0],
		# Unity Park
		["unity_tower", E(-1147.6, -629.9, 1.8), E(-1129.8, -607.1, 10.0), 15.0],
		["unity_auro", E(-1003.9, -662.8, 1.8), E(-1033.9, -644.9, 3.0), 15.0],
		["unity_play", E(-1060.0, -791.0, 2.0), E(-1074.3, -768.9, 1.0), 15.0],
		["unity_splash", E(-1014.0, -780.0, 2.0), E(-1034.4, -768.9, 1.0), 15.0],
		["unity_lawn", E(-1069.8, -721.5, 2.0), E(-1130.0, -700.0, 3.0), 15.0],
		["unity_spinks", E(-1183.0, -807.0, 2.0), E(-1162.6, -786.1, 2.0), 15.0],
		["unity_aerial", A(-990.0, -560.0, 55.0), A(-1100.0, -710.0, 0.0), 15.0],
		["srt_unity", E(-906.8, -480.1, 1.8), E(-960.0, -500.0, 1.5), 15.0],
		# SRT north + mission stops
		["srt_mid", E(-1720.4, -1423.5, 1.8), E(-1686.3, -1341.9, 1.5), 15.0],
		["hampton_courtyard", A(-1290.0, -2190.0, 15.0), A(-1339.7, -2265.0, 0.0), 15.0],
		["hampton_trail", E(-1424.1, -2315.8, 1.8), E(-1380.0, -2270.0, 2.0), 15.0],
		["cafe_pickup", E(-1838.3, -2706.2, 2.0), E(-1886.3, -2699.8, 3.0), 15.0],
		["srt_north", E(-2841.5, -4608.5, 1.8), E(-2853.2, -4611.8, 1.5), 15.0],
		["furman_lake", E(-3473.0, -9210.0, 2.0), E(-3545.3, -9159.1, 10.0), 15.0],
		["furman_path_s", E(-3475.0, -9050.0, 2.0), E(-3560.0, -9130.0, 3.0), 15.0],
		["tr_trailblazer", E(-3830.0, -12070.0, 2.0), E(-3857.4, -12084.7, 2.0), 15.0],
		["tr_main_st", E(-3820.0, -13540.0, 2.5), E(-3838.3, -13580.0, 3.0), 15.0],
		# SRT Falls -> Unity: the spots check_b39_world flags (rider view, then from the side)
		["srtfix_a", T(-52.0, 158.3, 2.2), T(-57.3, 148.7, 0.5), 15.0],
		["srtfix_a_side", T(-47.5, 147.8, 3.0), T(-55.4, 152.2, 0.0), 15.0],
		["srtfix_b", T(-60.8, 142.5, 2.2), T(-66.2, 132.9, 0.5), 15.0],
		["srtfix_b_side", T(-56.3, 132.0, 3.0), T(-64.2, 136.4, 0.0), 15.0],
		["srtfix_c", T(-4.1, 26.4, 2.2), T(-4.4, 15.4, 0.5), 15.0],
		["srtfix_c_side", T(4.7, 19.2, 3.0), T(-4.3, 19.4, 0.0), 15.0],
		["srtfix_d", T(-11.8, 1.8, 2.2), T(-18.4, -7.0, 0.5), 15.0],
		["srtfix_d_side", T(-8.8, -9.2, 3.0), T(-16.0, -3.8, 0.0), 15.0],
		["srtfix_e", T(-93.0, -108.2, 2.2), T(-98.6, -117.7, 0.5), 15.0],
		["srtfix_e_side", T(-88.8, -118.8, 3.0), T(-96.5, -114.3, 0.0), 15.0],
		["srtfix_g", T(-41.2, -29.9, 2.2), T(-48.8, -37.8, 0.5), 15.0],
		["srtfix_f", T(-765.0, -430.0, 2.2), T(-790.0, -445.0, 0.5), 15.0],
		["srtq_pickup", T(-46.0, 58.0, 2.2), T(-40.0, 49.0, 0.8), 15.0],
		["srtq_pickup_high", A(-20.0, 75.0, 25.0), A(-40.0, 49.0, 0.0), 15.0],
		["srtq_drop", T(-1040.0, -700.0, 2.2), T(-1053.9, -709.3, 0.8), 15.0],
		["srtq_drop_high", A(-1020.0, -680.0, 25.0), A(-1053.9, -709.3, 0.0), 15.0],
		["dt_main0_e", E(158.4, -456.8, 1.8), E(168.7, -501.0, 3.0), 15.0],
		["dt_main0_w", E(141.6, -463.2, 1.8), E(163.1, -503.1, 3.0), 15.0],
		["dt_main1_e", E(208.4, -586.8, 1.8), E(218.7, -631.0, 3.0), 15.0],
		["dt_main1_w", E(191.6, -593.2, 1.8), E(213.1, -633.1, 3.0), 15.0],
		["dt_main2_e", E(258.4, -721.8, 1.8), E(268.7, -766.0, 3.0), 15.0],
		["dt_main2_w", E(241.6, -728.2, 1.8), E(263.1, -768.1, 3.0), 15.0],
		["dt_main3_e", E(308.4, -856.8, 1.8), E(318.7, -901.0, 3.0), 15.0],
		["dt_main3_w", E(291.6, -863.2, 1.8), E(313.1, -903.1, 3.0), 15.0],
		["dt_main4_e", E(368.4, -1036.8, 1.8), E(378.7, -1081.0, 3.0), 15.0],
		["dt_main4_w", E(351.6, -1043.2, 1.8), E(373.1, -1083.1, 3.0), 15.0],
		["dt_main_aerial_n", A(330.0, -960.0, 40.0), A(220.0, -680.0, 0.0), 15.0],
		["county_square", E(150.0, 640.0, 2.2), E(20.0, 690.0, 6.0), 15.0],
		["county_square_st", E(112.5, 615.7, 2.0), E(40.0, 650.0, 3.0), 15.0],
		["west_end_augusta", E(-275.0, 95.0, 2.0), E(-300.0, 135.0, 3.0), 15.0],
		["west_end_aerial", A(-200.0, 60.0, 40.0), A(-400.0, 200.0, 0.0), 15.0],
		["new_w_earle", E(250.0, -1945.0, 2.0), E(265.2, -1962.4, 2.0), 15.0],
		["new_w_earle_high", A(230.0, -1930.0, 20.0), A(265.2, -1962.4, 0.0), 15.0],
		["new_overbrook", E(2050.0, -1340.0, 2.0), E(2066.0, -1359.2, 2.0), 15.0],
		["new_overbrook_high", A(2040.0, -1320.0, 20.0), A(2066.0, -1359.2, 0.0), 15.0],
		["new_morrah", E(2010.0, -1410.0, 2.0), E(2031.0, -1434.0, 2.0), 15.0],
		["new_morrah_high", A(1995.0, -1395.0, 22.0), A(2031.0, -1434.0, 0.0), 15.0],
		["new_wgv_ccp", E(-1875.0, -290.0, 2.0), E(-1897.0, -311.0, 2.0), 15.0],
		["new_wgv_ccp_high", A(-1860.0, -275.0, 22.0), A(-1897.0, -311.0, 0.0), 15.0],
		["falls_reedy_peace", E(-40.0, -200.0, 2.0), E(-90.0, -160.0, 2.0), 15.0],
		["falls_main_bridge_walk", E(-10.0, -60.0, 1.8), E(-60.0, -20.0, 1.0), 15.0],
		["clev_zoo_road", A(1100.0, 40.0, 18.0), A(1176.0, -20.0, 0.0), 15.0],
		["cast_earle", E(255.0, -1940.0, 1.8), E(267.4, -1947.8, 1.5), 15.0],
		["cast_earle_high", A(245.0, -1925.0, 18.0), A(267.4, -1947.8, 0.0), 15.0],
		["cast_mountainview", E(348.0, -2705.0, 1.8), E(359.7, -2716.3, 1.5), 15.0],
		["cast_mountainview_high", A(338.0, -2692.0, 18.0), A(359.7, -2716.3, 0.0), 15.0],
		["cast_morrah", E(-2850.0, 395.0, 1.8), E(-2894.3, 373.1, 1.5), 15.0],
		["cast_morrah_high", A(-2835.0, 405.0, 22.0), A(-2894.3, 373.1, 0.0), 15.0],
		["clev_slab_top", A(752.0, 418.0, 10.0), A(728.0, 432.0, 0.0), 15.0],
		["srtfix_f_side", T(-780.0, -428.0, 4.0), T(-777.0, -437.0, 0.0), 15.0],
	]

func run():
	var out := ""
	var tag := "shot"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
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
		host.env.load_state({"season": "summer", "hour": float(s[3]), "frozen": true})
		p.global_position = eye
		cam.global_transform = Transform3D(Basis(), eye).looking_at(s[2], Vector3.UP)
		await settle(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join("%s_%s.jpg" % [tag, nm]), 0.82)
		print("B39W STILL %s eye=%s t=%d s" % [nm, eye, (Time.get_ticks_msec() - t0) / 1000])
	print("B39W DONE")
	quit(0)
