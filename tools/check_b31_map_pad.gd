extends SceneTree
# b31 Steam Deck map: reticle browse, built-in keyboard search, A select / A travel, B layers.
# godot --headless --path game --script ../tools/check_b31_map_pad.gd [-- --render]
const OUT := "res://../build/b31-qa/"
var failures := 0
var assertions := 0
var host: Node
var render := false

func check(ok: bool, text: String):
	assertions += 1
	print("B31_MAP ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func pad(button: int):
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
	await process_frame

func key(c: String):
	var e := InputEventKey.new()
	e.pressed = true
	e.unicode = c.unicode_at(0)
	e.keycode = KEY_SPACE if c == " " else OS.find_keycode_from_string(c.to_upper())
	Input.parse_input_event(e)
	await process_frame

func shot(name: String):
	if not render: return
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")

func run():
	render = "--render" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.size = Vector2i(1280, 800)
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	var map = host.map
	var cui = root.get_node("ControllerUI")
	if "--trace" in OS.get_cmdline_user_args():
		map.visibility_changed.connect(func(): print("B31_TRACE visible=", map.visible, " ", get_stack()))
	cui.pad_active = true
	map.visible = true
	for i in 10: await process_frame
	check(map.pad_ui.visible and not map.panel.visible, "controller opens a full map with the hint bar, not the side panel")
	var owner: Control = root.gui_get_focus_owner()
	check(owner == null or not map.is_ancestor_of(owner), "no text box grabs focus (the Deck keyboard never had to open)")
	check(map.manages_pad_focus() and cui.screen() == map, "map owns controller focus")
	check(map.hint_text.text.contains("Search addresses") and map.hint_text.text.contains("Find me"), "hint bar names A / Y / X / B")
	await shot("map-browse")

	# Pan with the left stick (move actions), zoom in with RB. LB is the map button: since b36 it closes the map again.
	var c0: Vector2 = map.center()
	Input.action_press("move_right")
	for i in 20: await process_frame
	Input.action_release("move_right")
	await process_frame
	check(map.center().x > c0.x + 1.0, "left stick pans the map")
	var z0: float = map.zoom
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(map.zoom > z0, "RB zooms in")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(not map.visible, "LB, the map button, closes the map again")
	map.visible = true
	for i in 6: await process_frame

	# Y: built-in keyboard search.
	await pad(JOY_BUTTON_Y)
	await process_frame
	check(map._pad_search and map.search_pad.visible, "Y opens search")
	owner = root.gui_get_focus_owner()
	check(owner == map._keys[10], "focus starts on the keyboard")
	await pad(JOY_BUTTON_A)
	check(map.search.text == "q", "A types the focused key")
	await pad(JOY_BUTTON_X)
	check(map.search.text == "", "X deletes")
	for c in "101 n main": await key(c)
	check(map.search.text == "101 n main", "a physical / Steam keyboard types too")
	var first: String = map.pad_results.get_item_text(0) if map.pad_results.item_count > 0 else ""
	check(first.to_lower().contains("101") and first.to_lower().contains("main"), "address results update as you type: " + first)
	await shot("map-search")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(map.pad_results.has_focus(), "RB jumps to the results")
	await pad(JOY_BUTTON_A)
	check(not map._pad_search and map.pending != Vector2.INF, "A on a result drops a pin and returns to the map")
	for i in 40: await process_frame
	check(map.hint_text.text.contains("Fast travel"), "centred pin offers fast travel: " + map.hint_text.text.get_slice("·", 0))
	await shot("map-pin")

	# B layers: clear the pin, then close.
	await pad(JOY_BUTTON_B)
	check(map.visible and map.pending == Vector2.INF, "B clears the pin first")
	await pad(JOY_BUTTON_Y)
	await pad(JOY_BUTTON_B)
	check(map.visible and not map._pad_search, "B leaves search back to the map")

	# Right after opening nothing is named yet: the first A shows what the next one picks. Then A selects, A again travels.
	var travelled := []
	map.travel.connect(func(xz): travelled.append(xz))
	await pad(JOY_BUTTON_A)
	check(map.pending == Vector2.INF and not map._first_look, "the first A after opening only names what is under the reticle")
	for i in 3:   # a label for several places zooms in first
		await pad(JOY_BUTTON_A)
		if map.pending != Vector2.INF: break
		for j in 40: await process_frame
	check(map.pending != Vector2.INF, "A drops a pin under the reticle")
	for i in 30: await process_frame
	await pad(JOY_BUTTON_A)
	check(travelled.size() == 1, "second A fast-travels")
	for i in 5: await process_frame
	if map.visible:
		await pad(JOY_BUTTON_B)
		await pad(JOY_BUTTON_B)
	check(not map.visible, "B closes the map when nothing is pinned")

	# Mouse users keep the side panel.
	cui.pad_active = false
	map.visible = true
	for i in 6: await process_frame
	check(map.panel.visible and not map.pad_ui.visible, "mouse / keyboard map keeps the side panel")
	map.visible = false
	print("B31_MAP %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", assertions, failures])
	quit(1 if failures else 0)
