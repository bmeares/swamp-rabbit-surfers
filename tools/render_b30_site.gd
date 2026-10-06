extends SceneTree
# One b30 round, one still: godot --path game --script ../tools/render_b30_site.gd -- QUEST STEP [bonus] [ox oz]
func _initialize(): call_deferred("run")
func run():
	var args := OS.get_cmdline_user_args()
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	root.size = Vector2i(1280, 720)
	host.lifestyle.director.set_process(false)
	host.save.free_play = false
	host.save.quests = {}
	host.econ[1] = host.save
	root.get_node("Events").active = []
	var q: Dictionary = host.content.data.quests[args[0]]
	var bonus: Dictionary = q.district_practice.activities[0] if args.size() > 2 and args[2] == "bonus" else {}
	var index := int(args[1])
	var sp: Dictionary = (q.steps[index] if bonus.is_empty() else bonus).duplicate(true)
	if args.size() > 4: sp.offset = [float(args[3]), float(args[4])]
	if bonus.is_empty(): host.save.quests[q.id] = {"step": index, "n": 0}
	else: host.save.free_play = true
	var p = host.me()
	var anchor: Vector3 = host.world_missions._place(sp.place)
	var target := Vector3(anchor.x + float(sp.get("offset", [0, 0])[0]), anchor.y, anchor.z + float(sp.get("offset", [0, 0])[1]))
	for i in 400:
		p.global_position = target + Vector3.UP
		p.velocity = Vector3.ZERO
		await physics_frame
	host.world_missions.arena.start(q.id, index, not bonus.is_empty(), sp, not bonus.is_empty())
	for i in 60: await process_frame
	var c: Vector3 = host.world_missions.arena.run.center
	for view in [[Vector3(14, 11, 16), "a"], [Vector3(-16, 12, -14), "b"]]:
		var cam := Camera3D.new()
		host.add_child(cam)
		cam.global_position = c + view[0]
		cam.look_at(c + Vector3.UP * 1.5)
		cam.current = true
		for i in 30: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b30-qa/site-%s-%s%s.png" % [q.id, "bonus-" if not bonus.is_empty() else "", view[1]])
		cam.queue_free()
	print("B30_SITE_RENDER done")
	quit()
