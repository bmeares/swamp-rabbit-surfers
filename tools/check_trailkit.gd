extends SceneTree
# Isolated wardrobe geometry/UI check; optional --out=/tmp/trailkit captures both builds/LODs natively.
var PLAYER: Script
var GEAR: Script
var WARDROBE: Script
var failures := 0
var out := ""
func _initialize(): call_deferred("run")
func settle():
	for i in 5: await process_frame
func check(good: bool, text: String):
	print("TRAILKIT ", "PASS " if good else "FAIL ", text)
	if not good: failures += 1
func capture(label: String):
	if out == "" or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
func run():
	PLAYER = load("res://player/player.gd")
	GEAR = load("res://player/gear_visuals.gd")
	WARDROBE = load("res://ui/wardrobe.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(2.3, 1.6, 3.3)
	camera.look_at(Vector3(0, 1.1, 0))
	camera.fov = 32
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-25, -25, 0)
	sun.light_energy = 1.5
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("263342")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("dbe7ee")
	environment.environment.ambient_light_energy = 0.65
	stage.add_child(environment)
	for build in ["male", "female"]:
		for lod in [false, true]:
			for id in ["trailkit_sunset_scarf", "trailkit_picnic_pack", "trailkit_firefly_wings"]:
				var look: Dictionary = PLAYER.normalize({"build": build, "gear": {"trailkit": id, "head": "hat_bucket_reedy"}})
				check(PLAYER.normalize(JSON.parse_string(JSON.stringify(look))) == look, "saved look round-trip %s %s LOD%s" % [build,id,int(lod)])
				var rider: Node3D = PLAYER.wardrobe_rider(look, lod)
				check(rider != null, "real rider available %s LOD%s" % [build,int(lod)])
				if rider == null: continue
				stage.add_child(rider)
				rider.rotation.y = PI if id == "trailkit_sunset_scarf" else 0.0
				await settle()
				var worn := []
				for node in rider.find_children("Gear_*", "", true, false):
					if node.get_meta("srs_gear_id", "") == id: worn.append(node)
				check(worn.size() == 1 and worn[0].get_child(0).find_children("*", "MeshInstance3D", true, false).size() >= 8, "distinct mounted geometry %s %s LOD%s" % [build,id,int(lod)])
				await capture("%s_%s_lod%d" % [id,build,int(lod)])
				look.gear.erase("trailkit")
				PLAYER.apply_look(rider, look)
				check(rider.find_children("Gear_*", "", true, false).all(func(n): return n.get_meta("srs_gear_id", "") != id), "switching off removes all geometry %s" % id)
				rider.free()
	stage.free()
	var menus: Node = load("res://ui/menus.gd").new()
	var wardrobe = WARDROBE.new(menus, {"gear": {"head": "hat_bucket_reedy"}}, {"new_game": true})
	root.add_child(wardrobe)
	await settle()
	for id in ["trailkit_sunset_scarf", "trailkit_picnic_pack", "trailkit_firefly_wings"]:
		wardrobe.set_value("trailkit", id)
		check(GEAR.equipped(wardrobe.look, "trailkit") == id and GEAR.equipped(wardrobe.look, "head") == "hat_bucket_reedy", "Wardrobe selection preserves owned gear %s" % id)
	wardrobe.step("trailkit", 1)
	check(GEAR.equipped(wardrobe.look, "trailkit") == "", "Wardrobe cycles back to None")
	wardrobe.set_value("trailkit", "trailkit_firefly_wings")
	for size in [Vector2i(1280,800), Vector2i(390,844), Vector2i(360,800), Vector2i(844,390)]:
		root.size = size
		await settle()
		var start: Control = wardrobe.find_child("Start", true, false)
		check(root.get_visible_rect().grow(1).encloses(start.get_global_rect()), "Start stays accessible with seventh wardrobe row %s (%s, panel %s)" % [size,start.get_global_rect(),wardrobe.panel.get_global_rect()])
		await capture("wardrobe_%dx%d" % [size.x,size.y])
	# Exact title_ui release-gate contract: enlarged UI must fit every picker without scrolling.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1280,720)
	for value in [[1280,800,1.0],[1280,800,1.2],[1280,800,1.32],[1280,720,1.0],[2400,1080,1.15],[2400,1080,1.15 * 1.32]]:
		root.size = Vector2i(value[0],value[1])
		root.content_scale_factor = value[2]
		await settle()
		var visible := root.get_visible_rect().grow(1)
		var start: Control = wardrobe.find_child("Start", true, false)
		check(visible.encloses(start.get_global_rect()) and visible.encloses(wardrobe.panel.get_global_rect()) and wardrobe.rows_box.size.y <= wardrobe.scroll.size.y + 1.5, "scaled Wardrobe no-scroll %s (rows %s / scroll %s, need %s, panel %s)" % [value,wardrobe.rows_box.size.y,wardrobe.scroll.size.y,wardrobe._needed(),wardrobe.panel.size])
	wardrobe.free()
	menus.free()
	await settle()
	print("TRAILKIT_CHECK ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
