extends SceneTree
# b36 DISTRICT extra stills (the Mac: needs a GPU) plus counts printed for the record:
#   20_knox_meeting_*   Knox's pre scene with the crowd exclusion zone up: no walkers, cyclists or cars in it
#   21_tag_sky_close / 22_tag_sky_10m   a name tag against the sky (the DOF far-blur fix), close and at about 10 m
#   23_ice_on_main      the Ice on Main rink at Main & Broad beside City Hall (moved from the Peace Center plaza)
# Godot --path game -s res://district/tests/render_b36_extra.gd -- --out=/abs/dir
var main: Node
var p: Node3D
var out := "user://b36_extra"

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func secs(t: float):
	var end := Time.get_ticks_msec() + t * 1000.0
	while Time.get_ticks_msec() < end: await process_frame

func settle(t := 3.0):
	await secs(t)
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func shot(name: String, hide_ui := false):
	var hidden := []
	if hide_ui:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				hidden.append(c)
				c.visible = false
	for i in 8: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B36X still ", name)
	for c in hidden: c.visible = true

func cam_at(from: Vector3, at: Vector3, fov := 55.0) -> Camera3D:
	var cam: Camera3D = main.get_node_or_null("b36x_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b36x_cam"
		cam.far = 4000.0
		main.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()
	return cam

func zone_counts(center: Vector2, r: float) -> String:
	var crowd := root.get_node_or_null("Crowd")
	var walkers := 0
	var near := 0
	var cars := 0
	if crowd:
		for a in crowd.agents:
			if a.dead: continue
			var dd: float = (a.xz as Vector2).distance_to(center)
			if dd < r: walkers += 1
			elif dd < r + 120.0: near += 1
		if crowd.traffic:
			for c in crowd.traffic.cars:
				if not c.dead and c.node != null and c.node.visible and (c.xz as Vector2).distance_to(center) < r: cars += 1
	var res := 0
	var dist: Node = get_first_node_in_group("district")
	for id in main.content.npcs:
		var n: Node3D = main.content.npcs[id]
		if dist and id in dist.CREW: continue
		if is_instance_valid(n) and n.visible and Vector2(n.global_position.x, n.global_position.z).distance_to(center) < r: res += 1
	return "walkers/cyclists %d (and %d more within 120 m outside it), cars %d, residents %d" % [walkers, near, cars, res]

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out if out.is_absolute_path() else ProjectSettings.globalize_path(out))
	load("res://world/env.gd").save_quality("High")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	root.disable_3d = false
	await frames(5)
	p = main.me()
	main.env.load_state({"season": "fall", "hour": 16.5, "frozen": true})
	var c = main.content
	var dist: Node = get_first_node_in_group("district")
	main.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
	main.save.story_completed = main.save.done.duplicate()
	main.save.quests = {}
	main.save.free_play = false
	main._ensure_cutscenes()
	main.save.get_or_add("cutscenes_seen", []).erase("pre:q_knox_district")

	# ------------------------------------------------------------------ Knox's meeting
	var start: Vector3 = c.place("story:conference_plan")
	# first with Knox's meeting not due (Tina's chapter unfinished): the plaza as it normally is, walkers and all
	main.save.done.erase("q_tima_daycare")
	main.save.story_completed.erase("q_tima_daycare")
	await main.teleport(start + Vector3(0, 0, 12))
	await settle(25.0)
	var k: Vector2 = dist._knox_spot()
	var kn = c.npcs.get("knox_white")
	var kw0 := Vector3(k.x, (kn.global_position.y if is_instance_valid(kn) else main.ground(k).y), k.y)
	print("B36X before the meeting (not due): ", zone_counts(k, dist.MEETING_R), " zones ", root.get_node("Crowd").exclusion_zones().keys())
	cam_at(kw0 + Vector3(-62, 32, 88), kw0 + Vector3(0, 3, 0), 58.0)
	await secs(1.5)
	await shot("20_knox_area_ordinary", true)
	if main.me() and main.me().cam: main.me().cam.make_current()
	main.save.done.append("q_tima_daycare")
	main.save.story_completed.append("q_tima_daycare")
	await main.teleport(start)
	await secs(2.0)
	print("B36X walk-up: ", zone_counts(k, dist.MEETING_R), " zones ", root.get_node("Crowd").exclusion_zones().keys())
	main.cutscenes.play("pre:q_knox_district", Callable(), true)
	for i in 4:
		await secs(3.0)
		if not main.cutscenes.active(): break
		print("B36X knox pre %d: %s zones %s" % [i, zone_counts(k, dist.MEETING_R), root.get_node("Crowd").exclusion_zones().keys()])
		await shot("20_knox_meeting_%02d" % i)
		if main.cutscenes.view: main.cutscenes.view.finish_typing(); main.cutscenes.view.advanced.emit()
	# a wide look over the meeting (UI hidden) while the scene still runs
	if main.cutscenes.active():
		var kw := Vector3(k.x, (kn.global_position.y if is_instance_valid(kn) else main.ground(k).y), k.y)
		print("B36X knox wide: ", zone_counts(k, dist.MEETING_R))
		cam_at(kw + Vector3(-52, 55, 0), kw + Vector3(0, 2, 0), 62.0)  # b37: along the lawn corridor from the west (the other three sides look onto roofs)
		await secs(1.2)
		await shot("20_knox_meeting_wide", true)
		if main.cutscenes.view: main.cutscenes.view.skipped.emit()
	var tq := Time.get_ticks_msec() + 15000
	while main.cutscenes.active() and Time.get_ticks_msec() < tq: await process_frame
	print("B36X after the scene: cutscene active ", main.cutscenes.active())
	if main.lifestyle and main.lifestyle.panel: main.lifestyle.close_panel()
	main.save.quests = {}

	# ------------------------------------------------------------------ name tags against the sky
	main.env.load_state({"season": "fall", "hour": 14.0, "frozen": true})
	var tag_npc := ""
	for id in ["knox_white", "main_st_mike", "rosa_alvarado"]:
		if c.npcs.has(id) and is_instance_valid(c.npcs[id]): tag_npc = id; break
	if tag_npc == "":
		for id in c.npcs: tag_npc = id; break
	var nn: Node3D = c.npcs[tag_npc]
	print("B36X tags: ", tag_npc)
	var nxz: Vector3 = nn.global_position
	await main.teleport(nxz + Vector3(3, 0, 3))
	await settle(4.0)
	if c.npcs.has(tag_npc) and is_instance_valid(c.npcs[tag_npc]): nn = c.npcs[tag_npc]
	else:
		for id in c.npcs:
			if is_instance_valid(c.npcs[id]) and c.npcs[id].global_position.distance_to(nxz) < 80.0: nn = c.npcs[id]; break
	var tag: Node3D = nn.get_node_or_null("NameTag")
	var tp: Vector3 = tag.global_position if tag else nn.global_position + Vector3(0, 2.2, 0)
	p.visible = false
	for pair in [[2.4, "21_tag_sky_close"], [10.0, "22_tag_sky_10m"]]:
		var d: float = pair[0]
		var from := tp + Vector3(d * 0.7, -d * 0.18 - 0.6, d * 0.7)  # a little below: the sky behind the tag
		cam_at(from, tp + Vector3(0, 0.15, 0), 50.0 if d < 5.0 else 40.0)
		await secs(1.5)
		await shot(str(pair[1]), true)
	p.visible = true

	# ------------------------------------------------------------------ Ice on Main at Main & Broad
	var ev := root.get_node_or_null("Events")
	if ev:
		ev.set_date(2026, 12, 12, 15.0)
		ev.refresh()
		await secs(1.0)
		var rc: Vector2 = ev.xz_of("peace_center", [157.8, -26.1])
		var rg := Vector3(rc.x, main.ground(rc).y, rc.y)
		await main.teleport(rg + Vector3(-30, 0, 30))
		await settle(6.0)
		print("B36X ice rink active ", ev.is_active("ice_on_main"), " at ", rc)
		cam_at(rg + Vector3(-34, 22, 26), rg, 55.0)
		await secs(1.5)
		await shot("23_ice_on_main", true)
		cam_at(rg + Vector3(0, 90, 40), rg, 50.0)
		await secs(1.0)
		await shot("24_ice_on_main_plan", true)
	print("B36X DONE")
	quit(0)
