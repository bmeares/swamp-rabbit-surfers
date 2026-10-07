extends SceneTree
# b39 CAST stills (Mac, Metal): face close-ups of the real people as the game builds them (content.npc_body, the same
# body every stand-in uses: residents, cutscenes, the concert stage, the district crew), at conversation distance
# (~1.2 m, LOD0) and at stage / cutscene distance (~9 m, LOD0) and beyond 40 m (LOD1). Neutral studio light.
#   godot --path game -s res://../tools/render_b39_cast.gd -- <out_dir>
const IDS := ["steve_eager", "cameron_campbell", "shanna_raines", "main_st_mike", "knox_white", "mary_mcgowan", "shannon_lavrine", "tima_belge"]

func _initialize(): call_deferred("run")

func run():
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "user://b39_cast"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(900, 900)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var by := {}
	for r in rows: by[r.id] = r
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb6c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	for id in IDS:
		var body: Node3D = load("res://content/content.gd").npc_body(by[id])
		var holder := Node3D.new()
		root.add_child(holder)
		holder.add_child(body)
		if body.has_meta("lod1"): holder.add_child(body.get_meta("lod1"))
		var ap: AnimationPlayer = body.get_meta("anim") if body.has_meta("anim") else null
		if ap and ap.has_animation("idle"): ap.play("idle")
		var head_y := 1.62 * float(by[id].get("body_scale", [1, 1, 1])[1])
		for shot in [["face", 1.1, 35.0], ["stage", 9.0, 30.0], ["far", 45.0, 6.0]]:
			cam.fov = shot[2]
			cam.position = Vector3(0, head_y, -float(shot[1]))  # NPC glbs face -Z
			cam.look_at(Vector3(0, head_y - (0.0 if shot[0] == "face" else 0.5), 0))
			for i in 8: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [id, shot[0]]))
		holder.queue_free()
		await process_frame
	print("RENDER_B39_CAST done ", out)
	quit()
