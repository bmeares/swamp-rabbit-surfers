extends SceneTree
## tools/run_check.sh --fps check_story_layout -- --touch
## Run under X11 + GL with --render=/directory for real rotation and stills.
const SCALE := preload("res://ui/touch_scroll.gd")
const PREFS := preload("res://ui/a11y_prefs.gd")
var out := ""
var checks := 0
var failures := 0
var view: Node
var skipped := 0
var advanced := 0

func _initialize(): run.call_deferred()

func verify(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		print("STORY LAYOUT FAIL ",message)

func frames(n := 3):
	for i in n: await process_frame

func still(where: String):
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(where + ".png"))

func tap(at: Vector2, down: bool):
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.position = at
	ev.pressed = down
	root.push_input(ev,true)
	await frames(1)

func run():
	if not "--touch" in OS.get_cmdline_user_args() or FileAccess.file_exists("user://settings.json"):
		print("STORY LAYOUT requires --touch and disposable storage")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): out = arg.trim_prefix("--render=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/cutscenes.json")).scenes
	var long_line := ""
	for scene in scenes.values():
		for line in scene.get("lines",[]):
			if line.text.length() > long_line.length(): long_line = line.text
	root.mode = Window.MODE_WINDOWED
	view = load("res://ui/cutscene_player.gd").new()
	root.add_child(view)
	view.skipped.connect(func(): skipped += 1)
	view.advanced.connect(func(): advanced += 1)
	view.show_backdrop(scenes.opening.backdrop)
	view.set_letterbox(true)
	for shape in [Vector2i(390,844),Vector2i(844,390),Vector2i(1024,768),Vector2i(1280,800),Vector2i(360,640),Vector2i(640,360),Vector2i(460,884)]:
		root.size = shape
		await frames()
		var vp := root.get_visible_rect()
		var unit := SCALE.dp(root)
		for cap in ["Standard","Largest"]:
			var tag := "%dx%d_%s" % [shape.x,shape.y,cap]
			PREFS.set_caption_size(cap)
			view._cap = -1.
			view._layout()
			var px := 0.
			for words in [scenes["meet:q_mike_pizza"].lines[0].text, long_line]:
				view.show_line("Cameron Campbell","cameron_campbell",words,false)
				view.finish_typing()
				await frames(3)
				var dialogue: Rect2 = view.box.get_global_rect()
				var plate: Rect2 = view.plate.get_global_rect()
				var pill: Rect2 = view.skip_pill.get_global_rect()
				px = view.text_l.get_theme_font_size("font_size")*view.text_l.get_global_transform().get_scale().y/unit
				verify(px >= (15. if cap == "Standard" else 19.), tag+" caption size in dp "+str(px))
				verify(vp.encloses(dialogue) and vp.encloses(plate),tag+" caption and name fit after rotation")
				verify(view.text_l.get_line_count() == view.text_l.get_visible_line_count(), tag+" all lines visible")
				verify(plate.end.y < view.text_l.get_global_rect().position.y+1.,tag+" speaker doesn't cover the first line")
				verify(plate.position.y > vp.size.y*.45, tag+" scene visible above the text "+str(plate.position.y/vp.size.y))
				verify(vp.encloses(pill) and pill.size.y >= 43.95*unit,tag+" hold target >= 44 dp "+str(pill.size.y/unit))
				if out != "" and (shape.x in [390,844,360,640,1024,1280]):
					await still(tag+("_long" if words == long_line else "_dialogue"))
			view.clear_text()
			view.play_cards([scenes.opening.cards[2]])
			view._card_hold_ms = 500000
			view.finish_typing()
			await frames()
			var paper = view._mail
			verify(paper._h < vp.size.y - 20.*unit and paper._w < vp.size.x, tag+" letter fits")
			verify(paper._unit*25.*PREFS.caption_scale()/unit > 13., tag+" letter readable at "+str(paper._unit*25.*PREFS.caption_scale()/unit)+" dp")
			if shape.x in [390,844,360,640,1024,1280]: await still(tag+"_letter")
			view.stop_cards()
			view.clear_text()
			view.show_wait("Preparing nearby scenery")
			await frames()
			verify(vp.encloses(view._wait_paper.get_global_rect()),tag+" loading progress fits")
			view.show_wait("")
	view.show_line("Cameron Campbell","cameron_campbell",long_line,false)
	view.finish_typing()
	await frames()
	var center := root.get_visible_rect().get_center()
	var inside: Vector2 = view.skip_pill.get_global_rect().get_center()
	await tap(inside,true)
	verify(view._skip_touch and advanced == 0, "touch the skip pill without advancing")
	await tap(center,false)
	verify(not view._skip_touch and skipped == 0, "releasing away from the button cancels the hold")
	await tap(inside,true)
	view._tick(true,1.)
	await tap(inside,false)
	verify(skipped == 1 and advanced == 0, "hold skips once")
	view.queue_free()
	await frames()
	print("STORY LAYOUT ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
