extends SceneTree
# b48: headless check of pad focus on the Wardrobe (Deck report: the cursor vanished pressing Down onto the ‹ › arrows).
# Opens the Wardrobe (pause and new-game variants) at a few window sizes, walks it with ui_down / ui_up / ui_left /
# ui_right the way ControllerUI does (focus_screen before every event) and asserts after every step that a visible
# control inside the Wardrobe owns focus, that every stepper arrow is reached, and that A on an arrow steps the value.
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
	var tag := "%dx%d x%.1f %s (%s)" % [size.x, size.y, k, "new" if new_game else "pause", wd.arrangement]
	_owner_ok(wd, tag + " open")
	var arrows: Array = []
	for key in ["hair", "face", "outfit"]: arrows.append_array(wd.rows[key].buttons)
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
	for b in arrows: _ok(seen.has(b), "%s: %s not reachable with the d-pad" % [tag, wd.get_path_to(b)])
	for b in wd.footer.get_children(): _ok(seen.has(b), "%s: footer %s not reachable" % [tag, b.name])
	# Down / Up move exactly one picker row (the same column in the two-column layout), Left / Right stay in the row:
	# the Deck bug was Down from a swatch skipping a ‹ › row and Right from ‹ jumping a row up.
	var boxes: Array = wd.rows_box.get_children()
	var cols: int = wd.rows_box.columns
	for i in boxes.size():
		var key := _key_of(wd, boxes[i])
		var btns: Array = wd.rows[key].buttons
		for b in btns:
			for a in ["ui_down", "ui_up"]:
				var j: int = i + (cols if a == "ui_down" else -cols)
				(b as Control).grab_focus()
				await _frames(1)
				await _press(a)
				var o := root.gui_get_focus_owner()
				if j >= 0 and j < boxes.size():
					_ok(o != null and boxes[j].is_ancestor_of(o), "%s: %s from %s/%s lands on %s, not the %s row" % [tag, a, key, b.name, wd.get_path_to(o) if o else "nothing", _key_of(wd, boxes[j])])
				elif a == "ui_down":
					_ok(o != null and wd.footer.is_ancestor_of(o), "%s: Down from the last row %s/%s lands on %s, not the footer" % [tag, key, b.name, wd.get_path_to(o) if o else "nothing"])
		if btns.size() == 2 and btns[0].name == "Prev":
			btns[0].grab_focus()
			await _frames(1)
			await _press("ui_right")
			_ok(root.gui_get_focus_owner() == btns[1], "%s: Right from %s ‹ reaches ›" % [tag, key])
			await _press("ui_left")
			_ok(root.gui_get_focus_owner() == btns[0], "%s: Left from %s › reaches ‹" % [tag, key])
	# A on an arrow steps the value and keeps focus on it
	var nxt: Control = wd.rows.outfit.buttons[1]
	nxt.grab_focus()
	await _frames(1)
	var before: String = wd.look.outfit
	await _press("ui_accept")
	_ok(wd.look.outfit != before, "%s: A on Outfit › steps the outfit" % tag)
	_ok(root.gui_get_focus_owner() == nxt, "%s: focus stays on Outfit › after A" % tag)
	# Randomize (a full refresh) keeps focus
	(wd.footer.get_node("Randomize") as Control).grab_focus()
	await _press("ui_accept")
	_owner_ok(wd, tag + " after Randomize")
	wd.queue_free()
	await _frames(2)

func _key_of(wd: Control, box: Node) -> String:
	for k in wd.rows:
		if wd.rows[k].get("box") == box: return k
	return ""

func _run():
	await _frames(3)
	WARDROBE = load("res://ui/wardrobe.gd")
	for c in [[Vector2i(1280, 800), 1.2], [Vector2i(1280, 800), 1.32], [Vector2i(1280, 720), 1.0], [Vector2i(800, 1280), 1.15], [Vector2i(1920, 1080), 1.0]]:
		for ng in [false, true]:
			await _walk(c[0], c[1], ng)
	print("WARDROBE_FOCUS %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
