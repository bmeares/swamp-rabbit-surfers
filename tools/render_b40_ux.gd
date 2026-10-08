# b40 UX stills (Mac, Metal): New Game -> the opening -> gameplay. Frames over the first seconds (letterbox), one per
# opening line, then the follow camera after the scene. Logs the rider, Cameron's stand-in and the camera.
# Godot --path game -s res://../tools/render_b40_ux.gd -- <out_dir> [--levels=0,2] [--size=1280x800]
extends SceneTree
var out := "/tmp/srs_ux"
var n := 0
func _initialize(): call_deferred("run")
func shot(tag: String):
	if DisplayServer.get_name() == "headless":
		await process_frame
		print("RENDER_B40_UX ", tag, " (headless: no image)")
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null: return
	img.save_jpg("%s/%03d_%s.jpg" % [out, n, tag], 0.85)
	n += 1
	print("RENDER_B40_UX ", tag)
func info(host: Node, tag: String):
	var p: Node3D = host.me()
	if p == null: return
	var cam := root.get_viewport().get_camera_3d()
	var s := "UX_SPAWN %s rider=%s cam=%s" % [tag, p.global_position, cam.global_position if cam else Vector3.INF]
	if cam: s += " camdist=%.2f camdy=%.2f" % [cam.global_position.distance_to(p.global_position), cam.global_position.y - p.global_position.y]
	for c in host.get_children():
		if c is Node3D and c.name.begins_with("cutscene_"): s += " %s d=%.2f" % [c.name, c.global_position.distance_to(p.global_position)]
	for id in host.content.npcs:
		var q: Node3D = host.content.npcs[id]
		if is_instance_valid(q) and q.global_position.distance_to(p.global_position) < 4.0: s += " npc:%s d=%.2f" % [id, q.global_position.distance_to(p.global_position)]
	print(s)
func run():
	var levels := [0]
	var sz := Vector2i(1280, 800)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="): levels = Array(a.get_slice("=", 1).split(",")).map(func(x): return int(x))
		elif a.begins_with("--size="): sz = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("=", 1).get_slice("x", 1)))
		elif not a.begins_with("--"): out = a
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(sz)
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 10: await process_frame
	for lv in levels:
		host.menus.start_new_game(1 + lv, "story", lv, {})
		var t0 := Time.get_ticks_msec()
		var next := 0
		while Time.get_ticks_msec() - t0 < 6000:  # the first 6 s: letterbox + card beats
			if Time.get_ticks_msec() - t0 >= next:
				await shot("L%d_t%04d" % [lv, Time.get_ticks_msec() - t0])
				next += 400
			await process_frame
		var line := -2
		var calm := 0
		var deadline := Time.get_ticks_msec() + 240000
		while Time.get_ticks_msec() < deadline:
			host = current_scene
			var cs = host.get("cutscenes") if is_instance_valid(host) else null
			if cs and cs.active() and cs.phase == "cards" and cs.view:
				cs.view.advanced.emit()
			elif cs and cs.active() and cs.phase == "world" and cs.line_i != line:
				line = cs.line_i
				var tl := Time.get_ticks_msec()
				while Time.get_ticks_msec() - tl < 2600: await process_frame
				info(host, "L%d_line%d" % [lv, line])
				await shot("L%d_line%d" % [lv, line])
				if cs.view:
					cs.view.finish_typing()
					cs.view.advanced.emit()
			elif is_instance_valid(host) and host.get("world_ready") and not host.begin_pending and host.me() and not (cs and cs.active()):
				calm += 1
				if calm > 120 or line >= 0: break
			await process_frame
		for k in [0.3, 1.2, 3.0]:
			var tk := Time.get_ticks_msec()
			while Time.get_ticks_msec() - tk < 1000 * (k if k < 1 else k - 0.3): await process_frame
			info(host, "L%d_after%.1f" % [lv, k])
			await shot("L%d_after%.1f" % [lv, k])
		if lv == levels[0]: await ui_tour(host)
		host.to_title()
		for i in 20: await process_frame
		host = current_scene
	print("RENDER_B40_UX DONE")
	quit()

# The b40 UX screens in play: the objective line after the card's peek, the pause Game tab, the Scrapbook tabs and
# Settings -> Controls (accessibility).
func ui_tour(host: Node):
	var g = host.lifestyle.guide
	g.peek_t = g.PEEK_S + 0.1
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1800: await process_frame
	await shot("ui_objective_line")
	g.on_quest_log()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900: await process_frame
	await shot("ui_card_repeek")
	host.menus.open_pause()
	for i in 8: await process_frame
	await shot("ui_pause_game")
	var sb: Control = host.menus.open_scrapbook()
	if sb:
		for k in sb.TABS:
			sb.show_tab(k)
			for i in 8: await process_frame
			await shot("ui_scrapbook_" + k.replace(" ", "_").to_lower())
		sb.close_book()
	var ct: Button = host.menus.pause_ui.find_child("ControlsTab", true, false)
	if ct:
		ct.pressed.emit()
		for i in 6: await process_frame
		var a: Control = host.menus.pause_ui.find_child("ColorBlind", true, false)
		if a: a.grab_focus()
		for i in 6: await process_frame
		await shot("ui_settings_controls")
		var rb: Control = host.menus.open_rebind()
		for i in 8: await process_frame
		await shot("ui_rebind")
		if rb: rb.close()
	host.menus.close_pause()
	for i in 4: await process_frame
