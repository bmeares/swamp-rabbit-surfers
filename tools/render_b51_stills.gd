extends SceneTree
# b51 stills at the Steam Deck's 1280 x 800 (Large UI, the Deck's LOD floor): the title, Play with Friends, Join a friend,
# then co-op on bikes: 2-way side by side, 2-way stacked, 4-way, Pause > Friends, the map with everyone, and player 2's
# bike close up with and without the split LOD fix. Mac (Metal):
# Godot --path game --rendering-driver metal -s res://../tools/render_b51_stills.gd -- --out=/abs/dir --steam-deck --deck
var main: Node
var out := ""

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func settle(secs: float):
	var w: Node = main.get_node("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	await frames(20)
	while w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	await frames(30)

func shoot(name: String):
	await frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("%s.png" % name))
	print("B51_STILL ", name)

func bikes(coop: Node, p1: Node3D):
	for r in [p1] + coop.riders():
		r.allowed = ["walk", "bike", "ebike", "skates", "scooter", "trishaw"]
		r.mode = "bike"
	var k := 0
	for m in coop.members:
		k += 1
		var r: Node3D = m.rider
		r.global_position = main.ground(Vector2(p1.global_position.x + 3.0 * k, p1.global_position.z - 4.0 - 2.0 * k)) + Vector3.UP * 0.05
		r.rotation.y = p1.rotation.y + 0.3 * k

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	DisplayServer.window_set_size(Vector2i(1280, 800))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(4)
	load("res://ui/ui_size.gd").choose(root, "Large")
	main.menus.show_title()
	await frames(30)
	await shoot("deck_title")
	main.menus.show_friends()
	await frames(10)
	await shoot("deck_friends")
	main.menus._close_slots(main.menus.title_ui.get_node("ModeChoice"), false)
	main.menus.show_join_friend()
	await frames(10)
	await shoot("deck_join")
	main.menus._close_slots(main.menus.title_ui.get_node("ModeChoice"), false)
	main._offline()
	main.menus.hide_title()
	main.get_viewport().disable_3d = false
	main.env.set_hour(16.5)
	main.env.frozen = true
	var p1: Node3D = main.me()
	var at := Vector2(main.lm.unity_park.x + 40.0, main.lm.unity_park.z + 30.0)
	p1.global_position = main.ground(main._travel_open_xz(at)) + Vector3.UP * 0.1
	p1.rotation.y = PI * 0.15
	await settle(25.0)
	var coop: Node = main.local_coop()
	coop.set_shared(false)
	coop.set_stacked_pref(false)
	coop.join(1, 0)
	await frames(10)
	bikes(coop, p1)
	await settle(5.0)
	await shoot("coop2_side")
	# player 2's bike close up: the LOD fix off, then on
	var r2: Node3D = coop.members[0].rider
	for mi: GeometryInstance3D in r2.visual.find_children("*", "GeometryInstance3D", true, false): mi.lod_bias = 1.0
	r2.visual.set_meta("lod_kept", true)
	await frames(10)
	await shoot("coop2_side_lodbias1")
	r2.visual.set_meta("lod_kept", false)
	await frames(80)
	await shoot("coop2_side_lodfix")
	coop.set_stacked_pref(true)
	await frames(20)
	await shoot("coop2_stacked")
	coop.set_stacked_pref(false)
	coop.join(2, 0)
	coop.join(3, 0)
	await frames(10)
	bikes(coop, p1)
	await settle(5.0)
	await frames(80)
	await shoot("coop4")
	main.menus.open_pause()
	await frames(5)
	main.menus.open_friends()
	await frames(10)
	await shoot("coop4_friends")
	main.menus.close_pause()
	await frames(5)
	coop.members[2].rider.global_position += Vector3(900, 0, 600)
	main.map.visible = true
	await frames(20)
	await shoot("coop4_map")
	main.map.visible = false
	print("B51_RENDER DONE")
	quit(0)
