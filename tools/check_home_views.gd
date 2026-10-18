extends SceneTree
var failures := 0
func check(ok: bool, label: String):
	print("HOME_VIEW ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func button(index: int, pressed: bool, point: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = point
	return event
func run():
	var rig = load("res://home/inspect_camera.gd").new()
	var room := Node3D.new()
	room.position = Vector3(0, 5000, 0)
	root.add_child(room)
	var camera := Camera3D.new()
	room.add_child(camera)
	rig.setup(camera, Vector3.ZERO, Vector3(0, 7, 9), true)
	var original := camera.transform
	rig.input(button(MOUSE_BUTTON_LEFT, true, Vector2(200, 200)), 800)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(320, 230)
	rig.input(motion, 800)
	rig.input(button(MOUSE_BUTTON_LEFT, false, motion.position), 800)
	check(not rig.tapped and not camera.transform.is_equal_approx(original), "mouse drag orbits without placing a piece")
	var distance: float = rig.distance
	rig.input(button(MOUSE_BUTTON_WHEEL_UP, true, Vector2(300, 200)), 800)
	check(rig.distance < distance, "wheel zooms in")
	rig.input(button(MOUSE_BUTTON_MIDDLE, true, Vector2(300, 200)), 800)
	motion.position = Vector2(400, 250)
	rig.input(motion, 800)
	rig.input(button(MOUSE_BUTTON_MIDDLE, false, motion.position), 800)
	check(rig.target.length() > 0.1 and rig.target.y == 0.0, "middle drag pans on the room's floor plane")
	for i in 100: rig.zoom(-1.0); rig.pan(Vector2(5000, 5000), 800)
	check(is_equal_approx(rig.distance, rig.min_distance) and rig.target.x >= -5 and rig.target.x <= 5 and absf(rig.target.z) <= 4, "zoom and pan stay within useful bounds")
	rig.reset()
	check(camera.transform.is_equal_approx(original), "reset restores the original camera pose")
	rig.input(button(MOUSE_BUTTON_LEFT, true, Vector2(200, 200)), 800)
	rig.input(button(MOUSE_BUTTON_LEFT, false, Vector2(200, 200)), 800)
	check(rig.tapped, "short click retains the placement action")
	for pair in [[0, Vector2(100, 100)], [1, Vector2(200, 100)]]:
		var touch := InputEventScreenTouch.new()
		touch.index = pair[0]; touch.position = pair[1]; touch.pressed = true
		rig.input(touch, 800)
	var drag := InputEventScreenDrag.new()
	drag.index = 1; drag.position = Vector2(280, 125)
	rig.input(drag, 800)
	check(rig.distance < rig.base_distance and rig.target.length() > 0.01, "two-finger drag pinches and pans")
	var release := InputEventScreenTouch.new()
	release.index = 1; release.position = drag.position; release.pressed = false
	rig.input(release, 800)
	check(not rig.tapped, "pinch release never places furniture")
	var outside = load("res://home/outside_view.gd").new()
	outside.room = room
	outside.lot = Transform3D(Basis(Vector3.UP, 0.7), Vector3(-294, 12, -1188))
	var indoor := Transform3D(Basis(Vector3.UP, 0.3), Vector3(2, 5001.6, 1))
	var mapped: Transform3D = outside.mapped_pose(indoor)
	check(mapped.origin.distance_to(outside.lot * Vector3(2, 1.6, 1)) < 0.001 and mapped.basis.is_equal_approx(outside.lot.basis * indoor.basis), "window camera maps indoor pose to the actual lot with matching direction and parallax")
	var actual_room: Node3D = load("res://home/room.gd").new()
	room.add_child(actual_room)
	var texture := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8))
	actual_room.set_window_view(texture)
	check(actual_room.window_panes.size() == 5 and actual_room.window_panes.all(func(pane): return pane.material_override.get_shader_parameter("neighborhood") == texture), "all five cottage panes use the shared actual-world texture")
	check(load("res://home/home.gd").can_instantiate() and load("res://home/placement.gd").can_instantiate() and load("res://home/catalog_panel.gd").can_instantiate() and load("res://../tools/profile_b66_home.gd").can_instantiate(), "home lifecycle, room editor, model inspector and native inspection fixture compile")
	outside.free()
	room.free()
	print("HOME_VIEW failures: ", failures)
	quit(1 if failures else 0)
