extends SceneTree
# b40 MOVE stills (docs/CHECKPOINT-b40-move.md): the skating stance and the speed-skater sprint from the default follow
# camera (before / after), the ear-hop icons mid-air, close-ups of the skates on the kit feet (both builds, stand /
# cruise / sprint, before / after the fit), and the store padlock + before -> after perk text.
# Headless dry run: tools/run_check.sh --timeout=400 game/player/tests/render_b40_move.gd
# Stills (Mac, Metal): --resolution 1280x800 ... -- --render --out=/abs/dir
var PL: GDScript
var main: Node
var p: CharacterBody3D
var render := false
var out_dir := "user://b40_move"
var spot := Vector3.ZERO
var n_shots := 0
var only := ""   # --only=feet,hops: just those parts

func frames(n: int):
	for i in n: await physics_frame

func shot(name: String, settle := 8):
	n_shots += 1
	if not render:
		print("B40MV shot ", name)
		return
	for i in settle: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("B40MV still ", name)

func release_all():
	for a in ["move_forward", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)

func place(mode: String, yaw := 0.0):
	release_all()
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.hold_clip = ""
	p.mode = mode
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.rotation = Vector3(0, yaw, 0)
	p.global_position = spot + Vector3.UP * 0.3
	p.cam_yaw = 0.0
	p.cam_pitch = deg_to_rad(PL.CAM_PITCH0)
	p._cam_fresh = true
	await frames(30)

func set_ears(n: int):
	var ids := []
	for i in n: ids.append("test_%d" % i)
	main.save.rabbit_ears = ids
	main.econ[1] = main.save

func set_look(build: String, outfit: String):
	main.save.appearance = PL.normalize({"build": build, "outfit": outfit})
	p.appearance = main.save.appearance
	p._build_visual()
	await frames(5)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = a.trim_prefix("--only=")
	PL = load("res://player/player.gd")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	if render:
		root.disable_3d = false
		var wn := main.get_node_or_null("World")
		if wn: wn.visible = true
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.5)
	main.save.free_play = false
	p.allowed = ["walk", "bike", "skates"]
	# the open lawn path at Unity Park (wide, flat, good light), else the b37 spot by Falls Park
	var c: Vector3 = main.lm.unity_park if main.lm.has("unity_park") else main.lm.falls_park + Vector3(60, 0, 0)
	spot = main.ground(Vector2(c.x, c.z))
	await main.teleport(spot + Vector3.UP)
	await frames(240)
	spot = main.ground(Vector2(c.x, c.z))
	await set_look("female", "skater")
	if only == "" or "cam" in only: await follow_cam()
	if only == "" or "hops" in only: await hop_icons()
	if only == "" or "feet" in only: await feet()
	if only == "" or "store" in only: await store()
	print("B40MV DONE shots=%d" % n_shots)
	quit(0)

# --- follow camera: stance and stride, before (b39 clip + 1:1 boots) / after ---------------------------------------
func ride(sprint: bool, secs: float):
	await place("skates")
	Input.action_press("move_forward")
	if sprint: Input.action_press("sprint")
	await frames(int(secs * 60))

func follow_cam():
	for before in [true, false]:
		PL.SKATE_POSE_ON = not before
		PL.SKATE_FIT_ON = not before
		var tag := "before" if before else "after"
		await ride(false, 2.5)
		await shot("cam_cruise_%s" % tag, 2)
		await frames(17)
		await shot("cam_cruise_%s_b" % tag, 2)
		release_all()
		await ride(true, 2.5)
		for i in (1 if before else 3):
			await shot("cam_sprint_%s_%d" % [tag, i], 2)
			await frames(19)
		release_all()
	PL.SKATE_POSE_ON = true
	PL.SKATE_FIT_ON = true

# --- the ear-hop icons mid-air ----------------------------------------------------------------------------------
func hop_icons():
	set_ears(6)
	for mode in ["walk", "skates"]:
		await place(mode)
		if mode == "skates":
			Input.action_press("move_forward")
			await frames(90)
		Input.action_press("jump"); await frames(2); Input.action_release("jump")
		await frames(14)
		for i in 2:
			Input.action_press("jump"); await frames(2); Input.action_release("jump")
			await frames(10)
		await shot("hops_midair_%s" % mode, 2)
		release_all()
		for i in 240:
			await physics_frame
			if p.grounded(): break
		await frames(30)
		await shot("hops_landed_%s" % mode, 2)
	set_ears(0)

# --- skates on the feet: close-ups ----------------------------------------------------------------------------------
func pose(clip: String, phase: float):  # hold one frame of a clip: only the animation players stop, the skeletons
	p.rider_anim.process_mode = Node.PROCESS_MODE_INHERIT  # keep updating (so skeleton_updated still seats the boots)
	p.hold_clip = clip
	await frames(15)  # past the 0.2 s cross-fade
	var a: Animation = p.rider_anim.get_animation(clip)
	for ap in [p.rider_anim, p.rider_anim_lod1]:
		if ap == null: continue
		ap.process_mode = Node.PROCESS_MODE_DISABLED
		ap.seek(a.length * phase, true)
	await process_frame
	print("B40MV pose %s %.2f foot.L %s" % [clip, phase, p.rider_skel.get_bone_global_pose(p.rider_skel.find_bone("foot.L")).origin])

func feet():
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	var looks := [["female", "skater"], ["male", "casual"]]
	for lk in looks:
		await set_look(lk[0], lk[1])
		await place("skates")
		for before in [true, false]:
			PL.SKATE_FIT_ON = not before
			for cp in ([["motion/skate_stand", 0.0], ["motion/skate_sprint", 0.45]] if before else [["motion/skate_stand", 0.0], ["motion/skate", 0.4], ["motion/skate_sprint", 0.2], ["motion/skate_sprint", 0.45], ["motion/skate_sprint", 0.9]]):
				await pose(cp[0], cp[1])
				for view in [["side", Vector3(1.7, 0.55, -0.15)], ["front", Vector3(1.0, 0.6, -1.45)]]:
					var at: Vector3 = p.global_transform * Vector3(0, 0.32, 0)
					cam.global_position = p.global_transform * view[1]
					cam.look_at(at)
					cam.make_current()
					await shot("feet_%s_%s_%s_%s_%d" % [lk[0], "before" if before else "after", str(cp[0]).trim_prefix("motion/"), view[0], int(cp[1] * 100)], 3)
		PL.SKATE_FIT_ON = true
		p.hold_clip = ""
		for ap in [p.rider_anim, p.rider_anim_lod1]:
			if ap: ap.process_mode = Node.PROCESS_MODE_INHERIT
	cam.queue_free()
	await frames(5)
	await set_look("female", "skater")

# --- the store: padlock + before -> after numbers -------------------------------------------------------------------
func store():
	p.process_mode = Node.PROCESS_MODE_INHERIT
	await place("walk")
	var life = main.lifestyle
	main.save.bucks = 5000
	for v in ["jetpack", "skates"]: main.save.get("owned", []).erase(v)
	main.econ[1] = main.save
	life.shop()
	await frames(5)
	var panel = life.panel
	for want in [["Gear", "perk_swamp_tank"], ["Ride kit", "wheels_glow"], ["Gear", "perk_trail_flask"], ["Gear", "upg_paris_lungs"]]:
		panel.category = want[0]
		panel.index = 0
		panel.refresh()
		for i in panel.items.size():
			if panel.items[i].id == want[1]: panel.index = i
		panel.refresh()
		await frames(10)
		print("B40MV store %s: button '%s' disabled=%s lock=%s detail=%s" % [want[1], panel.purchase.text, panel.purchase.disabled, panel.lock_overlay.visible, panel.detail.text.replace("\n", " | ")])
		await shot("store_%s" % want[1], 6)
	life.close_panel()
