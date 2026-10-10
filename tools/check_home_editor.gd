extends SceneTree
# b48 HOME editor (home/placement.gd): drives the decorating editor only with input actions (ui_up / down / left / right,
# ui_accept, ui_cancel, the shoulder actions yaw_left / yaw_right, and cycle_mode / use for Y / X) and asserts that a
# visible drawer row holds focus after every press, that a piece can be placed, turned, moved and put away, that the
# colors work from the drawer, that B steps back one level and finally closes cleanly, and that the save keeps its shape.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_home_editor.gd
# Stills (a GPU: the Mac): add `-- --render --out=/abs/dir`.
var main: Node
var home: Node
var ed: Control
var fails := 0
var passes := 0
var focus_bad := 0
var render := false
var out_dir := "user://home_editor"

func check(ok: bool, label: String):
	print("HOMEED ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await process_frame

func focus_ok() -> bool:
	if not is_instance_valid(ed) or home.placing != ed: return true
	var o: Control = root.gui_get_focus_owner()
	return o != null and o.is_visible_in_tree() and ed.list.is_ancestor_of(o) and root.get_visible_rect().intersects(o.get_global_rect())

func act(action: String, hold := 2):
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	e.strength = 1.0
	Input.parse_input_event(e)
	await frames(hold)
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	Input.parse_input_event(r)
	await frames(3)
	if not focus_ok():
		focus_bad += 1
		print("HOMEED focus lost after ", action, " mode=", ed.mode if is_instance_valid(ed) else -1, " owner=", root.gui_get_focus_owner())

func shot(name: String):
	if not render: return
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("HOMEED still ", name)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	root.size = Vector2i(1280, 800)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	root.disable_3d = false
	await frames(5)
	main.env.frozen = true
	main.env.set_hour(15.0)
	home = get_first_node_in_group("home")
	if not home:
		check(false, "the Home node exists")
		return _finish()
	main.save.erase("home")
	main.save.free_play = false
	main.save.bucks = 20000
	main.econ[1] = main.save
	home.grant_key("mike")
	for id in ["armchair", "floor_lamp", "falls_print", "fern"]: home.buy(id)
	await home.enter_home(true)
	await frames(10)
	check(home.inside, "inside the cottage")
	var life = main.lifestyle
	var prompts = load("res://ui/input_prompts.gd")
	prompts.last_device = "pad"
	var cui = root.get_node("ControllerUI")
	cui.pad_active = true

	# ---------------------------------------------------------------- open: the drawer, focus, legend, fit
	home.begin_placement()
	await frames(8)
	ed = home.placing
	check(is_instance_valid(ed) and life.panel == ed and cui.screen() == ed, "Decorate opens the editor as the ControllerUI screen")
	check(ed.mode == ed.BROWSE and focus_ok(), "it opens on the storage drawer with a row focused")
	var lt: String = ed.legend_text()
	check(lt.contains("A ") and lt.contains("LB RB") and lt.contains("Y ") and lt.contains("B Done") and ed.hint.text.contains("D-pad"), "the legend shows the pad's glyphs: " + lt)
	for res in [Vector2i(1280, 800), Vector2i(1152, 720)]:
		root.size = res
		await frames(6)
		ed._layout()
		await frames(3)
		var view: Rect2 = root.get_visible_rect()
		var inside: bool = view.encloses(ed.side.get_global_rect()) and view.encloses(ed.foot.get_global_rect())
		for b in ed.bar.get_children(): inside = inside and ed.foot.get_global_rect().encloses(b.get_global_rect())
		check(inside and not ed.side.get_global_rect().intersects(ed.foot.get_global_rect()), "drawer and legend fit %dx%d" % [res.x, res.y])
		var row: Control = ed.list.get_child(0)
		if res.x == 1280: check(row.size.y * root.get_final_transform().x.x >= 54.0, "rows are big pad targets (%.0f px)" % (row.size.y * root.get_final_transform().x.x))
	root.size = Vector2i(1280, 800)
	await frames(4)
	await shot("01_browse")

	# ---------------------------------------------------------------- LB / RB categories, D-pad browse
	var c0: String = ed.cat
	await act("yaw_right")
	check(ed.cat != c0, "RB switches the category (%s -> %s)" % [c0, ed.cat])
	await act("yaw_left")
	check(ed.cat == c0, "LB switches back")
	var map_open: bool = main.map.visible
	check(not map_open, "LB didn't open the map")
	for i in ed.cats.size():
		if ed.cat == "Furniture": break
		await act("yaw_right")
	check(ed.cat == "Furniture", "found the Furniture drawer")
	for i in 12:
		if ed.cards[ed.sel].id == "armchair": break
		await act("ui_down")
	check(ed.cards[ed.sel].id == "armchair" and root.gui_get_focus_owner() == ed.list.get_child(ed.sel), "D-pad down browses to the armchair (focus follows)")

	# ---------------------------------------------------------------- place (A), turn (Y) while held
	var before_n: int = home.placed_n("armchair")
	await act("ui_accept")
	check(ed.mode == ed.HOLD and str(home.held.get("id", "")) == "armchair", "A takes the armchair into the room")
	await shot("02_hold")
	await act("cycle_mode")
	check(home.rot == 1, "Y turns the held piece")
	var placed := false
	for step in ["ui_down", "ui_down", "ui_left", "ui_left", "ui_left", "ui_down", "ui_right", "ui_up"]:
		await act(step)
		await act("ui_accept")
		if home.placed_n("armchair") > before_n:
			placed = true
			break
	check(placed, "D-pad moves it and A puts it down")
	var rec: Dictionary = {}
	for r in home.state().placed: if r.id == "armchair" and int(r.rot) == 1: rec = r
	check(not rec.is_empty(), "it was placed turned (rot 1)")
	check(ed.mode == ed.BROWSE and focus_ok(), "with no more armchairs, back to the drawer; a row keeps focus")

	# ---------------------------------------------------------------- move (D-pad right into the room, A pick up, A put down)
	await act("ui_right")
	check(ed.mode == ed.ARRANGE, "D-pad right goes into the room")
	check(str(home.hovered().get("id", "")) == "armchair", "the cursor is on the armchair just placed")
	var uid := int(rec.uid)
	var x0 := int(rec.x)
	var z0 := int(rec.z)
	await act("ui_accept")
	check(ed.mode == ed.HOLD and int(home.held.get("uid", -1)) == uid, "A picks the placed armchair up")
	var moved := false
	for step in ["ui_right", "ui_right", "ui_right", "ui_up", "ui_up", "ui_right"]:
		await act(step)
		await act("ui_accept")
		var now: Dictionary = home.rec_by_uid(uid)
		if not now.is_empty() and (int(now.x) != x0 or int(now.z) != z0):
			moved = true
			break
	check(moved, "and puts it down somewhere else")
	check(ed.mode == ed.ARRANGE, "after a move, still in the room")

	# ---------------------------------------------------------------- turn (Y) a placed piece, B while holding puts it back
	var rot0 := int(home.rec_by_uid(uid).rot)
	await act("cycle_mode")
	var rot1 := int(home.rec_by_uid(uid).rot)
	check(rot1 != rot0 or ed.status_l.text.contains("room"), "Y turns the placed armchair (%d -> %d)" % [rot0, rot1])
	await act("ui_accept")
	var held_pos: Dictionary = home.held.duplicate()
	await act("ui_left")
	await act("ui_cancel")
	check(ed.mode == ed.ARRANGE and home.held.is_empty() and not home.rec_by_uid(uid).is_empty(), "B while moving puts it back where it was")
	check(int(home.hovered().get("uid", -1)) == uid, "and the cursor goes back onto it")
	await shot("03_arrange")

	# ---------------------------------------------------------------- put away (X)
	var stored0: int = home.stored_n("armchair")
	await act("use")
	check(home.rec_by_uid(uid).is_empty() and home.stored_n("armchair") == stored0 + 1, "X puts the armchair away into storage")
	await act("ui_cancel")
	check(ed.mode == ed.BROWSE and focus_ok(), "B goes back to the drawer")
	var listed := false
	for cd in ed.cards: listed = listed or cd.id == "armchair"
	check(ed.cat == "Furniture" and listed, "the armchair is back in the Furniture drawer")

	# ---------------------------------------------------------------- colors from the drawer
	for i in ed.cats.size() + 1:
		if ed.cat == ed.WALLS: break
		await act("yaw_left")
	check(ed.cat == ed.WALLS, "LB reaches Wall paint")
	var wall0 := str(home.state().wall)
	await act("ui_down")
	await act("ui_down")
	await act("ui_accept")
	check(str(home.state().wall) != wall0 and focus_ok(), "A paints the walls (%s -> %s), focus kept" % [wall0, home.state().wall])
	await shot("04_paint")

	# ---------------------------------------------------------------- B closes cleanly
	await act("ui_cancel")
	check(home.placing == null and life.panel == null, "B in the drawer closes the editor")
	await frames(4)
	check(main.menus.pause_ui == null and not cui.blocks_gameplay(), "and doesn't open the pause menu or leave a screen up")
	check(not main.me().parked, "the rider can walk again")
	check(focus_bad == 0, "focus was on a visible drawer row after every press (%d misses)" % focus_bad)

	# ---------------------------------------------------------------- the Catalog's "Place it now" opens holding the piece
	home.begin_placement("falls_print")
	await frames(6)
	ed = home.placing
	check(is_instance_valid(ed) and ed.mode == ed.HOLD and ed.cat == str(home.items.falls_print.cat) and str(home.held.get("id", "")) == "falls_print" and focus_ok(), "begin_placement(id) opens holding it, its drawer focused")
	await act("ui_cancel")
	check(ed.mode == ed.BROWSE and home.held.is_empty() and home.stored_n("falls_print") == 1, "B puts it back into storage")
	await act("ui_cancel")
	check(home.placing == null, "B again closes")

	# ---------------------------------------------------------------- save shape
	var keys_ok := true
	for r in home.state().placed:
		var ks: Array = r.keys()
		ks.sort()
		keys_ok = keys_ok and ks == ["id", "on", "rot", "u", "uid", "wall", "x", "z"]
	var back = JSON.parse_string(JSON.stringify(main.save))
	check(keys_ok and back is Dictionary and back.home.placed.size() == home.state().placed.size(), "save.home.placed keeps its record shape")
	await home.leave_home(true)
	_finish()

func _finish():
	print("HOMEED %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
