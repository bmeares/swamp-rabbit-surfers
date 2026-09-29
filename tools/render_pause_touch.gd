# Renders the touch pause menu (every tab) to PNGs on a GPU machine, for phone-layout review.
# Run (window sized like the phone, e.g. 540x1200 portrait or 1200x540 landscape; the layout is dp-based):
#   godot --path game --resolution 540x1200 -s ../tools/render_pause_touch.gd -- --touch --out=/tmp/pause_p
extends SceneTree

func _initialize():
	var out := "/tmp/pause_touch"
	var size := Vector2i.ZERO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--size="):  # WxH: force a windowed phone-shaped window
			var wh := a.substr(7).split("x")
			size = Vector2i(int(wh[0]), int(wh[1]))
	FileAccess.open("user://save.json", FileAccess.WRITE).store_string(JSON.stringify({"bucks": 5, "owned": [], "found": []}))
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var t := 0
	while (main.menus == null or main.menus.title_ui == null) and t < 6000:
		await process_frame
		t += 1
	main.begin(false)
	for i in 240:
		await process_frame
	if size != Vector2i.ZERO:
		root.mode = Window.MODE_WINDOWED
		root.size = size
		for i in 30:
			await process_frame
	print("PAUSE size now %s" % root.size)
	main.menus.open_pause()
	for i in 20:
		await process_frame
	var pu: Control = main.menus.pause_ui
	print("PAUSE window=%s viewport=%s dp=%.2f" % [root.size, root.get_visible_rect().size, load("res://ui/touch_scroll.gd").dp(root)])
	for k in ["Game", "World", "Display", "Sound", "Controls"]:
		pu.find_child(k + "Tab", true, false).pressed.emit()
		for i in 6:
			await process_frame
		var bad_small := []
		for b in pu.find_children("*", "BaseButton", true, false):
			if b.is_visible_in_tree() and b.size.y < 48.0 * load("res://ui/touch_scroll.gd").dp(root) * 0.98:
				bad_small.append(b.name)
		print("PAUSE tab %s undersized buttons: %s" % [k, bad_small])
		root.get_texture().get_image().save_png("%s_%s.png" % [out, k])
	quit()
