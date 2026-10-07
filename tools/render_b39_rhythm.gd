extends SceneTree
# b39 RHYTHM stills (needs a GPU: the Mac). Steve's concert at 2 / 3 / 4 lanes over the live TD Stage at dusk, and
# Mary's trick-show parade mid-combo (bike on Medium, skates on Hard), at Steam Deck 1280x800.
#   Godot --path game --rendering-driver metal --resolution 1280x800 -s res://../tools/render_b39_rhythm.gd -- --out=/abs/dir
var host: Node
var out := ""

func _initialize(): call_deferred("run")

func shot(name: String):
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() == "headless":
		print("B39RHYTHM (headless, no image) ", name)
		return
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.88)
	print("B39RHYTHM STILL ", name)

func frames(n: int):
	for i in n: await process_frame

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	if "--quick" in OS.get_cmdline_user_args():  # logic dry run on the Linux box: no world, no settle
		host.SAVE = "user://b39_rhythm_shots.json"; host._offline(); await process_frame; host.menus.hide_title()
		host.content.set_physics_process(false); host.me().set_physics_process(false)
		for n in ["World", "Traffic", "Wildlife"]:
			if host.get_node_or_null(n): host.get_node(n).process_mode = Node.PROCESS_MODE_DISABLED
		await shows()
		return
	var nt := 0
	while (host.menus == null or host.menus.title_ui == null) and not host.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await host.begin(true)
	if host.me() == null: host._offline()
	await frames(10)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	host.SAVE = "user://b39_rhythm_shots.json"
	host.save.free_play = false
	root.get_node("Weather").force("clear")
	host.env.load_state({"season": "fall", "hour": 19.2, "frozen": true})
	root.get_node("ControllerUI").pad_active = true
	var stage = host.get_node("TdStage")
	var meet: Vector2 = stage.meeting_xz()
	await host.teleport(host.ground(meet))
	var w = host.get_node("World")
	var t0 := Time.get_ticks_msec()
	await frames(20)
	while w.ring_progress(meet, 200.0, true) < 0.98 and Time.get_ticks_msec() - t0 < 60000: await process_frame
	await frames(60)
	await shows()

func shows():
	host.save.free_play = false
	root.get_node("ControllerUI").pad_active = true
	var life = host.lifestyle
	var levels: Array = [0, 1, 2]
	if "--parade-only" in OS.get_cmdline_user_args(): levels = []
	if "--retake" in OS.get_cmdline_user_args(): levels = [2]
	for level in levels:
		host.save["difficulty"] = level
		host.save.quests["q_steve_concert"] = {"step": 0, "n": 0}
		life.start_story_concert("q_steve_concert")
		await frames(30)
		life.backing.seek(62.0)
		await frames(150)
		var ui = life.panel
		ui.combo = 14
		ui.energy = 70
		ui.points = 9400
		# land the next note in each lane for sparkles and a lit ring
		for slot in ui.lanes:
			ui.sparks.append({"slot": slot, "born": Time.get_ticks_msec() / 1000.0 - .1 * slot, "perfect": slot % 2 == 0})
			ui.lane_flash[slot] = Time.get_ticks_msec() / 1000.0 + .12
		ui.feedback = "Perfect!"
		ui.feedback_until = life.concert_time + 1.0
		await frames(2)
		await shot("concert_%dlanes_pad" % ui.lanes)
		if level == 2:
			root.get_node("ControllerUI").pad_active = false
			ui.layout()
			await frames(10)
			await shot("concert_4lanes_keys")
			root.get_node("ControllerUI").pad_active = true
		life.end_story_concert(); life.close_panel()
		await frames(20)
	# the parade, mid-combo
	for spec in [[1, "bike"], [2, "skates"], [0, "bike"]]:
		host.save["difficulty"] = spec[0]
		host.save.quests["q_mary_parade"] = {"step": 0, "n": 0.0}
		life.start_story_parade(spec[1])
		await frames(10)
		var pt = life.panel
		var k := 0
		var next := 0.6
		var shots := 0
		while pt.elapsed < 24.0:
			if pt.elapsed >= next:
				pt.trick(pt.tricks.find(pt.request_kind) if pt.request_kind != "" and k % 3 == 0 else k % pt.tricks.size())
				k += 1
				next += 1.05
			await process_frame
			if shots == 0 and pt.elapsed > 9.0 and pt.big_born > pt.elapsed - .15:
				await shot("parade_%s_%dtricks_combo" % [spec[1], pt.tricks.size()]); shots += 1
			elif shots == 1 and pt.elapsed > 17.0 and pt.hype_level == 3 and pt.request_kind != "" and pt.big_born > pt.elapsed - .2:
				await shot("parade_%s_%dtricks_roaring" % [spec[1], pt.tricks.size()]); shots += 1
		if shots < 2: await shot("parade_%s_%dtricks_late" % [spec[1], pt.tricks.size()])
		var count: int = pt.tricks.size()
		pt.points = maxi(pt.points, pt.target + 1)
		pt.elapsed = pt.DURATION - .05
		await frames(10)
		await shot("parade_%s_%dtricks_result" % [spec[1], count])
		life.close_panel()
		await frames(10)
	print("B39RHYTHM DONE")
	quit(0)
