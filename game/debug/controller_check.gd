extends Node
var root: Window:
	get: return get_tree().root
var main: Node
var checks := 0
var failed := false
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("run")
func require(ok: bool, label: String):
	if not ok:
		failed = true
		push_error("B12_CONTROLLER FAIL " + label)
		get_tree().quit(1)
		return
	checks += 1
	print("B12_CONTROLLER OK ", label)
func frames(n := 3):
	for i in n: await get_tree().process_frame
func press(button: int):
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	await frames()
	e = InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = false
	Input.parse_input_event(e)
	await frames()
func shot(name: String):
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://" + name + ".png")
func run():
	main = get_node("/root/Main")
	var deadline := Time.get_ticks_msec() + 240000
	while main.menus == null or main.menus.title_ui == null:
		if Time.get_ticks_msec() > deadline: require(false, "title timeout"); return
		await get_tree().process_frame
	var controller: Node = root.get_node("ControllerUI")
	controller.pad_active = true
	controller.focus_screen(controller.screen())
	require(root.gui_get_focus_owner() != null, "title has focus")
	main.menus.title_ui.get_node("Menu/NewGame").grab_focus()
	print("B12_CONTROLLER window_focus=", root.has_focus(), " accept_events=", InputMap.action_get_events("ui_accept"))
	await press(JOY_BUTTON_A)
	require(controller.screen().name == "ModeChoice", "A opens New Game choice")
	await press(JOY_BUTTON_B)
	require(controller.screen().name == "Title", "B returns from New Game choice")
	await press(JOY_BUTTON_DPAD_DOWN)
	require(not Input.is_action_pressed("jump"), "menu navigation does not jump")
	main.menus.open_wardrobe()
	await frames()
	require(controller.screen().name == "Wardrobe", "wardrobe is active screen")
	await press(JOY_BUTTON_B)
	require(controller.screen().name != "Wardrobe", "B leaves wardrobe")
	main.save = {"bucks": 0, "owned": [], "found": [], "free_play": true, "time": {"season": "fall", "hour": 12.0, "frozen": true}}
	await main.begin(false)
	require(main.me() != null and not main.begin_pending, "rendered gameplay loaded")
	await press(JOY_BUTTON_START)
	require(get_tree().paused and main.menus.pause_ui != null, "Start opens pause")
	await shot("b11-controller-pause")
	await press(JOY_BUTTON_DPAD_DOWN)
	require(root.gui_get_focus_owner() != null, "pause navigates")
	await press(JOY_BUTTON_B)
	require(not get_tree().paused and main.menus.pause_ui == null, "B resumes")
	await press(JOY_BUTTON_START)
	await press(JOY_BUTTON_START)
	require(not get_tree().paused and main.menus.pause_ui == null, "Start also resumes without reopening")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	require(main.map.visible, "LB opens map")
	require(main.map.panel.visible and root.gui_get_focus_owner() == main.map.search, "map opens search with controller focus")
	var before: float = main.map.zoom
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	require(main.map.zoom > before, "RB zooms map")
	var at: Vector2 = main.map.center()
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_RIGHT_X
	motion.axis_value = 0.8
	Input.parse_input_event(motion)
	await frames(10)
	motion.axis_value = 0.0
	Input.parse_input_event(motion)
	require(main.map.center().distance_to(at) > 0.1, "right stick pans map")
	await shot("b11-controller-map")
	await press(JOY_BUTTON_B)
	require(not main.map.visible and not root.disable_3d, "B closes map and restores 3D")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	for b in main.map.panel.find_children("*", "Button", true, false):
		if b.text == "Call a Bike Taxi": b.grab_focus()
	await press(JOY_BUTTON_A)
	var crowd: Node = get_node("/root/Crowd")
	require(not main.map.visible and is_instance_valid(crowd.pedicab.phone), "map taxi opens a visible phone screen")
	await press(JOY_BUTTON_B)
	require(crowd.pedicab.phone == null, "B closes taxi screen")
	var saved_position: Vector3 = main.me().global_position
	main.me().global_position = main.counter()
	await frames(12)
	require(not main.content.menu.visible and not controller.blocks_gameplay(), "riding past the café keeps control of the bike")
	await press(JOY_BUTTON_X)
	require(main.content.menu.visible, "X opens the café counter")
	await press(JOY_BUTTON_B)
	require(not main.content.menu.visible and not controller.blocks_gameplay(), "B leaves the café counter")
	main.me().global_position = saved_position
	await frames()
	main.lifestyle.show_panel("Controller focus", "Select actions with A, return with B")
	main.lifestyle.button("Close", main.lifestyle.close_panel)
	await frames(12)
	require(controller.screen() == main.lifestyle.panel and root.gui_get_focus_owner() is Button, "lifestyle panel focuses an action")
	await press(JOY_BUTTON_B)
	require(main.lifestyle.panel == null and not main.me().parked, "B leaves lifestyle panel")
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	var photo: Node = root.get_node("Interact").explore.photo
	require(photo.active, "R1 enters photo")
	await press(JOY_BUTTON_B)
	require(not photo.active, "B leaves photo")
	var jump := InputEventJoypadButton.new()
	jump.button_index = JOY_BUTTON_A
	jump.pressed = true
	require(jump.is_action("jump") and not jump.is_action("interact"), "A jumps without bus interaction")
	jump.button_index = JOY_BUTTON_RIGHT_SHOULDER
	require(jump.is_action("photo") and not jump.is_action("jet_down"), "R1 photo does not descend")
	if failed: return
	var result := {"okay": true, "checks": checks, "renderer": RenderingServer.get_current_rendering_method(), "pads": Input.get_connected_joypads(), "input": "injected joypad events", "pck_sha256": FileAccess.get_sha256(OS.get_executable_path().get_basename() + ".pck")}
	var file := FileAccess.open("user://controller_check.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	print("B12_CONTROLLER PASS checks=", checks, " renderer=", RenderingServer.get_current_rendering_method(), " pads=", Input.get_connected_joypads())
	main.save_time()
	if DisplayServer.get_name() == "headless": get_tree().quit()
	else: OS.kill(OS.get_process_id())
