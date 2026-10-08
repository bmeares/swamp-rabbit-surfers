extends SceneTree
# b40 POLISH2: hair coverage close-ups (Bennett: "a bit of skin poking through hair (ponytail)"). The player's wardrobe rider
# on both builds with every long / tied style and the widest head (face_round), posed mid-clip in idle, run, sprint, skate,
# pedal and jump (the ear hop), from behind (nape) and three-quarter back. Mac (Metal):
#   godot --path game -s res://../tools/render_b40_hair.gd -- <out_dir>
# Writes <build>_<hair>_<clip>_<view>.png (420x420) and one sheet per build and hair: sheet_<build>_<hair>.png (rows = clips,
# cols = views).
const HAIRS := ["ponytail", "bun", "lowbun", "long", "wavy", "mane", "bob"]
const CLIPS := [["idle", 1.0], ["run", 0.25], ["sprint", 0.2], ["skate", 0.4], ["pedal", 0.3], ["jump", 0.25]]
const VIEWS := [["nape", 180.0, -0.02], ["back34", 140.0, 0.06], ["side", 95.0, 0.0]]
const CELL := 420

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
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)

func run():
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "user://b40_hair"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(CELL, CELL)
	_env()
	var cam := Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	cam.current = true
	var PL = load("res://player/player.gd")
	for build in ["female", "male"]:
		for hair in HAIRS:
			var files := []
			for clip in CLIPS:
				var a: Dictionary = PL.normalize({"build": build, "outfit": "casual", "hair": hair, "face": "round", "skin_tone": 1, "hair_colour": 0})
				var r: Node3D = PL.wardrobe_rider(a, false, false)
				if r == null: continue
				root.add_child(r)
				var aps := r.find_children("*", "AnimationPlayer", true, false)
				var ap: AnimationPlayer = aps.front() if not aps.is_empty() else null
				if ap and ap.has_animation(clip[0]):
					ap.play(clip[0])
					ap.seek(float(clip[1]) * ap.get_animation(clip[0]).length, true)
					ap.advance(0.0)
					ap.pause()
				var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false).front()
				var att := BoneAttachment3D.new()
				att.bone_name = "head"
				sk.add_child(att)
				for i in 4: await process_frame
				var head: Vector3 = att.global_position + Vector3(0, 0.12, 0)
				var hips: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hips")).origin
				print("HAIR_POSE %s %s %s head %s hips %s" % [build, hair, clip[0], head, hips])
				for v in VIEWS:
					var az := deg_to_rad(float(v[1]))
					cam.position = head + Vector3(sin(az), 0.0, -cos(az)) * 0.95 + Vector3(0, float(v[2]) + 0.05, 0)  # the kit faces -Z
					cam.look_at(head, Vector3.UP)
					for i in 4: await process_frame
					await RenderingServer.frame_post_draw
					var f := out.path_join("%s_%s_%s_%s.png" % [build, hair, clip[0], v[0]])
					root.get_texture().get_image().save_png(f)
					files.append(f)
				r.queue_free()
				await process_frame
			var cols := VIEWS.size()
			var rows := int(ceil(files.size() / float(cols)))
			var img := Image.create(CELL * cols, CELL * rows, false, Image.FORMAT_RGBA8)
			for i in files.size():
				var im := Image.load_from_file(files[i])
				im.convert(Image.FORMAT_RGBA8)
				img.blit_rect(im, Rect2i(0, 0, CELL, CELL), Vector2i((i % cols) * CELL, (i / cols) * CELL))
			img.save_png(out.path_join("sheet_%s_%s.png" % [build, hair]))
			print("HAIR_SHEET %s %s %d" % [build, hair, files.size()])
	print("HAIR_DONE")
	quit(0)
