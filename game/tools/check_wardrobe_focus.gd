extends SceneTree
# b48: headless check of pad focus on the Wardrobe (Deck report: the cursor vanished pressing Down onto the ‹ › arrows).
# Opens the Wardrobe (pause and new-game variants) at a few window sizes, walks each tab with ui_down / ui_up / ui_left /
# ui_right the way ControllerUI does (focus_screen before every event) and asserts after every step that a visible
# control inside the Wardrobe owns focus, that every choice is reached, and that A chooses it.
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://tools/check_wardrobe_focus.gd
var WARDROBE: GDScript  # loaded at run time: the autoloads it names exist only once the tree is up
var fails := 0

func _initialize():
	_run.call_deferred()

func _ok(cond: bool, what: String):
	if not cond:
		fails += 1
		print("WARDROBE_FOCUS FAIL ", what)

func _frames(n := 2):
	for i in n: await process_frame

func _press(action: String):
	var ctl: Node = root.get_node("ControllerUI")
	var wd: Node = root.get_node_or_null("Wardrobe")
	if wd: ctl.focus_screen(wd)
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	root.push_input(e)
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	root.push_input(r)
	await _frames(2)

func _owner_ok(wd: Control, what: String) -> Control:
	var o := root.gui_get_focus_owner()
	_ok(o != null, "%s: nothing has focus" % what)
	if o == null: return null
	_ok(o.is_visible_in_tree(), "%s: focus on a hidden control %s" % [what, o.get_path()])
	_ok(wd.is_ancestor_of(o), "%s: focus left the Wardrobe (%s)" % [what, o.get_path()])
	return o

func _walk(size: Vector2i, k: float, new_game: bool):
	root.size = size
	root.content_scale_factor = k  # 1.2 = the Deck's "Large" UI size
	await _frames(2)
	var wd: Control = WARDROBE.new(Node.new(), {}, {"new_game": new_game})
	root.add_child(wd)
	await _frames(2)
	root.get_node("ControllerUI").readable(wd)  # the Deck font floor, as ControllerUI applies it to every screen
	await _frames(3)
	var where := "%dx%d x%.1f %s" % [size.x, size.y, k, "new" if new_game else "pause"]
	_owner_ok(wd, where + " open")
	for tab in 3:
		await _tab(wd, tab, "%s tab %d" % [where, tab])
	# Randomize (a full refresh) keeps focus
	(wd.footer.get_node("Randomize") as Control).grab_focus()
	await _press("ui_accept")
	_owner_ok(wd, where + " after Randomize")
	wd.queue_free()
	await _frames(2)

func _tab(wd: Control, tab: int, tag: String):
	var ctl: Node = root.get_node("ControllerUI")
	if tab > 0: ctl.cycle_tab(wd, 1)  # the shoulder button
	await _frames(3)
	_ok(wd.page == tab, tag + ": the shoulder button opens it")
	if tab == 2:
		wd.set_value("glasses", "halfrim")  # with a pair on there are colors to choose
		ctl.cycle_tab(wd, -1)
		ctl.cycle_tab(wd, 1)
		_ok(root.gui_get_focus_owner() == wd.glasses_cards.halfrim, tag + ": the cursor starts on the pair she wears")
	await _frames(2)
	if size_is_deck(): _ok(wd.rows_box.size.y <= wd.scroll.size.y + 1.5, "%s: fits without scrolling (%s of %s)" % [tag, wd.rows_box.size.y, wd.scroll.size.y])
	# every control reachable from the first focus, pressing each direction from each one (a breadth-first walk)
	var seen := {}
	var todo: Array = [root.gui_get_focus_owner()]
	while not todo.is_empty():
		var at: Control = todo.pop_front()
		if at == null or seen.has(at): continue
		seen[at] = true
		for a in ["ui_down", "ui_up", "ui_left", "ui_right"]:
			at.grab_focus()
			await _frames(1)
			await _press(a)
			var o := _owner_ok(wd, "%s %s from %s" % [tag, a, wd.get_path_to(at)])
			if OS.get_environment("WF_TRACE") != "": print("  ", wd.get_path_to(at), " ", a, " -> ", wd.get_path_to(o) if o else "NONE")
			if o and not seen.has(o): todo.append(o)
	var rows: Array = wd.rows.values().filter(func(r): return r.box.visible)
	for r in rows:
		for b: Control in r.buttons: _ok(seen.has(b), "%s: %s not reachable with the d-pad" % [tag, wd.get_path_to(b)])
	for b in wd.footer.get_children() + wd.tab_buttons: _ok(seen.has(b), "%s: %s not reachable" % [tag, b.name])
	# Left / Right go along a row of cards or swatches and between the arrows
	for r in rows:
		var grid := (r.buttons[0] as Control).get_parent() as GridContainer
		for i in r.buttons.size() - 1:
			if grid and (i + 1) % grid.columns == 0: continue
			r.buttons[i].grab_focus()
			await _frames(1)
			await _press("ui_right")
			_ok(root.gui_get_focus_owner() == r.buttons[i + 1], "%s: Right from %s" % [tag, wd.get_path_to(r.buttons[i])])
			await _press("ui_left")
			_ok(root.gui_get_focus_owner() == r.buttons[i], "%s: Left back to %s" % [tag, wd.get_path_to(r.buttons[i])])
	# A chooses and keeps focus
	var key: String = ["outfit", "hair", "glasses"][tab]
	var nxt: Control = wd.rows[key].buttons[1]
	nxt.grab_focus()
	await _frames(1)
	var before: String = wd.look[key]
	await _press("ui_accept")
	_ok(wd.look[key] != before, "%s: A changes the %s" % [tag, key])
	_ok(root.gui_get_focus_owner() == nxt, "%s: focus stays after A" % tag)

func size_is_deck() -> bool:
	return root.size == Vector2i(1280, 800)

func _run():
	await _frames(3)
	WARDROBE = load("res://ui/wardrobe.gd")
	for c in [[Vector2i(1280, 800), 1.0], [Vector2i(1280, 800), 1.2], [Vector2i(1280, 800), 1.32], [Vector2i(1280, 720), 1.0], [Vector2i(800, 1280), 1.15], [Vector2i(1920, 1080), 1.0]]:
		for ng in [false, true]:
			await _walk(c[0], c[1], ng)
	print("WARDROBE_FOCUS %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
