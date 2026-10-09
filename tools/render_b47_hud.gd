extends SceneTree
# b47: the HUD as the player sees it on a route: the clock (top right), the route on the minimap, the guidance chevrons
# on the right-hand sidewalk on foot and in the lane on a bike, and the sprint rings. Real window (HUD drawn).
# Godot --path game --rendering-driver metal -s res://../tools/render_b47_hud.gd -- /abs/out
var host: Node
var out := "/tmp/srs_b47_hud"
func _initialize(): call_deferred("run")
func frames(n: int):
	for i in n: await process_frame
func shot(name: String):
	await frames(3)
	root.get_viewport().get_texture().get_image().save_jpg(out + "/" + name + ".jpg", 0.85)
	print("HUD shot ", name)
func run():
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 900)
	host = load("res://main.tscn").instantiate(); root.add_child(host); await process_frame
	host._offline(); await process_frame; host.menus.hide_title()
	get_root().get_viewport().disable_3d = false
	host.env.set_hour(13.0)
	var p = host.me()
	host.save.quests = {"q_mike_pizza": {"step": 1, "n": 0.0}}
	host.econ[1] = host.save
	var w = host.get_node("World")
	# S Main St just north of Court Square, facing south toward the river
	var at := Vector2(126.0, -420.0)
	p.global_position = host.ground(at) + Vector3.UP * 0.2
	p.mode = "walk"
	p.rotation.y = atan2(-(107.5 - 126.0), -(-350.0 + 420.0))
	var hud: Node = null
	for c in host.get_children():
		if c.get_script() == host.HUD: hud = c
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 40000 and w.has_method("stream_pending") and w.stream_pending() > 0: await process_frame
	await frames(240)
	print("HUD target ", host.lifestyle.guide.target, " route ", host.lifestyle.guide.road.path.size(), " arrows ", host.lifestyle.guide.arrows.size(), " clock ", hud.clock_l.text if hud else "?")
	await shot("walk_route")
	p.stamina = 0.55
	if hud: hud._stam_show = 0.0
	await shot("walk_rings")
	p.mode = "bike"
	await frames(150)
	await shot("bike_route")
	host.queue_free(); await frames(5)
	quit()
