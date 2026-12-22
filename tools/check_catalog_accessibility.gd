extends SceneTree
# Real Catalog / ControllerUI / touch-scroll handlers; no world or save writes.
var failures := 0
var rendering := "--render" in OS.get_cmdline_user_args()
var out := "res://../build/catalog-a11y"
class Life extends Node:
	var panel: Control
	var director: Node
	var reading := false
	func end_story_concert(): pass
	func close_panel():
		if is_instance_valid(panel): panel.queue_free()
		panel = null
class MainHost extends Node:
	var menus: Node
	var lifestyle: Node
	var map: Control
	var content: Node
	var travel: Control
	var menu: Control
	var shop: Control
	var _pause_escape_frame := -1
	func me(): return null
class Home extends Node:
	var main: Node
	var inside := true
	var data := {"walls": [], "floors": []}
	var colors := {"wall": "w0", "floor": "f0"}
	var items := {"map_print": {"name": "Greenville map print"}}
	var letters := [{"id": "one", "title": "A long letter", "from_name": "Friend"}, {"id": "two", "title": "Another letter", "from_name": "Friend"}]
	var long_letter := ("A Greenville letter with enough lines to read by scrolling.\n").repeat(80)
	var catalog_tab := ""
	var catalog_shelf := 0
	var catalog_piece := ""
	func st(): return {"bucks": 100}
	func unread_n(): return 0
	func storage(): return []
	func delivered(): return letters
	func mail(): return {"one": {"read": true}, "two": {"read": true}}
	func letter(id): return {"title": "Welcome home!", "from_name": "Cameron Campbell", "gift": "map_print", "text": long_letter}
	func letter_text(l): return str(l.text)
	func letter_gift(l): return {"name": "Greenville map print", "where": "In storage", "id": str(l.gift), "preview": preview(l.gift)}
	func read_letter(_id): pass
	func stored_n(_id): return 1
	func preview(_id): return {"model": Node3D.new(), "camera": Vector3(2,2,3), "target": Vector3(0,1,0), "fov": 38.0}
	func state(): return colors
	func set_colors(wall, floor):
		if wall != "": colors.wall = wall
		if floor != "": colors.floor = floor
func check(ok: bool, message: String):
	print("CATALOG ", "PASS " if ok else "FAIL ", message)
	if not ok: failures += 1
func frames(n := 5):
	for frame in n: await process_frame
func key(catalog: Control, code: int):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	catalog._input(event)
func _initialize(): call_deferred("run")
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if rendering: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	if "--project-scale" not in OS.get_cmdline_user_args():
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_factor = 1.0
	var host := MainHost.new()
	host.name = "Main"
	root.add_child(host)
	host.menus = load("res://ui/menus.gd").new()
	host.menus.process_mode = Node.PROCESS_MODE_DISABLED
	host.add_child(host.menus)
	host.lifestyle = Life.new()
	host.add_child(host.lifestyle)
	var home := Home.new()
	home.main = host
	host.add_child(home)
	for i in 25:
		home.data.walls.append({"id": "w%d" % i, "name": "Wall color %d" % i, "color": "72a080"})
		home.data.floors.append({"id": "f%d" % i, "name": "Floor color %d" % i, "color": "b09772"})
	var catalog = load("res://home/catalog_panel.gd").new()
	catalog.home = home
	catalog.tab = "Mail"
	host.lifestyle.panel = catalog
	host.add_child(catalog)
	catalog.set_process(false)
	var controller := root.get_node("ControllerUI")
	controller.process_mode = Node.PROCESS_MODE_ALWAYS
	for resolution in [Vector2i(1280,800), Vector2i(1152,720), Vector2i(720,1280)]:
		root.size = resolution
		await frames(8)
		await frames()
		print("CATALOG_BOUNDS view=", root.get_visible_rect(), " panel=", catalog.get_global_rect(), " minimum=", catalog.get_combined_minimum_size(), " reader=", catalog.detail_scroll.size, " scrollmax=",catalog.detail_scroll.get_v_scroll_bar().max_value," page=",catalog.detail_scroll.get_v_scroll_bar().page)
		check(root.get_visible_rect().encloses(catalog.get_global_rect()), "catalog fits %s" % resolution)
		check(catalog.get_global_rect().encloses(catalog.detail_scroll.get_global_rect()), "reader fits %s" % resolution)
		check(catalog.body.vertical == (root.get_visible_rect().size.x < 820 * catalog.dp), "responsive body %s" % resolution)
		catalog.detail_scroll.scroll_vertical = 0
		catalog.list.get_child(0).grab_focus()
		key(catalog, KEY_X)
		await frames()
		check(catalog.detail_scroll.scroll_vertical > 0 and catalog.scroll.scroll_vertical == 0, "X pages selected letter %s" % resolution)
		var before: int = catalog.detail_scroll.scroll_vertical
		catalog._select(catalog.sel)
		await frames()
		check(catalog.detail_scroll.scroll_vertical == before, "same letter retains reader position %s" % resolution)
		check(catalog.place_b.visible and root.gui_get_focus_owner() == catalog.list.get_child(0), "gift placement stays available without stealing reader focus %s" % resolution)
		check(controller.scroller(catalog) == catalog.detail_scroll, "right-stick route selects reader %s" % resolution)
		# Scroll follows the right stick of the pad that owns the menu.
		# Gameplay's remappable camera action must not drive another player's UI.
		var stick := InputEventJoypadMotion.new()
		stick.device = 0
		stick.axis = JOY_AXIS_RIGHT_Y
		stick.axis_value = 1.0
		Input.parse_input_event(stick)
		Input.flush_buffered_events()
		controller._scroll_stick(0.2)
		stick = stick.duplicate()
		stick.axis_value = 0.
		Input.parse_input_event(stick)
		Input.flush_buffered_events()
		check(catalog.detail_scroll.scroll_vertical > before, "actual right-stick handler advances reader %s" % resolution)
		var motion := InputEventJoypadMotion.new()
		motion.device = 0
		motion.axis = JOY_AXIS_TRIGGER_RIGHT
		motion.axis_value = 1.0
		before = catalog.detail_scroll.scroll_vertical
		catalog._input(motion)
		check(catalog.detail_scroll.scroll_vertical > before, "actual trigger input pages reader %s" % resolution)
		var held_position: int = catalog.detail_scroll.scroll_vertical
		catalog._input(motion)
		check(catalog.detail_scroll.scroll_vertical == held_position, "held trigger does not repeatedly page %s" % resolution)
		var release: InputEventJoypadMotion = motion.duplicate()
		release.axis_value = 0.0
		catalog._input(release)
		var reader: Control = catalog.detail_scroll
		var press := InputEventScreenTouch.new()
		press.index = 2
		press.pressed = true
		press.position = reader.get_global_rect().get_center()
		reader._input(press)
		var drag := InputEventScreenDrag.new()
		drag.index = 2
		drag.position = press.position - Vector2(0,80)
		before = reader.scroll_vertical
		reader._input(drag)
		check(reader.scroll_vertical > before, "actual touch drag scrolls reader %s" % resolution)
		press.pressed = false
		reader._input(press)
		reader._v = 0.0
		catalog._select("two" if catalog.sel == "one" else "one", false)
		await frames()
		check(reader.scroll_vertical == 0, "different letter starts at top %s" % resolution)
		var saved_text: String = home.long_letter
		home.long_letter = "Hi neighbor!\n\nWelcome to the cottage.\n\nCameron"
		catalog.tab = "Storage"
		catalog.sel = ""
		catalog.refresh()
		await frames(6)
		catalog.tab = "Mail"
		catalog.refresh()
		await frames(6)
		catalog.desc_l.text += ("\nA longer letter from a Greenville friend, with room to read every line.").repeat(40)
		await frames(12)
		check(root.get_visible_rect().encloses(catalog.get_global_rect()) and reader.get_v_scroll_bar().max_value > reader.get_v_scroll_bar().page, "Storage to Mail long gift settles within viewport %s" % resolution)
		catalog.title_l.custom_minimum_size.y = 1300
		await frames(2)
		catalog.title_l.custom_minimum_size.y = 0
		await frames(8)
		check(root.get_visible_rect().encloses(catalog.get_global_rect()), "panel shrinks after transient content minimum settles %s" % resolution)
		home.long_letter = saved_text
		if rendering:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("catalog-%dx%d%s.png" % [resolution.x,resolution.y,"-touch" if "--touch" in OS.get_cmdline_user_args() else ""]))
	catalog.tab = "Room"
	catalog.sel = ""
	catalog.refresh()
	await frames()
	var chosen: Button
	for row in catalog.list.get_children():
		if row.get_meta("catalog_row", "") == "floor:f8": chosen = row
	chosen.grab_focus()
	await frames()
	var scroll_before: int = catalog.scroll.scroll_vertical
	chosen.pressed.emit()
	await frames()
	var focus := root.gui_get_focus_owner()
	check(focus and focus.get_meta("catalog_row", "") == "floor:f8" and home.colors.floor == "f8", "room color refresh preserves selected focus")
	check(catalog.scroll.scroll_vertical == scroll_before, "room color refresh preserves list scroll")
	check(controller.scroller(catalog) == catalog.scroll, "room routes scrolling to list")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	controller._input(cancel)
	await frames()
	check(host.lifestyle.panel == null, "actual controller cancel dismisses catalog")
	var keyboard_catalog = load("res://home/catalog_panel.gd").new()
	keyboard_catalog.home = home
	keyboard_catalog.tab = "Mail"
	host.lifestyle.panel = keyboard_catalog
	host.add_child(keyboard_catalog)
	await frames()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	controller._input(escape)
	await frames()
	check(host.lifestyle.panel == null, "actual keyboard Escape dismisses catalog")
	print("CATALOG_ACCESSIBILITY failures=", failures)
	quit(1 if failures else 0)
