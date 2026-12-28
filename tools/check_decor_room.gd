extends SceneTree
## tools/run_check.sh --fps check_decor_room [-- --touch]
## Actual cottage geometry, catalog, editor, save and input, without loading the city.
## Optional --render --out=/absolute/path captures the same flow under Vulkan.

var prompts: GDScript
var sizes: GDScript
var home: Node
var editor: Control
var host: Node
var fails := 0
var count := 0
var out := ""
var desktop := "--desktop" in OS.get_cmdline_user_args()
var portrait := "--portrait" in OS.get_cmdline_user_args()
var touch := "--touch" in OS.get_cmdline_user_args()

class Life extends Node:
	var panel: Control
	var layer := CanvasLayer.new()
	var current := {"id": "b36_home"}
	var inside := true
	var director: Node
	var reading := false
	func close_panel():
		if is_instance_valid(panel): panel.queue_free()
		panel = null
	func end_story_concert(): pass

class Eyes extends Node3D:
	var eyes := true
	func lean_back(): pass

class Host extends Node:
	const SAVE := "user://decor-room-test.json"
	var save := {"free_play":false, "new_slot":true, "bucks":1200}
	var econ := {}
	var msg := ""
	var menus: Node
	var lifestyle := Life.new()
	var map: Control
	var content: Node
	var travel: Control
	var menu: Control
	var shop: Control
	var env: Node
	var _pause_escape_frame := -1
	var begin_pending := false
	var world_ready := false
	func free_play() -> bool: return save.free_play
	func me(): return null
	func local_riders(): return []

func _initialize(): run.call_deferred()

func frames(n := 3):
	for i in n: await process_frame

func check(ok: bool, what: String):
	count += 1
	if not ok: fails += 1
	print("DECOR ", "PASS " if ok else "FAIL ", what)

func shot(label: String):
	await frames(4)
	if out == "": return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png(out.path_join(label + ".png")) == OK, "capture " + label)
	print("DECOR ",label, " ",root.get_visible_rect()," ",editor.side.get_global_rect() if is_instance_valid(editor) else "")

func setup():
	prompts = load("res://ui/input_prompts.gd")
	sizes = load("res://ui/ui_size.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out=") and "--render" in OS.get_cmdline_user_args():
			out = arg.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(out)
	for n in root.get_children():
		if n.name != "ControllerUI": n.process_mode = Node.PROCESS_MODE_DISABLED
	host = Host.new()
	host.name = "Main"
	root.add_child(host)
	root.get_node("Interact").explore.main = host
	host.menus = load("res://ui/menus.gd").new()
	host.menus.process_mode = Node.PROCESS_MODE_DISABLED
	host.add_child(host.menus)
	host.add_child(host.lifestyle)
	host.lifestyle.add_child(host.lifestyle.layer)
	home = load("res://home/home.gd").new()
	host.add_child(home)
	home.garden.free()
	home._tick = INF
	home.grant_key("mike")
	home.room = home.ROOM.new()
	home.add_child(home.room)
	home.view = Eyes.new()
	home.room.add_child(home.view)
	home.inside = true
	home.room.set_time(0., 14., "summer")
	home._apply_colors()
	home.rebuild_decor()
	prompts.last_device = "touch" if touch else ("kb" if desktop else "pad")
	await frames()

func click(pos: Vector2):
	for down in [true, false]:
		var e: InputEvent
		if touch:
			e = InputEventScreenTouch.new()
			e.index = 0
		else:
			e = InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = root.get_final_transform() * pos
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

func press(b: Control):
	await click(b.get_global_rect().get_center())

func key(code: Key, ctrl := false):
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		Input.parse_input_event(e)
		await frames(2)

func move_mouse(pos: Vector2):
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)
	await frames(2)

func pad(button: int):
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)

func drag_room():
	var start := project(Vector2i(8, 7))
	var initial: Transform3D = home.place_cam.transform
	var piece: Dictionary = home.held.duplicate()
	for i in 3:
		var e: InputEvent
		if touch:
			e = InputEventScreenDrag.new() if i == 1 else InputEventScreenTouch.new()
			e.index = 0
		else:
			e = InputEventMouseMotion.new() if i == 1 else InputEventMouseButton.new()
			if i != 1: e.button_index = MOUSE_BUTTON_LEFT
		if i != 1: e.pressed = i == 0
		e.position = root.get_final_transform() * (start if i == 0 else start + Vector2(64, 12))
		Input.parse_input_event(e)
		await frames(2)
	check(home.held == piece and not home.place_cam.transform.is_equal_approx(initial), "dragging orbits without placing or charging")
	await press(editor.camera_bar.get_child(-1))
	check(home.place_cam.transform.is_equal_approx(initial), "Reset restores the original frame")

func project(cell: Vector2i) -> Vector2:
	return home.place_cam.unproject_position(home.room.to_global(home.ROOM.cell_center(cell)))

func fits(label: String):
	var view := root.get_visible_rect().grow(1.)
	var foot: Rect2 = editor.foot.get_global_rect()
	var side: Rect2 = editor.side.get_global_rect()
	var toolbar: Rect2 = editor.camera_bar.get_global_rect()
	var ok := view.encloses(side) and view.encloses(foot) and view.encloses(toolbar)
	ok = ok and not side.intersects(foot) and not side.intersects(toolbar)
	for b in editor.bar.get_children(): ok = ok and foot.grow(1.).encloses(b.get_global_rect())
	check(ok and editor.scroll.size.y >= 49 * editor.dp, label + " keeps the drawer and controls visible")
	var corners := true
	for corner in 8:
		var p := AABB(Vector3(-4.5,0,-3.5), Vector3(9,3,7)).get_endpoint(corner)
		var at: Vector2 = home.place_cam.unproject_position(home.room.to_global(p))
		corners = corners and view.has_point(at) and not editor._over_ui(at)
	check(corners, label + " keeps all room corners clear of the controls")

func catalog_coverage():
	var linked := []
	for shelf in editor.cats:
		if shelf.begins_with(editor.SHOP):
			for cd in editor._cards_for(shelf): linked.append(cd.id)
	var store: Array = home.store_items()
	check(linked.size() == store.size() and store.all(func(it): return linked.count(it.id) == 1), "every shop piece appears exactly once (%d)" % store.size())
	check(editor._cards_for(editor.WALLS).size() == home.data.walls.size() and editor._cards_for(editor.FLOORS).size() == home.data.floors.size(), "all individual finishes are available")
	check(not home.try_piece("trophy_ears_5") and not home.try_piece("unknown_id"), "unearned and unknown pieces stay out of the shop")
	var start: Dictionary = home.cursor.duplicate()
	var before: Dictionary = home.st().duplicate(true)
	var failed := []
	for item in store:
		if not home.try_piece(item.id) or not home.can_place(home.candidate()).is_empty(): failed.append(item.id)
		home.cancel()
	home.cursor = start
	check(failed.is_empty() and home.st() == before, "every trial finds a legal starting spot with no save changes " + str(failed))

func checkout():
	check(editor.cat == editor.SHOP + "Furniture", "an empty inventory opens somewhere useful")
	catalog_coverage()
	await shot("01-first")
	fits("First open")
	var n: int = home.state().placed.size()
	var bucks: int = home.st().bucks
	var id: String = editor.cards[editor.sel].id
	var price: int = home.items[id].price
	await press(editor.list.get_child(0))
	check(editor.mode == editor.HOLD and home.trying and home.sample_price() == price, "selecting an illustrated row tries the piece in the room")
	if editor.mode != editor.HOLD: return
	await click(project(Vector2i(4, 6)))
	await press(editor.bar.get_child(0))
	check(editor.mode == editor.HOLD and home.owned_n(id) == 0 and home.st().bucks == bucks and not home.status().ok, "a blocked spot never charges or places")
	await shot("02-blocked")
	await press(editor.bar.get_child(2))
	check(home.status().ok, "Find space chooses a valid spot")
	var first: Dictionary = home.candidate()
	await press(editor.bar.get_child(2))
	check(home.status().ok and first != home.candidate(), "Find space again suggests a different open spot")
	await drag_room()
	await press(editor.bar.get_child(-1))
	check(editor.mode == editor.BROWSE and home.held.is_empty() and home.st().bucks == bucks and home.owned_n(id) == 0, "cancel returns a sample at no cost")
	await press(editor.list.get_child(0))
	if editor.mode != editor.HOLD: return
	home.st().bucks = price - 1
	await frames()
	await press(editor.bar.get_child(0))
	check(home.st().bucks == price - 1 and editor.mode == editor.HOLD and editor.status_l.text.contains("1 more"), "an unaffordable sample is safe to try")
	home.st().bucks = bucks
	await frames()
	var target := Vector2i(10, 7)
	await click(project(target))
	if not touch: await move_mouse(project(Vector2i(8, 11)))
	if home.cursor.c != target: print("DECOR aim ", target, " -> ", home.cursor, " projected ",project(target))
	check(home.cursor.c == target and home.st().bucks == bucks and home.state().placed.size() == n, "aiming pins the clicked spot without buying")
	await shot("03-preview")
	fits("Preview")
	await press(editor.bar.get_child(0))
	check(home.owned_n(id) == 1 and home.st().bucks == bucks - price and home.state().placed.size() == n + 1 and home.held.is_empty(), "explicit Buy & place charges once")
	if home.placed_n(id) != 1: return
	var r: Dictionary = home.state().placed[-1].duplicate()
	check(r.id == id and r.x == target.x and r.z == target.y, "confirmed piece lands at the selected spot")
	home.st().bucks += 17
	home.state().mail = {"new": {"read": false}}
	if touch: await press(editor.undo_b)
	else: await key(KEY_Z, true)
	check(home.owned_n(id) == 0 and home.st().bucks == bucks + 17 and home.state().mail.has("new") and home.state().placed.size() == n, "Undo returns the price and preserves unrelated changes")
	home.st().bucks = 0
	await press(editor.redo_b)
	check(home.owned_n(id) == 0 and home.st().bucks == 0 and home.decor_history.future.size() == 1, "Redo waits for sufficient funds")
	home.st().bucks = bucks + 17
	await press(editor.redo_b)
	check(home.st().bucks == bucks + 17 - price and home.rec_by_uid(r.uid) == r, "Redo reuses the same identity and charge")
	if home.rec_by_uid(r.uid).is_empty(): return
	var mesh: MeshInstance3D = home.nodes[r.uid].get_node("Mesh")
	await click(home.place_cam.unproject_position(mesh.to_global(mesh.get_aabb().get_center())))
	check(editor.mode == editor.HOLD and int(home.held.get("uid", -1)) == r.uid, "clicking the furniture itself picks it up")
	if editor.mode != editor.HOLD: return
	check(editor.cat == editor.PLACED and editor._card().get("uid") == r.uid, "the drawer shows the piece selected in the room")
	home.commit()
	var disk: Dictionary = load("res://save_file.gd").read(host.SAVE)
	check(disk.home.placed.size() == n + 1 and disk.home.placed[-1].uid == r.uid and not disk.home.has("history"), "autosave mid-move keeps the original record and save format")
	await press(editor.bar.get_child(1))
	await press(editor.bar.get_child(-1))
	check(home.rec_by_uid(r.uid) == r and home.stored_n(id) == 0, "cancel restores position, orientation and inventory")
	await press(editor.bar.get_child(0))
	await click(project(Vector2i(7, 9)))
	if touch:
		check(editor.mode == editor.HOLD and home.rec_by_uid(r.uid) == r, "a first tap aims a move")
		await click(project(Vector2i(7, 9)))
	check(editor.mode == editor.ARRANGE and home.rec_by_uid(r.uid).x == 7, "click or second tap moves the same piece")
	await press(editor.bar.get_child(2))
	check(home.stored_n(id) == 1 and home.rec_by_uid(r.uid).is_empty(), "Put away returns a copy to storage")
	await press(editor.undo_b)
	check(home.rec_by_uid(r.uid).get("x", -1) == 7 and home.stored_n(id) == 0, "Undo restores a put-away piece")
	await press(editor.redo_b)
	await press(editor.bar.get_child(-1))
	await press(editor.sections.get_child(2))
	check(editor.bar.get_child(0).text == "Take out" and editor.status_l.text.contains("in storage"), "a shop row with a stored copy says Take out for free")
	await press(editor.list.get_child(0))
	check(home.sample_price() == -1 and not home.trying and editor.mode == editor.HOLD, "the shop uses an available copy before offering a purchase")
	await press(editor.bar.get_child(-1))

func history_chain():
	var state: Dictionary = home.state()
	var layout: Array = state.placed.duplicate(true)
	var original := [state.wall, state.floor, home.st().bucks]
	home.begin_placement("dining_chair", true)
	editor = home.placing
	editor._press("a")
	editor._press("y")
	editor._press("rotate")
	editor._press("a")
	editor._press("right")
	editor._press("a")
	editor._press("x")
	editor._press("b")
	editor._go_section("Colors")
	editor._press("a")
	check(home.decor_history.past.size() == 5 and home.stored_n("dining_chair") == 1, "place, turn, move, store and paint each form one edit")
	for i in 5: editor._press("undo")
	check(state.placed == layout and home.owned_n("dining_chair") == 0 and [state.wall, state.floor, home.st().bucks] == original, "undoing a whole chain restores the layout, colors and wallet")
	for i in 5: editor._press("redo")
	check(state.placed == layout and home.stored_n("dining_chair") == 1 and state.wall == "blush" and home.st().bucks == original[2] - int(home.items.dining_chair.price), "replaying the chain charges just once")
	for i in 5: editor._press("undo")
	home.end_placement()

# A lived-in save shared with the full-game journey. Every piece must
# pass the actual placement rules and have its own inventory entry.
class RoomPlan:
	var home: Node
	var problems := []

	func add(id: String, x: int, z: int, rot := 0, on := -1, wall := -1) -> int:
		var r := {"id":id, "uid":home._new_uid(), "x":x if wall < 0 else 0, "z":z, "rot":rot, "on":on, "wall":wall, "u":x if wall >= 0 else 0}
		var why: String = home.can_place(r)
		if why != "":
			problems.append("%s  %s" % [id, why])
			return -1
		home.state().owned[id] = home.owned_n(id) + 1
		home.state().placed.append(r)
		return int(r.uid)

	func furnish(target: Node) -> Array:
		home = target
		add("wool_rug", 7, 2)
		add("sofa", 7, 1)
		var table := add("coffee_table", 8, 4)
		add("mushroom_garden", 8, 4, 0, table)
		add("succulents", 10, 4, 0, table)
		add("floor_lamp", 12, 1)
		add("fiddle_fig", 0, 0)
		add("cat_bed", 6, 8)
		add("bookshelf", 0, 2, 1)
		add("runner", 8, 8)
		table = add("dining_table", 12, 8)
		add("dining_chair", 11, 8, 1)
		add("dining_chair", 16, 8, 3)
		add("magnolia_vase", 13, 8, 0, table)
		add("falls_print", 7, 0, 0, -1, 0)
		add("string_lights", 6, 0, 0, -1, 0)
		add("bike_mount", 8, 0, 0, -1, 2)
		add("srt_sign", 1, 0, 0, -1, 1)
		add("monstera", 2, 0)
		add("round_rug", 2, 9)
		home.rebuild_decor()
		return problems

func colors():
	var saved: Dictionary = home.state()
	var old := [saved.wall, saved.floor]
	var paint: Color = home.room.wall_mat.albedo_color
	if touch or desktop: await press(editor.sections.get_child(3))
	else:
		for i in 3: await pad(JOY_BUTTON_X)
	check(editor.cat == editor.PAIRS and home.room.wall_mat.albedo_color != paint and saved.wall == old[0], "selecting Colors previews a pair without saving")
	if not touch: check(editor.legend_text().contains("Wall & floor"), "Colors footer teaches Wall & floor shelves")
	if touch or desktop: await press(editor.list.get_child(1))
	else: await pad(JOY_BUTTON_DPAD_DOWN)
	check(saved.wall == old[0] and editor.sel == 1, "browsing swatches previews without applying")
	await shot("04-pairs")
	fits("Color pairs")
	await press(editor.bar.get_child(0))
	check(saved.wall == "sage" and saved.floor == "heartpine", "Apply keeps a coordinated pair")
	await press(editor.undo_b)
	check([saved.wall,saved.floor] == old and home.room.wall_mat.albedo_color == paint and editor.status_l.text == "Undid room colors", "Undo restores both finishes in the visible room")
	await press(editor.redo_b)
	check(saved.wall == "sage" and editor.status_l.text == "Redid room colors", "Redo reapplies paint")
	await press(editor.undo_b)
	await press(editor.sections.get_child(3))
	await press(editor.list.get_child(0))
	await press(editor.list.get_child(0))
	check(saved.wall == "blush" and saved.floor == "honey" and home.decor_history.future.is_empty(), "a double tap applies a pair and clears a superseded redo")
	await shot("05-azalea")
	await press(editor.cat_next)
	check(editor.cat == editor.WALLS, "the arrow reaches individual paint")
	await press(editor.bar.get_child(-1))
	check(home.placing == null and home.decor_history.past.is_empty() and saved.wall == "blush" and home.room.wall_mat.albedo_color == Color(home._pal("walls", "blush").color), "Done discards the uncommitted swatch")

func decorated_shop():
	editor._change_shelf(editor.SHOP + "Plants")
	editor._move_sel(editor.cards.find_custom(func(cd): return cd.id == "mushroom_garden"))
	await shot("07-plants")
	var row: Control = editor.list.get_child(editor.sel)
	check(editor.scroll.get_global_rect().grow(1.).encloses(row.get_global_rect()), "a lower selection stays visible when the shelf opens")
	editor._press("a")
	home.cursor = {"wall": -1, "c": Vector2i(14, 8), "u": 0}
	editor._refresh()
	check(home.candidate().on > 0 and home.status().ok, "a new tabletop sample sits on a free section of the table")
	if touch or desktop:
		check(editor.status_l.text.contains("to pin"), "paid tabletop sample explains how to pin before Buy & place")
		editor._aim_locked = true
		editor._refresh()
		check(editor.status_l.text.contains("Pinned"), "pinning a paid tabletop sample confirms it")
	await shot("08-tabletop")
	editor._press("b")
	editor._press("start")
	await frames(6)
	var panel: Control = host.lifestyle.panel
	check(panel.tab == "Shop" and panel.sel == "mushroom_garden", "Catalog opens the selected piece even with unread mail")
	check(not panel.hint_l.text.contains("up return to decorating"), "catalog Shop hint text stays grammatical when visiting from Decorate")
	check(panel.scroll.get_global_rect().grow(1.).encloses(panel.page_focus().get_global_rect()), "the selected catalog row is visible")
	panel._back()
	await frames(5)
	editor = home.placing
	check(editor._card().get("id") == "mushroom_garden", "returning from the catalog restores the selected row")

func tomato_mantel():
	home.grant_item(home.TOMATO.ID, home.TOMATO.GIFT, true)
	await frames(4)
	var rec := {}
	for r in home.state().placed:
		if str(r.id) == home.TOMATO.ID: rec = r.duplicate()
	check(not rec.is_empty() and int(rec.on) == home.MANTEL, "Walt's tomato plant starts on the mantel")
	if rec.is_empty(): return
	editor._go_section("Room")
	await frames(3)
	var idx: int = editor.cards.find_custom(func(cd): return cd.id == home.TOMATO.ID)
	check(idx >= 0, "Room list includes Walt's tomato plant")
	if idx < 0: return
	editor._row_pressed(idx)
	check(editor.mode == editor.HOLD and home.held.get("id") == home.TOMATO.ID and editor.status_l.text.contains("On the mantel"), "picking up Walt's tomato plant reports On the mantel")
	editor._press("x")
	check(home.stored_n(home.TOMATO.ID) == 1 and home.rec_by_uid(rec.uid).is_empty(), "Put away stores Walt's tomato plant")
	editor._press("undo")
	check(home.rec_by_uid(rec.uid) == rec and home.stored_n(home.TOMATO.ID) == 0, "Undo returns Walt's tomato plant to the mantel")

func layers():
	editor._go_section("Room")
	await frames()
	for id in ["rag_rug", "string_lights", "falls_print", "side_table", "table_lamp"]:
		var i: int = editor.cards.find_custom(func(cd): return cd.id == id)
		if i < 0:
			check(false, id + " in room list")
			continue
		editor._row_pressed(i)
		if id == "side_table":
			check(editor.mode == editor.BROWSE and home.last_reason.contains("Clear"), "a loaded table protects the ornament above it")
			continue
		check(editor.mode == editor.HOLD and home.held.get("id") == id, "Room can target " + id + " even with overlapping pieces")
		if id == "falls_print":
			var w: int = home.cursor.wall
			editor._press("rotate")
			check(home.cursor.wall != w, "Next wall changes the hanging surface")
		editor._press("b")
	await frames()
	check(home.state().placed.all(func(r): return home.can_place(r).is_empty()), "all original placements remain valid after cancel")

func catalog():
	home.open_catalog("Shop")
	var panel: Control = host.lifestyle.panel
	await shot("06-catalog")
	var view := root.get_visible_rect().grow(1.)
	check(view.encloses(panel.get_global_rect()) and panel.try_b.is_visible_in_tree() and view.encloses(panel.try_b.get_global_rect()) and view.encloses(panel.place_b.get_global_rect()), "catalog checkout and Try in room fit the screen")
	var cost: int = home.st().bucks
	var selected: String = panel.sel
	var owned: int = home.owned_n(selected)
	var price: int = home.items[selected].price
	await press(panel.place_b)
	check(home.st().bucks == cost - price and home.owned_n(selected) == owned + 1 and panel.try_b.text == "Undo order", "a catalog order goes to storage with a return option")
	home.st().bucks += 3
	cost += 3
	await press(panel.try_b)
	check(home.st().bucks == cost and home.owned_n(selected) == owned and panel.try_b.text == "Try in room", "Undo order returns the exact price and keeps other earnings")
	home.state().owned[selected] = home.owned_n(selected) + 1
	panel.refresh()
	await frames(3)
	check(panel.price_l.text.contains("stored"), "catalog Shop notes when a copy is already in storage")
	home.state().owned[selected] = owned
	if owned == 0: home.state().owned.erase(selected)
	panel.refresh()
	await frames(3)
	await press(panel.try_b)
	check(home.placing != null and not home.held.is_empty() and home.st().bucks == cost, "Try in room goes straight from catalog to a free trial")
	if home.placing == null: return
	editor = home.placing
	editor._press("b")
	editor._press("start")
	await frames()
	panel = host.lifestyle.panel
	check(panel.back_to_decorating, "catalog knows where to go back")
	await press(panel.close)
	check(home.placing != null and host.lifestyle.panel == home.placing, "catalog returns to editing")
	if home.placing != null: home.placing._press("b")

func daylight():
	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.12
	var env: Environment = home.VIEW.light(0., sun)
	check(env.tonemap_white > 2. and env.tonemap_exposure < .78, "shadow-free daylight leaves room for quilt and paint highlights")
	sun.visible = false
	home.VIEW.balance_sun(env, sun)
	check(is_equal_approx(env.tonemap_white, 1.) and is_equal_approx(env.tonemap_exposure, .78), "evening uses the original lamp exposure")
	sun.free()

func run():
	await setup()
	daylight()
	root.size = Vector2i(1920,1080) if desktop else Vector2i(1280,800)
	if touch:
		root.size = Vector2i(390,844) if portrait else Vector2i(844,390)
		Input.emulate_mouse_from_touch = true
	sizes.apply(root, "Standard" if touch or desktop else "Large")
	await frames()
	if touch or desktop:
		home.hints.say([["cycle_mode", "Decorate"], ["toggle_view", "Your own eyes"]])
		await frames()
		var sign: Control = home.hints._row.get_child(0)
		var pixels := sign.get_global_rect().size.y * root.get_final_transform().y.y
		check(pixels >= 40., "the Decorate sign is at least 40 pixels tall")
		await press(sign)
		check(home.placing != null, "the Decorate sign opens the editor")
	if not home.placing: home.begin_placement()
	editor = home.placing
	await checkout()
	home.end_placement()
	await frames()
	history_chain()
	await frames()
	var problems := RoomPlan.new().furnish(home)
	check(problems.is_empty(), "valid furnished save " + str(problems))
	prompts.last_device = "touch" if touch else ("kb" if desktop else "pad")
	home.begin_placement()
	editor = home.placing
	await frames(5)
	await colors()
	if home.placing: home.end_placement()
	await frames()
	prompts.last_device = "touch" if touch else ("kb" if desktop else "pad")
	home.begin_placement()
	editor = home.placing
	await frames(5)
	await decorated_shop()
	await layers()
	await tomato_mantel()
	home.end_placement()
	await frames()
	await catalog()
	if home.placing: home.end_placement()
	host.lifestyle.close_panel()
	home.inside = false
	host.queue_free()
	await frames()
	print("DECOR ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
