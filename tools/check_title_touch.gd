extends SceneTree
## Inspect actual hit areas on the title, ride picker and all five settings pages.
## Run with tools/run_check.sh check_title_touch -- --touch --no-opening
## Optional --render=DIR saves each layout in a windowed build.
var failures := 0
var out := ""
var menus
var tag := ""

func _initialize():
	run.call_deferred()

func frames(n := 5):
	for i in n: await process_frame

func expect(good: bool, message: String):
	if good: return
	failures += 1
	print("TITLE TOUCH FAIL ", tag, " ", message)

func shot(page: String):
	if out.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(tag + "-" + page + ".png"))

func visible(c: Control) -> bool:
	return c.is_visible_in_tree() and root.get_visible_rect().grow(1.).encloses(c.get_global_rect())

func check_buttons(group: Control, min_height: float):
	var dp: float = load("res://ui/touch_scroll.gd").dp(root)
	var above := Rect2()
	for b in group.get_children():
		if not b is Button or not b.is_visible_in_tree(): continue
		var hit: Rect2 = b.get_global_rect()
		expect(visible(b), "%s is off-screen %s" % [b.name,hit])
		expect(hit.size.y / dp >= min_height, "%s only %.1f dp tall" % [b.name, hit.size.y / dp])
		expect(not hit.intersects(above), "overlapping %s" % b.name)
		above = hit

func drag_page(sc: ScrollContainer):
	var box := sc.get_global_rect()
	var scale_y := box.size.y / sc.size.y
	var move := minf(80., (sc.get_v_scroll_bar().max_value - sc.size.y) * scale_y * .7)
	if move < 15.: return
	var down := InputEventScreenTouch.new()
	down.position = Vector2(box.position.x + 1.,box.get_center().y)
	down.pressed = true
	root.push_input(down, true)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.position = down.position - Vector2(0.,move)
	root.push_input(drag, true)
	await frames(2)
	expect(absf(sc.scroll_vertical * scale_y - move) <= 3., "content follows the finger, %s of %s" % [sc.scroll_vertical * scale_y, move])
	var up := InputEventScreenTouch.new()
	up.position = drag.position
	up.pressed = false
	root.push_input(up, true)
	await frames(2)

func run():
	if not "--touch" in OS.get_cmdline_user_args():
		print("TITLE TOUCH FAIL requires --touch")
		quit(2)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render="): out = a.trim_prefix("--render=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	var host := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(host)
	menus = host.menus
	await frames()
	var base := root.content_scale_factor
	for shape in [["tall",460,884,1.0],["wide",844,434,1.0],["short",375,667,1.32],["tablet",1024,768,1.2]]:
		tag = shape[0]
		root.size = Vector2i(shape[1],shape[2])
		root.content_scale_factor = base * shape[3]
		await frames()
		var title: Control = menus.title_ui
		var column := title.get_node("Menu")
		var portrait: bool = root.size.y > root.size.x
		expect(visible(column),"menu fits")
		if portrait:
			expect(column.get_global_rect().size.x >= root.get_visible_rect().size.x * .74,"menu uses available width")
			expect(column.get_global_rect().position.y >= root.get_visible_rect().size.y * .25,"room for the illustration")
		check_buttons(column,44. if portrait else 36.)
		await shot("title")
		column.get_node("Play").pressed.emit()
		await frames()
		check_buttons(column,43. if portrait else 30.)
		await shot("rides")
		column.get_node("Back").pressed.emit()
		await frames()
		column.get_node("Settings").pressed.emit()
		await frames()
		var settings := title.get_node("SettingsPanel")
		for key in settings.links:
			var tab: Button = settings.links[key]
			tab.pressed.emit()
			await frames()
			expect(visible(settings.sheet),key + " settings fit")
			expect(visible(tab), key + " is in reach")
			expect(visible(settings.rail.get_node("Close")), "Back is in reach")
			check_buttons(settings.rail, 39. if portrait else 29.)
			var page: Control = settings.pages[key]
			expect(page.visible and page.get_global_rect().size.x < settings.scroll.get_global_rect().size.x + 1, key + " scrolls vertically only")
			if portrait:
				expect(page.get_global_rect().size.x >= root.get_visible_rect().size.x * .74, key + " uses available width")
			await shot(key)
			if key in ["Display","Controls"]: await drag_page(settings.scroll)
		settings.rail.get_node("Close").pressed.emit()
		await frames()
		expect(root.gui_get_focus_owner() == column.get_node("Settings"),"focus returns to Settings")
	# Let the concurrent title loads settle before tearing down ResourceLoader.
	while not host._title_preloads_complete: await process_frame
	print("TITLE TOUCH ", failures, " failure(s)")
	quit(1 if failures else 0)
