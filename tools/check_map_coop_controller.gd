extends SceneTree
# Real map and co-op input dispatch, without booting the 3D city.
var failures := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	print("MAP_COOP_CONTROLLER ", "PASS " if ok else "FAIL ", label)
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
	host.coop = load("res://coop/coop.gd").new()
	host.coop.main = host
	host.add_child(host.coop)
	host.coop.set_process(false)
	host.coop.set_physics_process(false)
	host.map = load("res://ui/map_screen.gd").new()
	host.add_child(host.map)
	host.map.setup({}, Rect2(-6000, -16000, 12000, 22000), {})
	# Steam Deck reports a touchscreen even though Steam Input supplies a pad.
	host.map._mobile = true
	host.map.focus = Vector2.ZERO
	host.map.visibility_changed.connect(host._map_shown)
	host.map.visible = true
	root.get_node("ControllerUI").pad_active = false
	# The first axis arrives on the opening frame, before the map applies its layout.
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y]:
		var before: Vector2 = host.map.center()
		await motion(axis, 0.8)
		check(host.map.center().distance_to(before) > 0.1, "stick %d pans on a touchscreen" % axis)
		await motion(axis, 0.0)
	print("MAP_COOP_STATE screen=",root.get_node("ControllerUI").screen()," axes=",host.map._pad_axes," host_device=",Engine.get_meta("coop_host_device",-1))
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
