extends SceneTree
## tools/run_check.sh --fps --timeout=600 check_decor_journey -- --cam
## Play from the porch through the real game input stack. Optional --render
## --out=/absolute/path saves stills. --furnished uses the shared furnished save.
## --coop adds a second pad and replaces P1. --rebind swaps Wheels and Use.
## --touch enters through the on-screen shortcut. Add --rotate to open
## the drawer in portrait and turn the phone while trying a shop piece.
var main: Node
var home: Node
var rider: CharacterBody3D
var fails := 0
var out := ""
var touch := "--touch" in OS.get_cmdline_user_args()
var rotate_phone := touch and "--rotate" in OS.get_cmdline_user_args()
var coop := "--coop" in OS.get_cmdline_user_args()
var rebind := "--rebind" in OS.get_cmdline_user_args()
var host_pad := 0

func _initialize(): run.call_deferred()

func frames(n := 4):
	for i in n: await process_frame

func check(ok: bool, label: String):
	print("DECOR ", "PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func tap(button: int, device := -1):
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = host_pad if device < 0 else device
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func guest_sticks(value: float):
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_RIGHT]:
		var e := InputEventJoypadMotion.new()
		e.device = 1
		e.axis = axis
		e.axis_value = value
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap_key(code: Key):
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func touch_button(button: Control):
	var pos := root.get_final_transform() * button.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = pos
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func shot(label: String):
	if out.is_empty(): return
	await frames(4)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label + ".png")) == OK, "capture " + label)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out=") and "--render" in OS.get_cmdline_user_args():
			out = arg.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(out)
	# Enter on a spring afternoon so the holiday present leaves the door prompt free.
	load("res://events/christmas/calendar.gd").pretend = "2026-04-05"
	root.size = Vector2i(844, 390) if touch else Vector2i(1280, 800)
	if touch: Input.emulate_mouse_from_touch = true
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://decor-journey.json"
	root.add_child(main)
	current_scene = main
	await frames()
	load("res://ui/ui_size.gd").apply(root, "Standard" if touch else "Large")
	main.save.free_play = true
	main.save.new_slot = true
	main.save.position = [-293.66, 24., -1188.22]
	main.save.calendar_month = 4
	main.save.time = {"hour":15., "season":"spring", "day":0}
	await main.begin(false)
	await frames(20)
	rider = main.me()
	if not rider.cam:
		rider.cam = Camera3D.new()
		rider.cam.top_level = true
		rider.add_child(rider.cam)
		rider.cam.make_current()
	home = main.get_node("Home")
	home.grant_key("free_play")
	main.env.frozen = true
	main.env.set_hour(15.)
	await main.teleport(home.door_out().origin, true)
	rider.global_transform = home.door_out()
	rider.mode = "walk"
	await frames(12)
	check(home.at_door(rider), "at the door")
	await tap(JOY_BUTTON_X)
	var early := "--arriving" in OS.get_cmdline_user_args()
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if home.inside and (not home._busy or (early and home._arriving and home._fade.color.a < .60)): break
		await process_frame
	if early: check(home._busy and home._arriving, "press Decorate while the room is fading in")
	elif touch: await frames(20)
	check(home.inside, "X opens the cottage door")
	if not home.inside: return await finish()
	if not out.is_empty(): main.env.set_render_resolution("Native")
	if "--furnished" in OS.get_cmdline_user_args():
		var plan = load("res://../tools/check_decor_room.gd").RoomPlan.new()
		var problems: Array = plan.furnish(home)
		check(problems.is_empty(), "furnished room " + str(problems))
	if coop:
		var guest: Node = main.coop.join(1, 0).rider
		await frames(20)
		check(guest.indoors and guest.house_view == home.view, "a guest joins in the cottage")
	if rebind:
		var prefs := load("res://ui/a11y_prefs.gd")
		for pair in [["cycle_mode", JOY_BUTTON_X], ["use", JOY_BUTTON_Y]]:
			var event := InputEventJoypadButton.new()
			event.button_index = pair[1]
			prefs.bind(pair[0], event)
	await shot("01-indoors")
	if rotate_phone:
		root.size = Vector2i(390, 844)
		await frames(10)
	if touch:
		await touch_button(home.hints._row.get_child(0))
	else: await tap(JOY_BUTTON_X if rebind else JOY_BUTTON_Y)
	await frames(26)
	check(home.placing != null and rider.parked, "Decorate opens with walking paused")
	if home.placing == null: return await finish()
	await shot("02-decorate")
	var editor: Control = home.placing
	if rotate_phone:
		await touch_button(editor.sections.get_child(2))
	else:
		# Navigate from any existing storage or starter unlock.
		for i in 4:
			if editor.cat.begins_with("Shop/"): break
			await tap(JOY_BUTTON_X)
	check(editor.cat.begins_with("Shop/"), "the shop is reachable")
	var before: int = home.state().placed.size()
	if rotate_phone: await touch_button(editor.list.get_child(editor.sel))
	else: await tap(JOY_BUTTON_A)
	check(editor.mode == editor.HOLD and home.state().placed.size() == before, "selecting a piece previews it without placing it")
	if editor.mode != editor.HOLD: return await finish()
	if rotate_phone:
		var trial: Dictionary = home.candidate()
		var key: String = editor._card().key
		root.size = Vector2i(844, 390)
		await frames(10)
		var row: Control = editor.list.get_child(editor.sel)
		check(home.placing == editor and home.candidate() == trial and editor._card().key == key, "rotation keeps the trial and selected piece")
		check(root.gui_get_focus_owner() == row and editor.scroll.get_global_rect().grow(1.).encloses(row.get_global_rect()), "the focused row is visible after rotation")
		await shot("02b-rotated")
	if coop:
		var sample: Dictionary = home.candidate()
		check(main.coop._solo_stage() and home.place_cam.current, "the host owns the preview camera")
		var actions := {"move": JOY_BUTTON_DPAD_LEFT, "turn": JOY_BUTTON_Y, "place": JOY_BUTTON_A, "cancel": JOY_BUTTON_B, "interrupt": JOY_BUTTON_START}
		for action in actions:
			await tap(actions[action], 1)
			check(home.placing == editor and home.candidate() == sample and home.state().placed.size() == before, "a guest cannot " + action + " the host's preview")
			if not home.placing or home.held.is_empty(): return await finish()
		var view: Transform3D = home.place_cam.transform
		main.coop._joy_connection_changed(host_pad, false)
		check(main.coop.host_device() < 0 and home.placing == editor, "the trial survives a P1 disconnect")
		guest_sticks(1.)
		# The shared menu actions can be down independently of event handling.
		Input.action_press("ui_right")
		await frames(32)
		Input.action_release("ui_right")
		guest_sticks(0.)
		check(home.candidate() == sample and home.place_cam.transform.is_equal_approx(view), "the missing host's cursor and camera ignore held guest input")
		for action in actions:
			await tap(actions[action], 1)
			check(home.placing == editor and home.candidate() == sample and home.state().placed.size() == before and main.coop.host_device() < 0 and not paused, "a guest cannot " + action + " while P1 is disconnected")
			if not home.placing or home.held.is_empty(): return await finish()
		host_pad = 2
		await tap(JOY_BUTTON_START)
		check(main.coop.host_device() == host_pad and home.placing == editor and home.candidate() == sample and not paused, "replacement Start claims P1 without interrupting the trial")
		if not home.placing or home.held.is_empty(): return await finish()
		await tap(JOY_BUTTON_B, 1)
		check(home.placing == editor and home.candidate() == sample, "P2 stays a guest after P1 reconnects")
		if not home.placing or home.held.is_empty(): return await finish()
	var turn: int = home.rot
	await tap(JOY_BUTTON_Y)
	check(home.rot == (turn + 1) % 4, "the host can turn the preview with Y")
	var at: Dictionary = home.candidate()
	await tap(JOY_BUTTON_X)
	check(home.candidate() != at and home.status().ok, "X offers another open spot")
	await shot("03-try")
	await tap(JOY_BUTTON_A)
	check(home.state().placed.size() == before + 1, "A places it in Free Play")
	await tap(JOY_BUTTON_BACK)
	check(home.state().placed.size() == before and not main.map.visible, "View undoes without opening the map")
	await tap(JOY_BUTTON_LEFT_STICK)
	check(home.state().placed.size() == before + 1, "L3 redoes the placement")
	await tap(JOY_BUTTON_X)
	check(editor.cat == editor.PAIRS, "X reaches color pairs")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await shot("04-palette")
	await tap(JOY_BUTTON_A)
	var wall: String = home.state().wall
	var colors: String = editor.PAIRS
	await tap(JOY_BUTTON_START)
	await frames()
	check(home.placing == null and is_instance_valid(main.lifestyle.panel) and main.lifestyle.panel.name == "CottageCatalog" and not paused, "Start visits the catalog")
	await shot("05-catalog")
	if coop:
		var catalog: Control = main.lifestyle.panel
		await tap(JOY_BUTTON_B, 1)
		check(main.lifestyle.panel == catalog and home.placing == null, "a guest cannot dismiss the host's catalog visit")
		if main.lifestyle.panel != catalog: return await finish()
		main.coop._joy_connection_changed(host_pad, false)
		var focus := root.gui_get_focus_owner()
		for button in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_BACK, JOY_BUTTON_B, JOY_BUTTON_START]:
			await tap(button, 1)
		check(main.coop.host_device() < 0 and main.lifestyle.panel == catalog and root.gui_get_focus_owner() == focus and home.state().wall == wall and not paused, "a guest cannot navigate, paint, undo or close the private catalog while P1 is disconnected")
		if main.lifestyle.panel != catalog: return await finish()
		host_pad = 0
		await tap(JOY_BUTTON_START)
		check(main.coop.host_device() == host_pad and main.lifestyle.panel == catalog and not paused, "reconnecting P1 with Start keeps the catalog open")
	await tap(JOY_BUTTON_B)
	await frames(24)
	check(home.placing != null and home.placing.cat == colors and home.state().wall == wall and not home.decor_history.past.is_empty(), "B returns to color pairs with history intact")
	if touch and home.placing: await touch_button(home.placing.bar.get_child(-1))
	else: await tap(JOY_BUTTON_B)
	await frames(30)
	check(home.placing == null and main.lifestyle.panel == null and not rider.parked and not paused, "Done restores walking without opening pause")
	await shot("06-done")
	await tap_key(KEY_TAB)
	check(home.placing != null and rider.parked, "Tab opens Decorate from the same doorway")
	if home.placing:
		await tap_key(KEY_ESCAPE)
		await frames(8)
		check(not home.placing and not rider.parked and not paused and main.menus.pause_ui == null, "Escape releases the rider without opening pause")
	await finish()

func finish():
	if rebind: load("res://ui/a11y_prefs.gd").reset_bindings()
	if home.inside: await home.leave_home(true)
	if coop: main.coop.leave_all()
	await frames()
	check(not home.inside and not rider.indoors, "leaving restores the outdoor rider")
	main.queue_free()
	await frames(6)
	print("DECOR failures=", fails)
	quit(1 if fails else 0)
