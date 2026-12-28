extends "res://../tools/check_decor_room.gd"
## tools/run_check.sh --fps check_decor_controls [-- --touch]
## Real input and live resizes, sharing the cottage and save from the room check.

func open_drawer():
	home.hints.say([["cycle_mode", "Decorate"]])
	await frames()
	await press(home.hints._row.get_child(0))
	await frames(6)
	editor = home.placing
	check(is_instance_valid(editor), "Decorate opens from the in-room sign")

func check_drawer(label: String):
	fits(label)
	var row: Control = editor.list.get_child(editor.sel)
	var visible: Rect2 = editor.scroll.get_global_rect()
	print("DECOR ", label, " drawer ", visible.size / editor.dp, " dp, row ", row.size.y / editor.dp, " dp")
	check(is_equal_approx(editor.dp, editor.SCROLL.dp(root)), label + " uses the current touch scale")
	check(root.gui_get_focus_owner() == row and visible.grow(1.).encloses(row.get_global_rect()), label + " shows the entire focused row")

func swipe_up(scroller: Control):
	var rect := scroller.get_global_rect()
	for i in 5:
		var e: InputEvent
		if i == 0 or i == 4:
			e = InputEventScreenTouch.new()
			e.pressed = i == 0
		else: e = InputEventScreenDrag.new()
		e.index = 0
		e.position = root.get_final_transform() * (rect.get_center() + Vector2.DOWN * rect.size.y * (.4 - .26 * mini(i, 3)))
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)
	await frames(24)

func rotate_catalog():
	root.size = Vector2i(390,844)
	await frames(6)
	var item: String = editor._card().id
	await press(editor.bar.get_child(-2))
	await frames(6)
	var panel: Control = host.lifestyle.panel
	var row: Control = panel.page_focus()
	for shape in [Vector2i(390,844), Vector2i(844,390), Vector2i(1024,768), Vector2i(650,650), Vector2i(390,844)]:
		root.size = shape
		await frames(8)
		var view := root.get_visible_rect().grow(1.)
		var label := "Catalog " + str(shape)
		check(view.encloses(panel.get_global_rect()) and view.encloses(panel.try_b.get_global_rect()) and view.encloses(panel.place_b.get_global_rect()) and panel.detail_scroll.size.y >= 72. * panel.dp, label + " keeps the preview and checkout in reach")
		check(panel.bucks_l.is_visible_in_tree() or panel.price_l.text.contains("bucks"), label + " keeps the wallet balance visible while shopping")
		check(not panel.hint_l.text.contains("up return to decorating"), label + " keeps a clean Shop hint")
		check(panel.sel == item and root.gui_get_focus_owner() == row and panel.scroll.get_global_rect().grow(1.).encloses(row.get_global_rect()), label + " keeps the same shop selection in view")
		if shape.x > shape.y: await shot("catalog-%d" % shape.x)
	root.size = Vector2i(844, 390)
	panel.tab = "Rating"
	panel.sel = ""
	panel.refresh()
	await frames(6)
	check(not panel.body.vertical and panel.hint_l.text.contains("rating"), "landscape Rating uses two columns and a rating hint")
	panel.tab = "Shop"
	panel.sel = item
	panel.refresh()
	await frames(6)
	await press(panel.close)
	await frames(6)
	editor = home.placing
	check(editor._card().id == item and editor.mode == editor.BROWSE, "Back returns from the rotated catalog to the same shelf")

func check_catalog_paint(panel: Control, label: String):
	var row: Control = panel.page_focus()
	var key := "floor:" + str(home.state().floor) if home.decor_shelf == panel.EDITOR.FLOORS else "wall:" + str(home.state().wall)
	check(row.get_meta("catalog_row") == key and panel.scroll.get_global_rect().grow(1.).encloses(row.get_global_rect()), label + " shows the applied swatch")

func touch_paint():
	root.size = Vector2i(844,390)
	await frames(6)
	await press(editor.sections.get_child(3))
	await press(editor.list.get_child(1))
	await press(editor.bar.get_child(0))
	await press(editor.bar.get_child(-2))
	await frames(8)
	var panel: Control = host.lifestyle.panel
	check_catalog_paint(panel, "Colors in landscape")
	check(panel.hint_l.text.contains("wall paint") and panel.room_actions.get_theme_constant("separation") > 0, "Colors tab has wall-paint guidance and spaced action buttons")
	check(root.gui_get_focus_owner() == panel.page_focus(), "opening Colors focuses the current wall")
	check(not panel.room_status.visible, "opening Colors starts without an undo receipt")
	for forward in [false, true]:
		await press(panel.room_actions.get_child(2 if forward else 1))
		await frames(5)
		check_catalog_paint(panel, "Redo" if forward else "Undo")
		check(panel.room_status.visible and panel.room_status.text.contains("Redid" if forward else "Undid"), "Colors " + ("Redo" if forward else "Undo") + " shows receipt text")
		if not forward:
			var walls_heading: Control = panel.list.get_child(0)
			check(panel.scroll.get_global_rect().grow(1.).encloses(walls_heading.get_global_rect()), "Colors Undo to first wall keeps the Walls heading visible")
	await shot("colors-844")
	await press(panel.close)
	await frames(5)
	editor = home.placing
	check(editor._card().applied, "returning from the touch catalog keeps the restored finish")

func rotate_trial():
	Input.emulate_mouse_from_touch = true
	root.size = Vector2i(390, 844)
	sizes.apply(root, "Standard")
	await frames(6)
	await open_drawer()
	await press(editor.sections.get_child(2))
	await frames()
	var last: Control = editor.list.get_child(-1)
	for i in 3:
		await swipe_up(editor.scroll)
		if editor.scroll.get_global_rect().grow(1.).encloses(last.get_global_rect()): break
	check(editor.scroll.scroll_vertical > 0 and editor.scroll.get_global_rect().grow(1.).encloses(last.get_global_rect()), "swiping reveals the last shop row")
	await press(last)
	check(editor.mode == editor.HOLD and home.trying and editor.sel == editor.cards.size() - 1, "tapping a lower row starts a trial")
	if editor.mode != editor.HOLD: return
	await press(editor.bar.get_child(1))
	await click(project(Vector2i(10, 7)))
	var sample: Dictionary = home.candidate()
	check(sample.rot == 1 and home.cursor.c == Vector2i(10, 7) and editor._aim_locked, "Turn and a tap pin a rotated paid sample")
	var key: String = editor._card().key
	var wallet: int = home.st().bucks
	var poses := [Vector2i(390,844), Vector2i(844,390), Vector2i(390,844), Vector2i(1280,800), Vector2i(1024,768), Vector2i(650,650)]
	for i in poses.size():
		root.size = poses[i]
		await frames(10)
		var label := str(poses[i])
		check_drawer(label)
		check(editor.wallet.is_visible_in_tree() or editor._bar_wallet.is_visible_in_tree(), label + " keeps the wallet balance visible")
		check(home.placing == editor and editor.mode == editor.HOLD and editor._card().key == key and home.candidate() == sample and home.st().bucks == wallet, label + " preserves the same trial, turn, tile and wallet")
		await shot("trial-%d-%d" % [i, root.size.x])
	await press(editor.bar.get_child(-1))
	check(editor.mode == editor.BROWSE and home.held.is_empty() and home.st().bucks == wallet, "Cancel works after rotation without charging")
	await rotate_catalog()
	await touch_paint()
	await press(editor.bar.get_child(-1))
	for shape in [Vector2i(1280,800), Vector2i(1024,768), Vector2i(800,600)]:
		root.size = shape
		await frames(6)
		await open_drawer()
		check_drawer("Open " + str(shape))
		await shot("open-%d" % shape.x)
		await press(editor.list.get_child(0))
		check(home.trying and editor.mode == editor.HOLD, "the first row accepts a tap on " + str(shape))
		if editor.mode == editor.HOLD: await press(editor.bar.get_child(-1))
		await press(editor.bar.get_child(-1))

func rebind():
	var prefs := load("res://ui/a11y_prefs.gd")
	for pair in [["cycle_mode", JOY_BUTTON_X], ["use", JOY_BUTTON_Y], ["map", JOY_BUTTON_START], ["photo", JOY_BUTTON_BACK]]:
		var button := InputEventJoypadButton.new()
		button.button_index = pair[1]
		prefs.bind(pair[0], button)
	for pair in [["cycle_mode", KEY_DELETE], ["use", KEY_R], ["map", KEY_K], ["photo", KEY_U]]:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = pair[1]
		prefs.bind(pair[0], key_event)
	home.begin_placement()
	editor = home.placing
	await frames(6)
	await press(editor.sections.get_child(1))
	var rug: Dictionary = home.hovered().duplicate()
	await pad(JOY_BUTTON_A)
	check(rug.get("id") == "rag_rug" and home.held_from == rug and editor.legend_text().contains("Y Turn"), "A picks up the rug and shows Y Turn")
	await pad(JOY_BUTTON_Y)
	check(home.held_from == rug and home.rot == 1 and home.rec_by_uid(rug.uid) == rug, "Y turns the rug even when Use is Y")
	await shot("rug-turned")
	await pad(JOY_BUTTON_B)
	check(home.held.is_empty() and home.rec_by_uid(rug.uid) == rug, "B cancels the move without changing the rug")
	if not home.placing or home.rec_by_uid(rug.uid).is_empty(): return
	await pad(JOY_BUTTON_A)
	await pad(JOY_BUTTON_X)
	check(home.rec_by_uid(rug.uid).is_empty() and home.stored_n(rug.id) == 1, "X puts away even when Wheels is X")
	await pad(JOY_BUTTON_BACK)
	check(home.rec_by_uid(rug.uid) == rug, "View undoes one edit")
	await pad(JOY_BUTTON_LEFT_STICK)
	check(home.rec_by_uid(rug.uid).is_empty(), "L3 redoes one edit")
	await key(KEY_U)
	check(home.rec_by_uid(rug.uid) == rug and not Input.is_action_pressed("photo"), "U undoes the edit")
	await key(KEY_I)
	check(home.rec_by_uid(rug.uid).is_empty(), "I redoes it")
	await key(KEY_Z, true)
	check(home.rec_by_uid(rug.uid) == rug, "Ctrl+Z restores the same piece")
	await key(KEY_Y, true)
	check(home.rec_by_uid(rug.uid).is_empty(), "Ctrl+Y redoes the edit")
	await key(KEY_U)
	await pad(JOY_BUTTON_START)
	await frames()
	check(home.placing == null and host.lifestyle.panel.back_to_decorating and not paused, "Start opens the full catalog")
	await pad(JOY_BUTTON_B)
	await frames()
	editor = home.placing
	check(editor != null and not paused and not home.decor_history.future.is_empty(), "B returns with history intact")
	if not editor: return
	await press(editor.sections.get_child(1))
	await key(KEY_DELETE)
	check(editor.cat == editor.PLACED and home.rec_by_uid(rug.uid) == rug, "Delete in the drawer cannot switch tabs or store a piece")
	await key(KEY_ENTER)
	await key(KEY_G)
	check(home.held_from == rug and home.stored_n(rug.id) == 0, "Find space never puts away a room piece")
	await key(KEY_R)
	check(home.held_from == rug and home.rot == 1 and editor.legend_text().contains("R Turn"), "Enter picks up and R turns the same room piece")
	await key(KEY_ESCAPE)
	check(home.placing == editor and home.held.is_empty() and home.rec_by_uid(rug.uid) == rug, "Esc cancels just the move")
	await key(KEY_ENTER)
	await key(KEY_DELETE)
	check(home.rec_by_uid(rug.uid).is_empty(), "Delete puts away the held room piece")
	await key(KEY_U)
	await key(KEY_K)
	check(home.placing == null and host.lifestyle.panel.back_to_decorating, "K opens the full catalog")
	await key(KEY_ESCAPE)
	check(home.placing != null and not paused, "Esc returns from the full catalog")
	await key(KEY_ESCAPE)
	check(home.placing == null and host.lifestyle.panel == null and not paused, "Esc closes the editor")

func mouse_and_paint():
	await open_drawer()
	await press(editor.sections.get_child(1))
	await key(KEY_TAB)
	var rug: Dictionary = home.hovered().duplicate()
	var away: Control = editor.bar.get_child(2)
	var start := project(Vector2i(4, 6))
	var end := away.get_global_rect().get_center()
	for i in 20: await move_mouse(start.lerp(end, i / 19.))
	check(editor.mode == editor.ARRANGE and home.hovered() == rug and editor._card().uid == rug.uid, "crossing furniture and bare floor leaves the chosen rug selected")
	check(editor.status_l.text.contains("Pick up, turn, or put away"), "Move things explains available piece actions")
	await shot("put-away")
	await press(away)
	check(home.rec_by_uid(rug.uid).is_empty() and home.stored_n(rug.id) == 1, "the mouse puts away exactly the selected piece")
	await press(editor.undo_b)
	await press(editor.sections.get_child(3))
	var state: Dictionary = home.state()
	var original := [state.wall, state.floor]
	await press(editor.bar.get_child(0))
	var painted := [state.wall, state.floor]
	check(original != painted, "Apply changes the palette")
	for forward in [false, true]:
		await press(editor.bar.get_child(-2))
		await frames(4)
		var panel: Control = host.lifestyle.panel
		check(not panel.room_status.visible, "Colors tab clears receipt before history step")
		await press(panel.room_actions.get_child(2 if forward else 1))
		check(panel.room_status.visible and panel.room_status.text.contains("Redid" if forward else "Undid"), "Colors " + ("Redo" if forward else "Undo") + " displays receipt text")
		await press(panel.close)
		await frames(5)
		editor = home.placing
		var expected := painted if forward else original
		var action := "Redo" if forward else "Undo"
		check([state.wall, state.floor] == expected and editor._card().applied and root.gui_get_focus_owner() == editor.list.get_child(editor.sel), "catalog " + action + " returns to the applied swatch")
		var wall := Color(home._pal("walls", state.wall).color)
		var floor_color := Color(home._pal("floors", state.floor).color).lightened(.15)
		check(home.room.wall_mat.albedo_color == wall and home.room.floor_mat.albedo_color == floor_color and not editor.status_l.text.contains("Preview"), "catalog " + action + " shows both restored finishes")
		await shot("paint-" + action.to_lower())
	await key(KEY_K)
	await pad(JOY_BUTTON_BACK)
	check([state.wall, state.floor] == original, "View undoes paint on the catalog Colors page")
	check(host.lifestyle.panel.room_status.visible and host.lifestyle.panel.room_status.text.contains("Undid"), "View shows Undid receipt on catalog Colors page")
	check_catalog_paint(host.lifestyle.panel, "View")
	await pad(JOY_BUTTON_LEFT_STICK)
	check([state.wall, state.floor] == painted, "L3 redoes paint on the catalog Colors page")
	check(host.lifestyle.panel.room_status.visible and host.lifestyle.panel.room_status.text.contains("Redid"), "L3 shows Redid receipt on catalog Colors page")
	check_catalog_paint(host.lifestyle.panel, "L3")
	await key(KEY_Z, true)
	await press(host.lifestyle.panel.room_actions.get_child(0))
	await frames(4)
	editor = home.placing
	check([state.wall, state.floor] == original and editor._card().applied, "Try colors returns to the restored finish after Ctrl+Z")

func run():
	await setup()
	if touch:
		await rotate_trial()
	else:
		root.size = Vector2i(1920,1080)
		sizes.apply(root, "Standard")
		await frames()
		await rebind()
		load("res://ui/a11y_prefs.gd").reset_bindings()
		if home.placing: home.end_placement()
		host.lifestyle.close_panel()
		await frames()
		await mouse_and_paint()
	if home.placing: home.end_placement()
	host.lifestyle.close_panel()
	home.inside = false
	host.queue_free()
	await frames()
	print("DECOR ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
