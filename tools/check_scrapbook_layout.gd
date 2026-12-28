extends SceneTree
## Exercise the real paused game on a small screen and after a rotation.
## tools/run_check.sh --fps --timeout=650 check_scrapbook_layout -- --touch --no-opening
var main: Node
var out := ""
var failures := 0
var checks := 0

func _initialize(): run.call_deferred()

func frames(count := 6):
	for i in count: await process_frame

func verify(ok: bool, label: String):
	checks += 1
	if ok: return
	print("BOOK FAIL ",label)
	failures += 1

func shot(name: String):
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name+".png"))

func inspect_book(book, tag: String):
	var viewport := root.get_visible_rect().grow(2)
	var focus = root.gui_get_focus_owner()
	var dp: float = book.scale.x
	var page: Control = book.current
	var area: Rect2 = book.area.get_global_rect()
	var label: String = tag+" "+book.tab
	print("BOOK GEOMETRY ",label," available ",viewport.size," dp ",dp," sheet ",book.size," area ",area.size," page ",page.size, " focus ",focus.name if focus else "-")
	verify(viewport.encloses(book.get_global_rect()),label+" fits in the window")
	verify(area.grow(2.).encloses(page.get_global_rect()),label+" is not clipped")
	verify(focus!=null and focus.is_visible_in_tree() and book.is_ancestor_of(focus),label+" takes focus")
	verify(area.size.y/dp >= 150., label+" has reading space")
	for button in book.buttons.values():
		verify(button.is_visible_in_tree() and viewport.encloses(button.get_global_rect()), label+" reaches "+str(button.name))
	var back: Control = book.find_child("TitleRow",true,false).get_node("Close")
	verify(viewport.encloses(back.get_global_rect()),label+" reaches Back")
	if "--touch" in OS.get_cmdline_user_args():
		verify(back.get_global_rect().size.y/dp >= 42., label+" Back target")
		verify(book.buttons[book.tab].get_global_rect().size.y/dp >=42., label+" section target")
		if not tag.ends_with("rotate"):
			if book.tab=="Postcards": verify(page.sc.scroll_vertical == 0,label+" opens at the heading")
			if book.tab=="Photo requests": verify(page.scroll_vertical == 0,label+" opens at the heading")
			if book.tab=="Neighbors":
				var go: Button = page.find_child("Go",true,false)
				verify(go and go.is_visible_in_tree() and area.grow(1.).encloses(go.get_global_rect()),label+" offers a visible Ride there button")

func inspect_panel(panel: Control, key: String):
	for dims in [Vector2i(375,667), Vector2i(844,390),Vector2i(460,884),Vector2i(1280,800)]:
		root.size = dims
		await frames(10)
		var label := "%d-%s" % [dims.x,key]
		await shot(label)
		var viewport := root.get_visible_rect().grow(2.)
		var dp := preload("res://ui/touch_scroll.gd").dp(root) if "--touch" in OS.get_cmdline_user_args() else 1.
		verify(viewport.encloses(panel.get_global_rect()),label+" fits in the window")
		for item in panel.find_children("*","Button",true,false):
			if not item.is_visible_in_tree(): continue
			var box: Rect2 = item.get_global_rect()
			verify(box.position.x >= -1 and box.end.x < viewport.end.x,label+" reaches "+item.name)
			if key in ["RecordPlayer","Pause"]:
				verify(box.size.y / dp >= 42.,label+" touch target for "+item.name)

func run():
	if FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render="): out = a.trim_prefix("--render=")
	if out!="": DirAccess.make_dir_recursive_absolute(out)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(960,600)
	root.disable_3d = true
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://scrapbook-test.json"
	root.add_child(main)
	current_scene = main
	await frames()
	main.save.free_play = true
	main.save.new_slot = true
	main.save.calendar_month = 5
	main.save.calendar_year = 2026
	main.save.time = {"hour":10.5,"season":"spring","day":0}
	await main.begin(false)
	await frames(8)
	main.menus.open_pause()
	await frames()
	var book = main.menus.open_scrapbook()
	await frames()
	for dims in [Vector2i(1280,800),Vector2i(460,884),Vector2i(844,390),Vector2i(375,667)]:
		root.size=dims
		var tag = "%d"%dims.x
		await frames()
		inspect_book(book,tag+" rotate")
		for title in book.tabs:
			book.show_tab(title)
			await frames()
			inspect_book(book,tag)
			await shot(tag+"-"+title.replace(" ",""))
	book.close_book()
	await frames()
	var back = root.gui_get_focus_owner()
	verify(back!=null and back.name=="ScrapbookButton", "Back returns to the pause page")
	var pause = main.menus.pause_ui
	await inspect_panel(pause.get_node("SafeArea"),"Pause")
	pause.find_child("TonightButton",true,false).pressed.emit()
	await frames()
	var tonight = pause.get_node("Tonight")
	await inspect_panel(tonight,"Tonight")
	tonight.close_book()
	await frames()
	main.menus.close_pause()
	await frames()
	var home = get_first_node_in_group("home")
	home.open_records()
	await frames()
	var records = main.lifestyle.panel
	await inspect_panel(records,"RecordPlayer")
	records._tracks.back().grab_focus()
	await frames()
	verify(root.get_visible_rect().encloses(records._tracks.back().get_global_rect()),"can reach the last record")
	main.lifestyle.close_panel()
	await frames()
	print("BOOK LAYOUT ",checks," checks ",failures," failures")
	quit(0 if failures==0 else 1)
