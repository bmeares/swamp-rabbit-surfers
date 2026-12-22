extends SceneTree
# b36 STAGE stills (needs a GPU: the Mac): the TD Stage by day from the reference photo's angle (the lawn, Wyche
# Pavilion beyond its south end, RiverPlace across the Reedy), at night with its lights, an overview, Steve at his
# meeting spot, and the concert in progress.
#   Godot --path game --rendering-driver metal -s res://../tools/render_b36_stage.gd -- --render --out=/abs/dir
var host: Node
var out := ""
var cam: Camera3D

func _initialize(): call_deferred("run")

func shot(name: String):
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B36STAGE STILL ", name)

func pad_tap(button: int):
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	for i in 3: await process_frame
	var r := InputEventJoypadButton.new()
	r.button_index = button
	r.pressed = false
	Input.parse_input_event(r)
	for i in 2: await process_frame

func settle(xz: Vector2):
	var w = host.get_node("World")
	var t0 := Time.get_ticks_msec()
	for i in 20: await process_frame
	while w.ring_progress(xz, 200.0, true) < 0.98 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	for i in 60: await process_frame

func hour(h: float):
	host.env.load_state({"season": "fall", "hour": h, "frozen": true})
	for i in 10: await process_frame

func place_cam(at: Vector3, look: Vector3, fov := 55.0):
	cam.fov = fov
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	cam.make_current()

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	var nt := 0
	while (host.menus == null or host.menus.title_ui == null) and not host.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await host.begin(true)
	if host.me() == null: host._offline()
	for i in 10: await process_frame
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	host.SAVE = "user://b36_stage_shots.json"
	root.get_node("Weather").force("clear")
	await hour(16.3)
	var stage = host.get_node("TdStage")
	var meet: Vector2 = stage.meeting_xz()
	await host.teleport(host.ground(meet))
	await settle(meet)
	var p = host.me()
	p.parked = true
	cam = Camera3D.new()
	cam.far = 4000.0
	root.add_child(cam)
	var dc: Vector2 = stage._deck_center()
	var f := Vector2(stage.f3.x, stage.f3.z)
	var s := Vector2(stage.s3.x, stage.s3.z)
	var deck := Vector3(dc.x, stage.deck_y, dc.y)
	# the reference angle: on the lawn in front, a little to the north side, looking back across the deck
	var ref := dc + f * 24.0 - s * 3.0
	var ui_was := {}
	var hide_ui := func(v: bool):  # false: hide every CanvasLayer; true: restore what was showing before
		for c in root.find_children("*", "CanvasLayer", true, false):
			if not v:
				ui_was[c] = c.visible
				c.visible = false
			elif ui_was.has(c): c.visible = ui_was[c]
	hide_ui.call(false)
	p.visible = false
	place_cam(Vector3(ref.x, stage.base_y + 1.7, ref.y), deck + Vector3(0, 3.6, 0) + Vector3(s.x, 0, s.y) * 1.0, 55)
	await shot("01_td_stage_day_ref_angle")
	var side := dc + f * 9.0 + s * 13.0
	place_cam(Vector3(side.x, stage.base_y + 2.0, side.y), deck + Vector3(0, 2.5, 0), 60)
	await shot("02_td_stage_day_from_pavilion_side")
	var air := dc + f * 38.0 + s * 22.0
	place_cam(Vector3(air.x, stage.base_y + 32.0, air.y), deck + Vector3(-f.x, 0, -f.y) * 6.0, 55)
	await shot("03_overview_river_pavilion")
	await hour(20.8)
	place_cam(Vector3(ref.x, stage.base_y + 1.7, ref.y), deck + Vector3(0, 3.6, 0) + Vector3(s.x, 0, s.y) * 1.0, 55)
	await shot("04_td_stage_night")
	place_cam(Vector3(side.x, stage.base_y + 2.0, side.y), deck + Vector3(0, 2.5, 0), 60)
	await shot("05_td_stage_night_side")
	# Steve at his meeting spot (afternoon): Mike's chapter done, so Steve stands on the lawn
	await hour(16.3)
	var st: Dictionary = host.content.st()
	if not st.has("done"): st["done"] = []
	if "q_mike_pizza" not in st.done: st.done.append("q_mike_pizza")
	host.content.spawn_npcs()
	for i in 60: await process_frame
	var sm: Vector3 = host.content.npcs.steve_eager.global_position if host.content.npcs.has("steve_eager") else host.content.story_meeting("steve_eager")
	print("B36STAGE steve at ", sm)
	var sc := Vector2(sm.x, sm.z) + f * 6.0 - s * 2.5
	place_cam(Vector3(sc.x, sm.y + 1.8, sc.y), sm + Vector3(0, 1.0, 0) - Vector3(f.x, 0, f.y) * 3.0, 55)
	await shot("06_steve_meeting_spot")
	# the concert at dusk, through the show camera, with the track UI
	await hour(19.4)
	p.visible = true
	p.parked = false
	host.save.quests["q_steve_concert"] = {"step": 0, "n": 0}
	hide_ui.call(true)
	host.lifestyle.start_story_concert("q_steve_concert")
	host.lifestyle.begin_story_song()   # not the buttons to try and Steve's count
	for i in 240: await process_frame
	await shot("07_concert_in_progress")
	# LB fires the encore (never the map)
	var ui = host.lifestyle.panel
	ui.energy = 100
	await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	for i in 20: await process_frame
	print("B36STAGE encore map_visible=", host.map.visible, " energy=", ui.energy)
	await shot("07b_concert_lb_encore")
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c != null and c.get_parent() == host.lifestyle: c.visible = false
	host.lifestyle.panel.visible = false
	var set = host.lifestyle.outdoor_stage
	place_cam(set.global_transform * Vector3(4.5, 1.6, 6.5), set.global_transform * Vector3(0, 1.6, 0), 50)
	await shot("08_concert_on_deck_close")
	# leave the show (mission still under way) and try to open the map: refused with a toast
	host.lifestyle.end_story_concert()
	host.lifestyle.close_panel()
	for i in 20: await process_frame
	hide_ui.call(true)
	await hour(16.3)
	host.msg = ""
	await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	for i in 8: await process_frame
	print("B36STAGE map attempt visible=", host.map.visible, " msg=", host.msg)
	await shot("09_map_refused_toast")
	print("B36STAGE STILLS DONE")
	quit()
