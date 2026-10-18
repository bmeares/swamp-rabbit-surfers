extends SceneTree
# Real joypad events on a touch-capable map, without booting the 3D city.
var failures := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	print("MAP_TOUCH_CONTROLLER ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func motion(axis: int, value: float):
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	for frame in 4: await process_frame

func run():
	var fixture = load("res://../tools/travel_control_fixture.gd")
	var host = fixture.Main.new()
	host.name = "Main"
	root.add_child(host)
	host.map = load("res://ui/map_screen.gd").new()
	host.add_child(host.map)
	host.map.setup({}, Rect2(-6000, -16000, 12000, 22000), {})
	# Steam Deck reports a touchscreen even though Steam Input supplies a pad.
	host.map._mobile = true
	host.map.focus = Vector2.ZERO
	host.map.visible = true
	root.get_node("ControllerUI").pad_active = false
	for frame in 4: await process_frame
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y]:
		var before: Vector2 = host.map.center()
		await motion(axis, 0.8)
		check(host.map.center().distance_to(before) > 0.1, "stick %d pans on a touchscreen" % axis)
		await motion(axis, 0.0)
	check(host.map.pad_ui.visible, "controller hints appear on a touchscreen")
	var still: Vector2 = host.map.center()
	for frame in 4: await process_frame
	check(host.map.center().is_equal_approx(still), "released sticks stop panning")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(30, 300)
	Input.parse_input_event(touch)
	for frame in 2: await process_frame
	check(not root.get_node("ControllerUI").pad_active, "touch restores touch navigation")
	host.map.hide()
	host.map.layer.free()
	host.free()
	quit(int(failures > 0))
