extends SceneTree
# Native release-PCK inspection. Always launch with isolated XDG_DATA_HOME / HOME on macOS.
# godot --main-pack /abs/game.pck --script /abs/profile_b66_home.gd -- --out=/abs/scratch
var out := "user://b66-home"
var main: Node
var report := {}
func _initialize(): call_deferred("run")
func frames(count := 12):
	for i in count: await process_frame
func shot(label: String):
	await frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
func mouse(button: int, pressed: bool, at: Vector2):
	var event := InputEventMouseButton.new()
	event.button_index = button; event.pressed = pressed; event.position = at
	Input.parse_input_event(event)
func drag(from: Vector2, to: Vector2, button := MOUSE_BUTTON_LEFT):
	mouse(button, true, from)
	await frames(2)
	var event := InputEventMouseMotion.new()
	event.position = to; event.relative = to - from; event.button_mask = MOUSE_BUTTON_MASK_MIDDLE if button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)
	await frames(2)
	mouse(button, false, to)
	await frames(2)
func run():
	if DisplayServer.get_name() == "headless":
		push_error("profile_b66_home requires a native renderer")
		quit(2); return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	out = ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(out)
	create_timer(240).timeout.connect(func(): quit(3))
	load("res://world/env.gd").save_quality("Low")
	load("res://ui/display_prefs.gd").set_fullscreen(false)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.save = {"free_play": true, "position": [-293.66, 15.0, -1188.22], "owned": [], "bucks": 10000}
	await main.begin(false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	if main.menus.title_ui: main.menus.hide_title()
	root.disable_3d = false
	main.lifestyle.director.set_process(false)
	main.lifestyle.director.queue.clear()
	main.env.set_hour(14.5); main.env.frozen = true
	var home: Node = main.get_node("Home")
	home.grant_key("free_play")
	await main.teleport(home.door_out().origin)
	await home.enter_home(true)
	var player: Node3D = main.me()
	player.set_physics_process(false)
	var camera: Camera3D = player.cam
	camera.global_position = home.room.to_global(Vector3(-2.0, 1.65, 0.0))
	camera.look_at(home.room.to_global(Vector3(-2.25, 1.5, -3.5)))
	camera.make_current()
	home.outside_view.update_view(true)
	await shot("01-live-window")
	home.outside_view.viewport.get_texture().get_image().save_png(out.path_join("02-neighborhood-view.png"))
	report.windows = {"live": home.room.live_windows, "panes": home.room.window_panes.size(), "camera": str(home.outside_view.camera.global_transform), "size": str(home.outside_view.viewport.size), "world_paused": main.get_node("World").process_mode == Node.PROCESS_MODE_DISABLED, "exterior_hidden": not home.exterior.visible}
	home.state().owned.armchair = home.owned_n("armchair") + 1
	home.begin_placement("armchair")
	await frames()
	var initial: Transform3D = home.place_cam.transform
	await shot("03-editor-default")
	var view := root.get_visible_rect().size
	var point := Vector2(view.x * 0.72, view.y * 0.35)
	mouse(MOUSE_BUTTON_WHEEL_UP, true, point)
	mouse(MOUSE_BUTTON_WHEEL_UP, false, point)
	await drag(point, point + Vector2(120, 35))
	await drag(point, point + Vector2(70, 35), MOUSE_BUTTON_MIDDLE)
	await shot("04-editor-inspected")
	report.editor_changed = not initial.is_equal_approx(home.place_cam.transform)
	report.zoomed = home.view_controls.distance < home.view_controls.base_distance
	var editor = home.placing
	report.preview_changed = false
	if editor.preview_controls:
		var before: Transform3D = editor.cam.transform
		await drag(editor.preview_box.get_global_rect().get_center(), editor.preview_box.get_global_rect().get_center() + Vector2(70, 15))
		report.preview_changed = not before.is_equal_approx(editor.cam.transform)
		await shot("05-preview-inspected")
	home.reset_view()
	report.reset = initial.is_equal_approx(home.place_cam.transform)
	home.end_placement()
	await home.leave_home(true)
	report.restored = main.get_node("World").visible and main.get_node("World").process_mode != Node.PROCESS_MODE_DISABLED and home.outside_view == null
	FileAccess.open(out.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("B66_HOME_REPORT ", JSON.stringify(report))
	quit(0 if report.windows.live and report.editor_changed and report.zoomed and report.preview_changed and report.reset and report.restored else 1)
