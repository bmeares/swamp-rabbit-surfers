extends SceneTree
# Real Godot pad events and GUI routing; no world boot, physical pad required,
# or save writes. Always run with isolated XDG and Dummy audio.
var fixture: Script
var main: Node3D
var coop: Node3D
var checks := 0
var failures := 0
var accepted := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("COUCH84 ", "PASS " if ok else "FAIL ", label)
func event(device: int, button: int, down := true):
	var input := InputEventJoypadButton.new()
	input.device = device; input.button_index = button; input.pressed = down
	Input.parse_input_event(input)
func axis(device: int, value: float):
	var input := InputEventJoypadMotion.new()
	input.device = device; input.axis = JOY_AXIS_LEFT_Y; input.axis_value = value
	Input.parse_input_event(input)
func tap(device: int, button: int):
	event(device, button); await process_frame
	event(device, button, false); await process_frame
func reset():
	if is_instance_valid(coop):
		coop.leave_all()
		coop.free()
	for name in ["coop_host_device", "coop_pads"]:
		if Engine.has_meta(name): Engine.remove_meta(name)
	if has_meta("coop_pending"): remove_meta("coop_pending")
	for action in InputMap.get_actions(): Input.action_release(action)
	coop = fixture.Coop.new(); coop.main = main; main.coop = coop; main.add_child(coop)
func setup_three():
	reset()
	await tap(3, JOY_BUTTON_START)
	await tap(0, JOY_BUTTON_START)
	await tap(6, JOY_BUTTON_START)
func run():
	fixture = load("res://../tools/b84_couch_fixture.gd")
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("ControllerUI").set_process(false)
	main = fixture.Main.new(); main.name = "Main"; root.add_child(main); main.add_child(main.menus)
	reset()
	var panel := VBoxContainer.new(); panel.name = "PartyGames"; panel.add_to_group("coop_join_panel"); root.add_child(panel)
	var first := Button.new(); first.text = "First"; panel.add_child(first)
	var second := Button.new(); second.text = "Second"; panel.add_child(second)
	first.pressed.connect(func(): accepted += 1); second.pressed.connect(func(): accepted += 1)
	await process_frame; first.grab_focus()
	axis(4, 0.2); await process_frame
	check(coop.host_device() == -1, "idle pad noise cannot reserve P1")
	axis(4, 0.0)
	await tap(3, JOY_BUTTON_A)
	check(coop.host_device() == 3 and coop.members.is_empty(), "first intentional nonzero controller owns P1 with no keyboard ghost guest")
	check(accepted == 1 and not Input.is_action_pressed("jump"), "first pad activates a real GUI button without a gameplay jump")
	await tap(0, JOY_BUTTON_START)
	check(coop.members.size() == 1 and coop.members[0].device == 0 and coop.members[0].index == 2, "second controller Start pairs P2 once, including device zero")
	check(not is_instance_valid(coop.guest_wardrobe), "Party pairing keeps its shared crew-card flow")
	first.grab_focus(); await tap(0, JOY_BUTTON_DPAD_DOWN); await tap(0, JOY_BUTTON_A)
	check(root.gui_get_focus_owner() == second and accepted == 2, "P2 navigates and activates actual shared GUI controls")
	check(not Input.is_action_pressed("p2_jump") and not Input.is_action_pressed("p2_move_back"), "menu movement and acceptance cannot leak to the guest's gameplay actions")
	panel.remove_from_group("coop_join_panel"); panel.hide()
	event(0, JOY_BUTTON_A); await process_frame
	check(Input.is_action_pressed("p2_jump") and not Input.is_action_pressed("jump"), "guest gameplay press belongs only to its prefixed action")
	event(0, JOY_BUTTON_A, false)
	axis(3, -1.0); await process_frame
	check(Input.is_action_pressed("move_forward") and not Input.is_action_pressed("p2_move_forward"), "host stick belongs only to the host action")
	axis(3, 0.0)
	await tap(0, JOY_BUTTON_START)
	check(main.menus.pauses == 1, "an existing guest opens shared pause instead of creating another seat")
	await setup_three()
	check(coop.members.size() == 2, "three actual controllers produce exactly three local seats")
	var p2: Dictionary = coop.members[0]; var p3: Dictionary = coop.members[1]
	Input.joy_connection_changed.emit(0, false); Input.joy_connection_changed.emit(6, false)
	await tap(6, JOY_BUTTON_START)
	check(not p3.get("disconnected", false) and p3.device == 6 and p2.get("disconnected", false) and p2.device == 0, "same-device reconnect restores its own seat when multiple guests disconnected")
	await setup_three()
	p2 = coop.members[0]
	Input.joy_connection_changed.emit(0, false); Input.joy_connection_changed.emit(3, false)
	await tap(3, JOY_BUTTON_START)
	check(coop.host_device() == 3 and p2.get("disconnected", false) and p2.device == 0, "returning host cannot be reassigned to a disconnected guest seat")
	await setup_three()
	p2 = coop.members[0]
	var original_look: Dictionary = p2.appearance.duplicate(true)
	Input.joy_connection_changed.emit(0, false)
	await tap(11, JOY_BUTTON_START)
	check(p2.device == 11 and not p2.get("disconnected", false) and p2.appearance == original_look and p2.index == 2, "new OS device ID preserves the guest seat and exact costume")
	var pending: Array = get_meta("coop_pending", [])
	check(pending.any(func(row): return int(row.device) == 11) and not pending.any(func(row): return int(row.device) == 0), "title/loading handoff tracks the replacement ID rather than the disconnected pad")
	coop.restore_pending()
	check(coop.members.size() == 2 and coop.members[0] == p2 and not has_meta("coop_pending"), "restoring the queued title crew cannot create a duplicate old-device seat")
	var wardrobe: Control = fixture.Wardrobe.new(); wardrobe.pad_device = 11; coop.add_child(wardrobe)
	coop.guest_wardrobe = wardrobe; coop._wardrobe_index = 2
	Input.joy_connection_changed.emit(11, false)
	await tap(12, JOY_BUTTON_START)
	check(wardrobe.pad_device == 12 and p2.device == 12, "an open guest wardrobe follows its owner's replacement controller")
	coop.guest_wardrobe = null; coop._wardrobe_index = -1; wardrobe.free()
	await setup_three()
	event(0, JOY_BUTTON_A); await process_frame
	coop.leave(2)
	var replacement: Dictionary = coop.join(10, 0)
	check(not replacement.is_empty() and replacement.index == 2 and not Input.is_action_pressed("p2_jump"), "leaving while holding a button cannot leave it pressed in a reused seat")
	event(0, JOY_BUTTON_A, false)
	await tap(10, JOY_BUTTON_X)
	check(not Input.is_action_pressed("use"), "a reused guest seat cannot operate P1 equipment")
	await setup_three()
	p2 = coop.members[0]
	Input.joy_connection_changed.emit(0, false); Input.joy_connection_changed.emit(3, false)
	await tap(0, JOY_BUTTON_START)
	check(coop.host_device() == -1 and not p2.get("disconnected", false) and p2.device == 0, "a known guest can restore its own seat while P1 is still disconnected")
	axis(15, -1.0); await process_frame
	check(coop.host_device() == 15 and Input.is_action_pressed("move_forward") and not Input.is_action_pressed("p2_move_forward"), "an unfamiliar replacement claims missing P1 and immediately drives only its action")
	axis(15, 0.0)
	reset(); await tap(3, JOY_BUTTON_START)
	for device: int in [0, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16]: await tap(device, JOY_BUTTON_START)
	check(coop.members.size() == 11 and coop.members.map(func(member): return member.index) == range(2,13), "twelve controller Start events fill exactly P1 through P12")
	for index in 11:
		var device: int = coop.members[index].device
		event(device, JOY_BUTTON_X); await process_frame
		var owner := -1; var readers := 0
		for seat in range(2, 13):
			if Input.is_action_pressed("p%d_use" % seat): owner = seat; readers += 1
		check(owner == index + 2 and readers == 1 and not Input.is_action_pressed("use"), "twelve-seat device %d controls only P%d" % [device, index + 2])
		event(device, JOY_BUTTON_X, false); await process_frame
	await tap(22, JOY_BUTTON_START)
	check(coop.members.size() == 11 and not coop.members.any(func(member): return member.device == 22), "an extra controller cannot claim an occupied seat at capacity")
	var sixth: Dictionary = coop.members[4]
	Input.joy_connection_changed.emit(10, false)
	await tap(10, JOY_BUTTON_START)
	check(coop.members.size() == 11 and sixth.index == 6 and not sixth.get("disconnected", false), "P6 reconnect remains available while all twelve seats are reserved")
	await setup_three()
	var accessibility: Script = load("res://ui/a11y_prefs.gd")
	var mouse := InputEventMouseButton.new(); mouse.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("use", mouse)
	var rebound := InputEventJoypadButton.new(); rebound.button_index = JOY_BUTTON_Y
	accessibility.bind("use", rebound)
	event(0, JOY_BUTTON_Y); await process_frame
	check(Input.is_action_pressed("p2_use") and not Input.is_action_pressed("use") and not Input.is_action_pressed("p3_use"), "live pad rebind immediately updates P2 without a one-frame host ownership leak")
	event(0, JOY_BUTTON_Y, false); await process_frame
	event(0, JOY_BUTTON_X); await process_frame
	check(not Input.is_action_pressed("p2_use"), "live rebind removes the old guest pad button")
	event(0, JOY_BUTTON_X, false); await process_frame
	event(3, JOY_BUTTON_Y); await process_frame
	check(Input.is_action_pressed("use") and not Input.is_action_pressed("p2_use") and not Input.is_action_pressed("p3_use"), "the rebound host action still belongs only to the actual nonzero P1 pad")
	event(3, JOY_BUTTON_Y, false); await process_frame
	event(0, JOY_BUTTON_Y); await process_frame
	var keyboard := InputEventKey.new(); keyboard.physical_keycode = KEY_U
	accessibility.bind("use", keyboard)
	check(not Input.is_action_pressed("use") and not Input.is_action_pressed("p2_use"), "applying another live binding clears held state from the replaced maps")
	event(0, JOY_BUTTON_Y, false); await process_frame
	keyboard.pressed = true; Input.parse_input_event(keyboard); await process_frame
	check(Input.is_action_pressed("use") and not Input.is_action_pressed("p2_use") and not Input.is_action_pressed("p3_use"), "keyboard rebinding remains P1-owned and does not create guest keyboard aliases")
	keyboard.pressed = false; Input.parse_input_event(keyboard); await process_frame
	mouse.pressed = true; Input.parse_input_event(mouse); await process_frame
	check(Input.is_action_pressed("use") and not Input.is_action_pressed("p2_use"), "live pad/key rebinding preserves the host's existing mouse binding")
	mouse.pressed = false; Input.parse_input_event(mouse); await process_frame
	Input.joy_connection_changed.emit(0, false)
	rebound.button_index = JOY_BUTTON_A
	accessibility.bind("use", rebound)
	event(0, JOY_BUTTON_A); await process_frame
	check(not Input.is_action_pressed("p2_use") and not Input.is_action_pressed("use"), "a disconnected guest retains the sentinel binding after a live rebind")
	event(0, JOY_BUTTON_A, false); await process_frame
	event(6, JOY_BUTTON_A); await process_frame
	check(Input.is_action_pressed("p3_use") and not Input.is_action_pressed("p2_use") and not Input.is_action_pressed("use"), "a connected guest immediately receives the new binding while another guest waits")
	event(6, JOY_BUTTON_A, false); await process_frame
	await tap(0, JOY_BUTTON_START)
	event(0, JOY_BUTTON_A); await process_frame
	check(Input.is_action_pressed("p2_use") and not Input.is_action_pressed("use") and not Input.is_action_pressed("p3_use"), "reconnected guest receives the latest custom pad binding on its own device")
	event(0, JOY_BUTTON_A, false); await process_frame
	accessibility.reset_bindings()
	event(0, JOY_BUTTON_X); await process_frame
	check(Input.is_action_pressed("p2_use") and not Input.is_action_pressed("use"), "reset controls immediately restores defaults for the same owned guest device")
	event(0, JOY_BUTTON_X, false); await process_frame
	coop.leave_all(); coop.free(); main.coop = null
	check(not InputMap.has_action("p2_jump") and not InputMap.has_action("p3_jump") and not Engine.has_meta("coop_pads"), "leaving all cleans copied actions and shared pad reservations")
	main.free(); panel.free()
	if Engine.has_meta("coop_host_device"): Engine.remove_meta("coop_host_device")
	if has_meta("coop_pending"): remove_meta("coop_pending")
	await process_frame
	print("COUCH84_RESULT checks=", checks, " failures=", failures)
	quit(failures)
