extends SceneTree
## Looks at the rider from all sides: one sheet per clip, moments from left to right, views from top to bottom. Needs a display.
## godot --path game --resolution 480x560 -s res://../tools/render_outfit.gd -- --out=DIR [--build=female] [--outfit=sundress]
##   [--look='{"face":"freckles","hair":"bob"}'] [--clips=walk,run,sit] [--frames=4] [--views=front,side,back,quarter] [--mode=walk]
##   [--head] close to the face   [--far] the distant version (seen through a long lens)   [--name=PREFIX]
## Without --clips it prints the clips there are.
const PLAYER := "res://player/player.gd"
const VIEWS := {"front": Vector3(0, .05, -1), "side": Vector3(1, .05, 0), "back": Vector3(0, .05, 1), "left": Vector3(-1, .05, 0),
	"quarter": Vector3(.62, .12, -.78), "other": Vector3(-.62, .12, -.78), "rear": Vector3(.6, .2, .8), "low": Vector3(.35, -.12, -1), "above": Vector3(.3, .9, -.8)}
var cam: Camera3D

func _initialize(): run.call_deferred()

func arg(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key): return a.substr(key.length() + 3)
	return fallback

func stage():
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("bcd3e2")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfe8f2")
	env.ambient_light_energy = .75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 145, 0)
	sun.light_energy = 1.2
	root.add_child(sun)
	cam = Camera3D.new()
	root.add_child(cam)

func run():
	stage()
	var out := arg("out", "/tmp/outfit")
	DirAccess.make_dir_recursive_absolute(out)
	var look := {"build": arg("build", "female"), "outfit": arg("outfit", "sundress"), "hair": "bob", "face": "oval", "skin_tone": 1, "hair_colour": 1}
	var more = JSON.parse_string(arg("look", "{}"))
	if more is Dictionary: look.merge(more, true)
	var p: CharacterBody3D = load(PLAYER).new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	p.set_physics_process(false)
	p.set_process(false)
	p.appearance = look
	p.mode = arg("mode", "walk")
	for i in 4: await process_frame
	var far := "--far" in OS.get_cmdline_user_args()
	var head := "--head" in OS.get_cmdline_user_args()
	var anims: Array = [p.rider_anim, p.rider_anim_lod1].filter(func(a): return is_instance_valid(a))
	var clips := Array(arg("clips").split(",", false))
	if clips.is_empty():
		print("CLIPS ", ",".join(p.rider_anim.get_animation_list()))
		quit()
		return
	var frames := int(arg("frames", "4"))
	var views := Array(arg("views", "front,side,back,quarter").split(",", false))
	var w := root.size.x
	var h := root.size.y
	for clip: String in clips:
		if not p.rider_anim.has_animation(clip):
			print("NO CLIP ", clip)
			continue
		var sheet := Image.create(w * frames, h * views.size(), false, Image.FORMAT_RGB8)
		for f in frames:
			for ap: AnimationPlayer in anims:
				ap.play(clip)
				ap.seek(ap.get_animation(clip).length * f / frames, true)
				ap.pause()
			await process_frame
			var sk: Skeleton3D = p.rider_skel
			var at: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head" if head else "hips"))).origin
			at += Vector3.UP * (.14 if head else .02)
			var size := .95 if head else 2.15      # m from the top of the picture to the bottom
			var away := 48.0 if far else (2.4 if head else 5.0)
			cam.fov = rad_to_deg(2.0 * atan(size * .5 / away))
			for v in views.size():
				var way: Vector3 = VIEWS[views[v]]
				cam.look_at_from_position(at + p.global_basis * way.normalized() * away, at)
				cam.make_current()
				for k in 3: await process_frame
				await RenderingServer.frame_post_draw
				var im := root.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(f * w, v * h))
		var file := arg("name", "") + clip.replace("/", "_") + ("_far" if far else "") + ".jpg"
		sheet.save_jpg(out.path_join(file), .9)
		print("SHEET ", file, " views ", ",".join(views))
	quit()
