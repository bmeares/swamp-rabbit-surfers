extends SceneTree
## Compare the downtown landmarks in their city tiles. Use a scratch XDG_DATA_HOME.
## godot --path game -s ../tools/render_court_square.gd -- --out=/tmp/court

var city
var light
var camera: Camera3D
var out := ""
var isolated := false

func _initialize():
	# This photo rig has no Main.ground(). Standalone event previews would
	# place December's parade at the default test elevation (sea level).
	if root.has_node("Events"):
		root.get_node("Events").set_process(false)
		root.get_node("Events").root3d.hide()
	run.call_deferred()

func above(x: float, z: float, height: float) -> Vector3:
	if isolated: return Vector3(x, 16.8 + height, z)
	return Vector3(x, city.surface_y(Vector2(x, z)) + height, z)

func photo(tag: String, at: Vector3, target: Vector3, fov: float):
	camera.fov = fov
	camera.global_position = at
	camera.look_at(target)
	root.disable_3d = false
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var result := frame.save_png(out.path_join(tag + ".png"))
	print("SQUARE ", tag, " from ", at, " to ", target, " calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	assert(result == OK)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg == "--architect": isolated = true
	if out.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	root.disable_3d = true
	light = load("res://world/env.gd").new()
	root.add_child(light)
	light.apply("Ultra" if "--quality=Ultra" in OS.get_cmdline_user_args() else "High")
	light.load_state({"season": "spring", "hour": 10.25, "frozen": true})
	camera = Camera3D.new()
	root.add_child(camera)
	camera.far = 580.
	var p := Vector2(108, -378)
	city = load("res://world/world_builder.gd").new()
	city.name = "World"
	city.stream_focus = p
	city.force_quality = "High"
	city.set_detail_bubble(p, 210.)
	if isolated:
		# Use the exact streamed meshes and materials on an uncluttered site.
		city._dt_load()
		var block := Node3D.new()
		root.add_child(block)
		for key in city.dt_tiles:
			var rows: Array = city.dt_tiles[key].b
			for i in rows.size():
				if rows[i].slug in city.DT_STABLE_MASSINGS:
					city._dt_add(key, block, i)
		var base := MeshInstance3D.new()
		var ground := PlaneMesh.new()
		ground.size = Vector2(260, 260)
		base.mesh = ground
		base.position = Vector3(85,17.22,-388)
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color("d6b595")
		base.material_override = stone
		block.add_child(base)
	else:
		root.add_child(city)
		city.apply_season("spring")
		city.terrain.stream(p)
		var tile := Vector2i(floori(p.x / city.TILE),floori(p.y / city.TILE))
		if not city._built.has(tile): city._build_tile(tile)
		city.stream([p], 120.)
		city._dt_stream([p], true)
	print("SQUARE level ",above(105,-383,0),above(87,-375,0),above(63,-381,0))
	await photo("poinsett", above(111,-357,2.0), Vector3(87,39,-390), 63)
	await photo("clock",above(113,-352,2.3),Vector3(118.35,20.09,-350.34),42)
	await photo("plaza",above(98,-359,1.9),Vector3(96,21.1,-380),54)
	await photo("marquee",above(117,-374,1.9),Vector3(96,20,-385),55)
	await photo("court",above(103,-358,1.8),Vector3(72,23,-379),48)
	await photo("hotel",above(143,-370,18.),Vector3(82,41,-393),52)
	await photo("roof",Vector3(151,77,-331),Vector3(75,52,-395),39)
	await photo("chamber",above(86,-369,3.0),Vector3(132,35,-339),57)
	await photo("courthouse", above(116,-344,2.6),Vector3(80,27,-358),45)
	await photo("hall", above(113,-314,3.0), Vector3(56,35,-320),58)
	await photo("arcade", above(120,-402,1.7), Vector3(109,21,-402),55)
	await photo("patio", above(122,-414,1.8), Vector3(102,21,-425),55)
	await photo("avenue", above(159,-445,6.0), Vector3(111,26,-411),58)
	await photo("main",above(105,-341,2.5),above(120,-377,1.8),55)
	light.set_hour(17.5)
	await photo("judson",above(105,-349,2.5),Vector3(82,25,-358),52)
	await photo("pool",above(103,-366,1.35),Vector3(94,18.8,-373),56)
	await photo("gilt",above(114,-363,1.7),Vector3(85,25,-387),47)
	light.set_hour(21.3)
	await photo("dusk",above(111,-357,2.0),Vector3(87,39,-390),63)
	await photo("evening",above(122,-348,2.3),Vector3(97,24,-360),56)
	await photo("lamps",above(117,-374,2.1),Vector3(96,20,-385),55)
	root.disable_3d = true
	city.free()
	quit()
