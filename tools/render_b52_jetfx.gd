extends SceneTree
# b52 JETFX: stills of the jetpack flames (player/jet_flame.gd) on the real world, day and night, thrust and pilot.
# Mac (Metal): Godot --path game --rendering-driver metal --resolution 1600x900 -s res://../tools/render_b52_jetfx.gd -- --out=/abs/dir
var main: Node
var p: Node3D
var out_dir := "user://b52_jetfx"

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await process_frame
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func shot(name: String):
	for c in root.find_children("*", "CanvasLayer", true, false): c.visible = false
	for c in root.find_children("*", "Control", true, false):
		if not c.get_parent() is Control: c.visible = false
	await frames(12)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("B52J still ", name, " jet_fire=", p.jet_fire, " level=", p.find_children("JetFlame", "", true, false)[0].level)

func look(off_back: float, off_side: float, off_up: float, fov := 50.0):
	var cam: Camera3D = main.get_node_or_null("b52_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b52_cam"
		main.add_child(cam)
	var b: Basis = p.global_basis
	var at: Vector3 = p.global_position + Vector3.UP * 1.0
	cam.fov = fov
	cam.global_position = at + b.z * off_back + b.x * off_side + Vector3.UP * off_up
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func burn(on: bool, secs: float):
	p.set_physics_process(true)
	if on: Input.action_press("jump")
	else: Input.action_release("jump")
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await physics_frame
	p.set_physics_process(false)  # freeze the pose; the flame keeps flickering from the last jet_fire
	await frames(20)

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	load("res://world/env.gd").save_quality("High")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	root.disable_3d = false
	await frames(5)
	p = main.me()
	p.free_play = true
	if not "jetpack" in p.allowed: p.allowed.append("jetpack")
	p.mode = "jetpack"
	main.env.frozen = true
	main.env.set_season("summer")
	for hour in [13.0, 21.5]:
		var tag := "day" if hour < 18.0 else "night"
		main.env.set_hour(hour)
		await settle(4.0)
		await burn(true, 1.2)
		look(3.2, 1.6, 0.4)
		await shot("%s_thrust_back" % tag)
		look(1.6, 3.0, -0.6, 45.0)
		await shot("%s_thrust_side" % tag)
		look(7.0, 3.0, 1.5, 50.0)
		await shot("%s_thrust_wide" % tag)
		await burn(false, 0.35)
		look(3.2, 1.6, 0.4)
		await shot("%s_pilot_back" % tag)
		await burn(false, 4.0)  # landed
		look(3.2, 1.6, 0.4)
		await shot("%s_landed_back" % tag)
	print("B52J done")
	quit(0)
