# b40 UX probe: the new-game Wardrobe at many sizes. Prints the arrangement and whether Start is on screen.
# godot --headless -s tools/probe_b40_wardrobe.gd [-- --touch] [-- --render=<dir>]
extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var touch := "--touch" in OS.get_cmdline_user_args()
	var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--render="): out = a.get_slice("=", 1)
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 5: await process_frame
	var cases: Array = [["deck_large", 1280, 800, 1.2], ["deck_std", 1280, 800, 1.0], ["deck_larger", 1280, 800, 1.32], ["720p", 1280, 720, 1.0],
		["1080p", 1920, 1080, 1.0], ["1080p_larger", 1920, 1080, 1.32], ["small_800x500", 800, 500, 1.0], ["small_640x400", 640, 400, 1.32],
		["phone_land", 2400, 1080, 1.15], ["phone_land_larger", 2400, 1080, 1.15 * 1.32], ["phone_port", 1080, 2400, 1.15], ["ultrawide", 2560, 1080, 1.0]]
	var bad := 0
	for c in cases:
		if out != "":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(c[1], c[2]))
		root.size = Vector2i(c[1], c[2])
		root.content_scale_factor = c[3]
		for i in 3: await process_frame
		host.menus._new_game_wardrobe(1, "story", 0)
		for i in 6: await process_frame
		var w: Control = host.menus.get_node("Wardrobe")
		var vis := root.get_visible_rect()
		var start: Control = w.find_child("Start", true, false)
		var sr := start.get_global_rect()
		var pr: Rect2 = w.panel.get_global_rect()
		var on := vis.grow(0.5).encloses(sr) and vis.grow(0.5).encloses(pr)
		var scrolls: bool = w.rows_box.size.y > w.scroll.size.y + 1.0
		var nx: Control = w.rows.outfit.buttons[1]
		var clipped: bool = not w.scroll.get_global_rect().grow(1.0).encloses(nx.get_global_rect())
		if clipped: print("WARDROBE   clipped: next=%s scroll=%s rows=%s panel_min=%s" % [nx.get_global_rect(), w.scroll.get_global_rect(), w.rows_box.get_combined_minimum_size(), w.panel.get_combined_minimum_size()])
		if clipped: print("WARDROBE   hbox=%s min=%s box=%s boxmin=%s namemin=%s rows_size=%s rows_pos=%s" % [nx.get_parent().get_global_rect(), nx.get_parent().get_combined_minimum_size(), w.rows.outfit.box.get_global_rect(), w.rows.outfit.box.get_combined_minimum_size(), w.rows.outfit.name.get_combined_minimum_size(), w.rows_box.size, w.rows_box.get_global_rect().position])
		if not on or scrolls or clipped: bad += 1
		print("WARDROBE %-18s vis=%s mode=%s dp=%.2f panel=%s start=%s on_screen=%s scrolls=%s (rows %.0f / view %.0f)" % [c[0], vis.size, w.arrangement, w.dp, pr, sr, on, scrolls, w.rows_box.size.y, w.scroll.size.y])
		if out != "":
			for i in 20: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out + "/wardrobe_%s%s.jpg" % [c[0], "_touch" if touch else ""], 0.86)
		w.back()
		for i in 3: await process_frame
	print("WARDROBE DONE bad=%d" % bad)
	quit()
