extends SceneTree
# b40 CHAR stills (Mac, Metal): the eight real people as content.npc_body builds them, with the new character kit
# (--kit, default) or the b39 Codex bodies (--old). Personality idles are sampled mid-clip.
#   godot --path game -s res://../tools/render_b40_char.gd -- <out_dir> [--old]
# Writes per person <id>_{face,stage,far}.png (1.1 m / 9 m / 45 m zoomed onto LOD1), labelled contact sheets
# contact_{face,stage,far}.png, group rows row_9m.png / row_45m.png at a game-like 60 deg FOV, and the shuffled
# unlabelled recognition test lineup_test_{face,stage,9m}.png with its answer key lineup_key.txt.
const IDS := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "shanna_raines", "cameron_campbell"]
const SHUFFLE := [5, 2, 7, 0, 3, 6, 1, 4]  # fixed so the key is reproducible: letter A.. -> IDS[SHUFFLE[i]]
const CELL := Vector2i(300, 300)
const SEEK := {"mary_mcgowan": 0.0, "knox_white": 1.95, "cameron_campbell": 2.4}  # idle clip time for the stills (face up / mid-wave)

func _initialize(): call_deferred("run")

func _env():
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb6c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 155, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(400, 400)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("8a9a6a")
	ground.material_override = gm
	root.add_child(ground)

func _body(row: Dictionary) -> Node3D:
	var body: Node3D = load("res://content/content.gd").npc_body(row)
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(body)
	if body.has_meta("lod1"): holder.add_child(body.get_meta("lod1"))
	for ch in holder.get_children():
		var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
		if ap and ap.has_animation("idle"):
			ap.play("idle")
			ap.seek(SEEK.get(str(row.get("id", "")), 1.6), true)
			ap.pause()
	return holder

func _shot(cam: Camera3D, path: String):
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func _sheet(files: Array, labels: Array, cols: int, out: String):
	var rows := int(ceil(files.size() / float(cols)))
	var img := Image.create(CELL.x * cols, (CELL.y + 26) * rows, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for i in files.size():
		var im := Image.load_from_file(files[i])
		im.resize(CELL.x, CELL.y)
		img.blit_rect(im, Rect2i(Vector2i.ZERO, CELL), Vector2i((i % cols) * CELL.x, (i / cols) * (CELL.y + 26) + 26))
	img.save_png(out)
	# labels go in a sidecar (no font raster in a headless-free SceneTree): <out>.txt, left-to-right, top-to-bottom
	var f := FileAccess.open(out.get_basename() + ".txt", FileAccess.WRITE)
	f.store_string("\n".join(labels))

func run():
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() and not args[0].begins_with("--") else "user://b40_char"
	load("res://content/char_kit.gd").on = "--old" not in args
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(900, 900)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var by := {}
	for r in rows: by[r.id] = r
	_env()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var shots := [["face", 1.25, 35.0], ["stage", 9.0, 16.0], ["far", 45.0, 3.6]]
	for id in IDS:
		var h := _body(by[id])
		var sy := float(by[id].get("body_scale", [1, 1, 1])[1])
		var head_y := 1.6 * sy
		for shot in shots:
			cam.fov = shot[2]
			var aim := Vector3(0, head_y - 0.06 if shot[0] == "face" else 0.9 * sy, 0)
			cam.position = Vector3(0.12 * float(shot[1]), aim.y + (0.0 if shot[0] == "face" else 0.05 * float(shot[1])), -float(shot[1]))  # kit faces -Z
			cam.look_at(aim)
			await _shot(cam, out.path_join("%s_%s.png" % [id, shot[0]]))
		h.queue_free()
		await process_frame
	for s in ["face", "stage", "far"]:
		_sheet(IDS.map(func(i): return out.path_join("%s_%s.png" % [i, s])), IDS.map(func(i): return by[i].name), 4, out.path_join("contact_%s.png" % s))
		var test: Array = SHUFFLE.map(func(k): return out.path_join("%s_%s.png" % [IDS[k], s]))
		_sheet(test, ["A", "B", "C", "D", "E", "F", "G", "H"], 4, out.path_join("lineup_test_%s.png" % s))
	var key := []
	for i in SHUFFLE.size(): key.append("%s = %s" % ["ABCDEFGH"[i], by[IDS[SHUFFLE[i]]].name])
	FileAccess.open(out.path_join("lineup_key.txt"), FileAccess.WRITE).store_string("\n".join(key))
	# group rows at a game-like FOV: everyone side by side, 1.6 m apart
	root.size = Vector2i(1600, 700)
	for order in [["row", IDS], ["lineup_test_row", SHUFFLE.map(func(k): return IDS[k])]]:
		var hs := []
		var ids: Array = order[1]
		for i in ids.size():
			var h := _body(by[ids[i]])
			h.position.x = (i - (ids.size() - 1) / 2.0) * 1.6
			hs.append(h)
		for d in [9.0, 45.0]:
			cam.fov = 60.0
			cam.position = Vector3(0, 1.7, -d)
			cam.look_at(Vector3(0, 1.0, 0))
			if d > 20.0:
				cam.fov = 60.0
			await _shot(cam, out.path_join("%s_%dm.png" % [order[0], int(d)]))
		for h in hs: h.queue_free()
		await process_frame
	# the player's wardrobe (masculine / feminine builds, outfits, a hat, the riding helmet) and a crowd sample
	var PL = load("res://player/player.gd")
	var looks := [{"build": "male", "outfit": "casual", "hair": "crop", "face": "oval", "skin_tone": 3, "hair_colour": 1},
		{"build": "female", "outfit": "sundress", "hair": "bun", "face": "freckles", "skin_tone": 1, "hair_colour": 3},
		{"build": "male", "outfit": "furman", "hair": "curls", "face": "beard", "skin_tone": 5, "hair_colour": 0},
		{"build": "female", "outfit": "cycling", "hair": "ponytail", "face": "round", "skin_tone": 2, "hair_colour": 4, "helmet_colour": 2},
		{"build": "male", "outfit": "flannel", "hair": "long", "face": "oval", "glasses": "round", "skin_tone": 0, "hair_colour": 2, "gear": {"head": "hat_beanie_paris"}},
		{"build": "female", "outfit": "wintercoat", "hair": "bob", "face": "oval", "skin_tone": 4, "hair_colour": 1, "gear": {"head": "hat_straw_market"}}]
	var hs := []
	for i in looks.size():
		var a: Dictionary = PL.normalize(looks[i])
		var r: Node3D = PL.wardrobe_rider(a, false, false)
		if r == null: continue
		var h := Node3D.new()
		root.add_child(h)
		h.add_child(r)
		h.position.x = (i - (looks.size() - 1) / 2.0) * 1.3
		var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false).front() if r.find_children("*", "AnimationPlayer", true, false) else null
		if ap and ap.has_animation("idle"):
			ap.play("idle")
			ap.seek(1.0, true)
			ap.pause()
		hs.append(h)
	cam.fov = 40.0
	cam.position = Vector3(0, 1.4, -10.5)
	cam.look_at(Vector3(0, 1.0, 0))
	await _shot(cam, out.path_join("player_wardrobe.png"))
	cam.fov = 14.0
	cam.position = Vector3(-2.0, 1.75, -6.5)
	cam.look_at(Vector3(-2.0, 1.55, 0))
	await _shot(cam, out.path_join("player_faces.png"))
	for h in hs: h.queue_free()
	await process_frame
	var CROWD = load("res://crowd/crowd.gd")
	var styles := ["casual", "business", "sundress", "hoodie", "runner", "barista", "cycling", "furman", "gardener", "trolley"]
	var ages := ["adult", "adult", "child", "adult", "senior", "adult", "adult", "child", "adult", "senior"]
	hs = []
	for i in 10:
		var nd: Dictionary = CROWD.pick_look({"id": "crowd_sample_%d" % i, "body_type": ["slim", "average", "athletic"][i % 3], "sex": "male" if i % 2 else "female",
			"age_band": ages[i], "outfit_style": styles[i], "outfit": "crowd_sample_%d" % i})
		var h := _body(nd)
		h.position.x = (i - 4.5) * 1.2
		hs.append(h)
	cam.fov = 45.0
	cam.position = Vector3(0, 1.5, -12.0)
	cam.look_at(Vector3(0, 0.9, 0))
	await _shot(cam, out.path_join("crowd_sample.png"))
	for h in hs: h.queue_free()
	await process_frame
	# crowd cost: 96 residents (8 x 12 grid, 2.5 m apart) seen from a plaza camera; draw calls / primitives / frame time
	hs = []
	for i in 96:
		var nd: Dictionary = CROWD.pick_look({"id": "crowd_perf_%d" % i, "body_type": ["slim", "average", "athletic"][i % 3], "sex": "male" if i % 2 else "female",
			"age_band": ["adult", "adult", "child", "adult", "senior"][i % 5], "outfit_style": styles[i % styles.size()], "outfit": "crowd_perf_%d" % i})
		var h := _body(nd)
		h.position = Vector3((i % 12 - 5.5) * 2.5, 0, (i / 12) * 2.5 + 4.0)
		h.rotation.y = PI + (i % 7) * 0.4
		hs.append(h)
		for ch in h.get_children():
			var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
			if ap: ap.play()  # animated, as on the street
	root.size = Vector2i(1280, 800)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	cam.fov = 70.0
	cam.position = Vector3(0, 1.7, -6.0)
	cam.look_at(Vector3(0, 1.0, 14.0))
	for i in 90: await process_frame
	var t0 := Time.get_ticks_usec()
	var n := 240
	var draws := 0
	var prims := 0
	for i in n:
		await process_frame
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("CROWD_PERF mode=%s bodies=96 draws=%d prims=%d frame_ms=%.2f" % ["old" if "--old" in args else "kit", draws / n, prims / n, ms])
	await _shot(cam, out.path_join("crowd_perf.png"))
	for h in hs: h.queue_free()
	print("RENDER_B40_CHAR done ", out)
	quit()
