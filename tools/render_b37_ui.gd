extends SceneTree
# b37 UI stills (Mac, Metal): Reedy Rides at Deck / phone / tablet sizes (a price, a short-funds price, a locked and an
# owned item), the pause Game tab, and Steve's concert in progress.
#   Godot --path game --rendering-driver metal -s res://../tools/render_b37_ui.gd -- --render --out=/abs/dir [--touch]
# --touch uses the phone layouts (dp-scaled); without it, desktop / Deck. Headless it only runs the geometry checks.
var host: Node
var out := ""
var touch := false
var render := false
var fails := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	print("B37UI ", "PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

func frames(n := 3):
	for i in n: await process_frame

func shot(name: String):
	if not render: return
	await frames(8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B37UI STILL ", name)

func inside(r: Rect2, vis: Rect2) -> bool:
	return r.position.x >= vis.position.x - 1.0 and r.position.y >= vis.position.y - 1.0 and r.end.x <= vis.end.x + 1.0 and r.end.y <= vis.end.y + 1.0

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--touch": touch = true
		if a == "--render": render = true
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if render: DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(1)
	host._offline()
	await frames(1)
	host.menus.hide_title()
	host.save.free_play = false
	host.SAVE = "user://b37_ui_shots.json"
	await frames(10)
	var life = host.lifestyle
	host.save.bucks = 180
	host.save.owned = []
	var base := root.content_scale_factor
	var cases := [["phone_portrait_720x1600", Vector2i(720, 1600), 1.15], ["phone_landscape_2340x1080", Vector2i(2340, 1080), 1.15], ["tablet_2048x1536", Vector2i(2048, 1536), 1.15]] if touch else [["deck_1280x800", Vector2i(1280, 800), 1.2], ["desktop_1920x1080", Vector2i(1920, 1080), 1.0]]
	var suffix := "_touch" if touch else ""
	for c in cases:
		if render: DisplayServer.window_set_size(c[1])
		root.size = c[1]
		root.content_scale_factor = base * float(c[2])
		await frames(3)
		var vis := root.get_visible_rect()
		var tag := str(c[0])
		# --- Reedy Rides
		life.shop()
		await frames(4)
		var store: Control = life.panel
		check(store != null and store.name == "ReedyRides", tag + ": store opens")
		check(store.balance.text == "180", tag + ": balance shows 180 (" + store.balance.text + ")")
		check(inside(store.get_node("BalanceChip").get_global_rect(), vis) if store.has_node("BalanceChip") else store.find_child("BalanceChip", true, false) != null, tag + ": balance chip on screen")
		var chip: Control = store.find_child("BalanceChip", true, false)
		check(chip.get_global_rect().position.x < vis.size.x * .25, tag + ": balance chip is top left")
		await shot("store_%s_%s%s" % [tag, "01_price", suffix])
		# unaffordable
		var pricey := -1
		for i in store.items.size():
			if int(store.items[i].price) > 180 and store.life.progression.lock_reason(store.items[i]) == "": pricey = i; break
		if pricey >= 0:
			store.index = pricey
			store.refresh()
			await frames(3)
			check(store.tag.kind == "price" and not store.tag.ok, tag + ": short-funds tag says need more (" + store.tag.text + ")")
			await shot("store_%s_%s%s" % [tag, "02_short", suffix])
		# locked
		var found := false
		for cat in ["Rides", "Gear", "Ride kit", "Accessories", "Clothing"]:
			store.category = cat
			store.index = 0
			store.refresh()
			for i in store.items.size():
				var it: Dictionary = store.items[i]
				if it.kind != "decor" and it.kind != "ear" and store.life.progression.lock_reason(it) != "" and it.id not in host.save.owned:
					store.index = i
					store.refresh()
					found = true
					break
			if found: break
		await frames(3)
		check(found and store.tag.kind == "locked", tag + ": a locked item shows the lock tag (" + store.tag.text + " / " + store.detail.text.get_slice("\n", 0) + ")")
		for k in [store.tag, store.detail, store.purchase]:
			check(inside(k.get_global_rect(), vis), tag + ": " + str(k.name) + " inside the screen")
		await shot("store_%s_%s%s" % [tag, "03_locked", suffix])
		life.close_panel()
		await frames(2)
		# --- pause menu, Game tab
		host.menus.open_pause()
		await frames(6)
		var pu: Control = host.menus.pause_ui
		var game_page: Control = pu.find_child("GamePage", true, false)
		var scroll: Control = pu.find_child("TouchScroll", true, false)
		var bad := []
		for b in game_page.find_children("*", "Button", true, false):
			if b.size.x < 60: bad.append(b.name)
		check(bad.is_empty(), tag + ": every Game-tab button is wide enough " + str(bad))
		check(game_page.find_children("*", "Button", true, false).all(func(b): return b.icon != null), tag + ": every Game-tab button has an icon")
		print("B37UI ", tag, " Game page height ", game_page.size.y, " scroll viewport ", scroll.size.y)
		await shot("pause_%s_game%s" % [tag, suffix])
		for k in ["World", "Display", "Sound", "Controls"]:
			pu.find_child(k + "Tab", true, false).pressed.emit()
			await frames(3)
		pu.find_child("GameTab", true, false).pressed.emit()
		await frames(2)
		host.menus.close_pause()
		await frames(2)
		# --- Collection title (the b36 portrait-phone fix shipped untested)
		life.open_collection()
		await frames(5)
		var cs: Control = life.panel
		var ttl: Label = cs.title
		check(ttl.get_visible_line_count() == ttl.get_line_count() and inside(ttl.get_global_rect(), vis), tag + ": Collection title shows in full over %d line(s) (%s)" % [ttl.get_line_count(), ttl.text])
		check(inside(cs.get_global_rect(), vis), tag + ": Collection inside the screen")
		await shot("collection_%s%s" % [tag, suffix])
		life.close_panel()
		await frames(2)
		# --- Steve's concert in progress
		host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
		life.start_story_concert("q_steve_concert")
		await frames(10)
		var ui = life.panel
		if ui and ui.name == "ConcertTrack":
			ui.set_process(false)
			life.set_process(false)
			var now: float = float(ui.notes[10].t) - 1.0
			life.concert_time = now
			ui.next_miss = 0
			ui.combo = 18
			ui.points = 2340
			ui.energy = 70
			ui.feedback = "Perfect!"
			ui.feedback_until = now + 5.0
			ui.held = {}
			ui.strike(0)
			life.concert_time = now
			ui.combo = 18
			ui.queue_redraw()
			await frames(2)
			ui.queue_redraw()
			await shot("concert_%s%s" % [tag, suffix])
			for b in ui.lane_buttons: check(inside(b.get_global_rect(), vis), tag + ": concert lane button on screen")
			check(inside(ui.encore.get_global_rect(), vis) and inside(ui.back.get_global_rect(), vis), tag + ": encore and exit on screen (encore %s back %s vis %s)" % [ui.encore.get_global_rect(), ui.back.get_global_rect(), vis])
			life.end_story_concert()
			life.close_panel()
		await frames(3)
	print("B37UI done fails=", fails)
	quit(1 if fails > 0 else 0)
