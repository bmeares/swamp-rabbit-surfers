extends SceneTree
# b93 UI jank audit: walks the Story game's screens and HUD states and saves a still of each (software renderer under Xvfb):
#   python3 tools/render_b93_cup_ui.py render_b93_ui_jank.gd build/b93/ui-jank/after/1280x800 --display=:211 --resolution=1280x800
#   python3 tools/render_b93_cup_ui.py render_b93_ui_jank.gd build/b93/ui-jank/after/phone --display=:212 --resolution=1600x720 -- --touch
#   ... -- --only=title,pause   (a comma list of state names)
# Every still is named <nn>-<state>.png. Layout / readability evidence only, never frame-rate evidence.
var host: Node
var out := ""
var only: PackedStringArray = []
var n := 0
var cui: Node

func _initialize(): call_deferred("run")
func frames(k := 3):
	for i in k: await process_frame
func settle(sec := 0.4):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()

func want(name: String) -> bool:
	return only.is_empty() or name in only or name.get_slice("-", 0) in only

func shot(name: String, wait := 0.6):
	n += 1
	if not want(name): return
	await settle(wait)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("%02d-%s.png" % [n, name]))
	print("B93UI_SHOT ", name)

func pad(button: int):
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0; e.button_index = button; e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
	await process_frame

func close_all():
	for i in 4:  # B backs out of whatever controller screen is up (talk, menus, travel ...), like a player would
		if cui == null or cui.screen() == null: break
		await pad(JOY_BUTTON_B)
		await frames(3)
	if is_instance_valid(host.menus.wardrobe_ui): host.menus.wardrobe_ui.finish()
	var life = host.lifestyle
	if life and is_instance_valid(life.panel): life.close_panel()
	if host.map and host.map.visible: host.map.visible = false
	if host.menus.pause_ui: host.menus.close_pause()
	await frames(4)

func run():
	var touch := "--touch" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var win := Vector2i(1280, 800)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="): win = Vector2i(int(arg.trim_prefix("--size=").get_slice("x", 0)), int(arg.trim_prefix("--size=").get_slice("x", 1)))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(win)
	root.size = win
	load("res://world/env.gd").save_quality("Basic")
	if "--before" in OS.get_cmdline_user_args():  # baseline stills: the b93 symbol fallbacks taken off again
		var U = load("res://ui/ui_fonts.gd"); U.install()
		for f in U._held + [ThemeDB.fallback_font]: f.fallbacks = []
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://b93-ui-jank.json"
	root.add_child(host)
	await frames(4)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(win)
	root.size = win
	await frames(4)
	cui = root.get_node_or_null("ControllerUI")
	if cui: cui.pad_active = not touch
	print("B93UI size ", win, " touch ", touch, " stretch ", root.get_final_transform().x.x, " visible ", root.get_visible_rect().size)
	# --- title and its panels (no saves: the empty state)
	host.menus.show_title()
	await shot("title", 1.0)
	var sets: Control = host.menus.title_ui.get_node_or_null("SettingsPanel")
	if sets:
		sets.visible = true
		await shot("title-settings")
		var sc: ScrollContainer = sets.find_children("*", "ScrollContainer", true, false)[0] if not sets.find_children("*", "ScrollContainer", true, false).is_empty() else null
		if sc:
			sc.scroll_vertical = 100000
			await shot("title-settings-end")
		sets.visible = false
	host.menus.show_slots(true)
	await shot("title-slots-new")
	host.menus.show_title()
	await frames(3)
	host.menus.show_mode_choice(1)
	await shot("title-mode")
	host.menus.show_title()
	await frames(3)
	if host.menus.has_method("show_difficulty"):
		host.menus.show_difficulty(1)
		await shot("title-difficulty")
		host.menus.show_title()
		await frames(3)
	host.menus.show_friends()
	await shot("title-friends")
	host.menus.show_title()
	await frames(3)
	host.menus.show_join_friend()
	await shot("title-join")
	host.menus.show_title()
	await frames(3)
	host.menus.show_play_here()
	await shot("title-playhere")
	host.menus.show_title()
	await frames(3)
	host.menus.open_updates()
	await shot("title-updates")
	var gu := root.get_node_or_null("GameUpdate")
	if gu and gu.has_method("close_menu"): gu.close_menu()
	await frames(3)
	# --- loading cover
	var l: Control = host.menus.show_loading()
	await shot("loading", 1.0)
	if is_instance_valid(l): l.queue_free()
	# --- into the world
	host.menus.show_title()
	await frames(2)
	host.save.free_play = false; host.save.new_slot = false
	host.save.owned = ["bike", "scooter", "skates", "longboard", "ebike", "bmx"]; host.save.bucks = 1250
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	var life = host.lifestyle
	if life and life.director: life.director.set_process(false)
	var ev := root.get_node_or_null("Events")
	if ev: ev.active = []
	await settle(2.0)
	await shot("hud-foot", 1.0)
	var me = host.me()
	for mode in ["bike", "scooter", "skates", "longboard", "ebike"]:
		if me.has_method("set_mode"): me.set_mode(mode)
		else: me.mode = mode
		await shot("hud-" + mode, 0.8)
	me.mode = "walk"
	if me.get("stamina") != null:
		me.stamina = 0.35
		me.sprinting = true if me.get("sprinting") != null else null
		await shot("hud-sprint", 0.3)
	# HUD toasts / banners
	var hud = host.get_node_or_null("HUD")
	var prog = life.progression if life else null
	if prog and prog.has_method("toast"):
		prog.toast("Bike unlocked!", "★ Ride it from the Wheels menu ★")
		await shot("hud-toast", 0.5)
	var sec = null
	for c in host.get_children():
		if c.get_script() and str(c.get_script().resource_path).ends_with("explore/secrets.gd"): sec = c
	if sec and sec.has_method("toast"):
		sec.toast("Hidden spot", "The Old Mill Race", "A quiet bend where the mill wheel once turned.")
		await shot("hud-hidden-spot", 0.8)
	if hud and hud.has_method("show_card"):
		hud.show_card("Falls Park on the Reedy", "Downtown Greenville")
		await shot("hud-place-card", 0.8)
	# onboarding tips
	var guide = life.get("guide") if life else null
	var ob = guide.get("onboarding") if guide else null
	if ob and ob.has_method("start_tips"):
		ob.start_tips()
		await shot("hud-onboarding", 0.8)
		for i in 3:
			ob.index = mini(ob.index + 1, ob.tips.size() - 1); ob._render()
			await shot("hud-onboarding-%d" % (i + 2), 0.3)
		ob.skip()
	# --- pause and every tab / sub-page
	host.menus.open_pause()
	await shot("pause")
	var tabs: Array = host.menus.get("TOUCH_TABS") if host.menus.get("TOUCH_TABS") else []
	for k in tabs:
		var tab: Control = host.menus.pause_ui.find_child(k + "Tab", true, false)
		if tab is BaseButton:
			tab.pressed.emit()
			await shot("pause-" + str(k).to_lower(), 0.4)
			var sc2: Array = host.menus.pause_ui.find_children("*", "ScrollContainer", true, false).filter(func(s): return s.is_visible_in_tree())
			if not sc2.is_empty() and sc2[0].get_v_scroll_bar().max_value > sc2[0].size.y + 20:
				sc2[0].scroll_vertical = 100000
				await shot("pause-" + str(k).to_lower() + "-end", 0.3)
	host.menus.confirm_title()
	await shot("pause-confirm")
	host.menus.close_pause()
	await frames(3)
	var ex = root.get_node("Interact").explore
	for page in ["Journal", "Postcards", "Photo requests", "Info cards", "Collection"]:
		host.menus.open_pause(); await frames(2)
		host.menus.open_scrapbook(page)
		await shot("scrapbook-" + page.to_lower().replace(" ", "-"))
		host.menus.close_pause(); await frames(3)
	host.menus.open_pause(); await frames(2)
	var rb = host.menus.open_rebind()
	await shot("pause-rebind")
	host.menus.close_pause(); await frames(3)
	host.menus.open_wardrobe()
	await shot("wardrobe", 1.0)
	if is_instance_valid(host.menus.wardrobe_ui): host.menus.wardrobe_ui.finish()
	await frames(4)
	await close_all()
	# --- world panels
	life.shop(); await shot("store", 0.8)
	await close_all()
	life.open_collection(); await shot("collection")
	await close_all()
	life.open_actions(); await shot("actions")
	await close_all()
	host.world_missions.open_board(); await shot("world-missions")
	await close_all()
	host.world_missions.open_help(); await shot("mission-help")
	await close_all()
	host.get_node("InfoCards").open_library(); await shot("info-library")
	await close_all()
	var vendors: Array = life.progression.vendors()
	if not vendors.is_empty():
		life.progression.open_vendor(vendors[0]); await shot("vendor")
		await close_all()
	var npc_id: String = host.content.npcs.keys()[0]
	host.content.open_talk(npc_id); await shot("talk", 1.0)
	await close_all()
	var rid: String = host.content.data.restaurants.keys()[0]
	host.content.open_menu(rid); await shot("restaurant")
	await close_all()
	host._travel_menu(); await shot("travel")
	await close_all()
	var crowd := root.get_node_or_null("Crowd")
	if crowd and crowd.get("pedicab"):
		crowd.pedicab.toggle_phone(); await shot("bike-taxi")
		crowd.pedicab.toggle_phone(); await frames(3)
	await close_all()
	# reward panels: chapter complete with a bike prize + souvenir, and the mission-complete card
	var q: Dictionary = host.content.data.quests.values()[0].duplicate(true) if host.content.data.get("quests") is Dictionary else {}
	if q.is_empty() and host.content.get("quests") is Dictionary: q = host.content.quests.values()[0].duplicate(true)
	if not q.is_empty():
		q.souvenir = {"name": "Falls Park pin", "description": "A little enamel pin of the Liberty Bridge."}
		life._show_reward(q, "bike"); await shot("reward-chapter", 1.2)
		await close_all()
	var mc = host.content.victory()
	if mc and mc.has_method("celebrate"):
		mc.celebrate({"id": "ui", "title": "A Ride for Everyone", "kicker": "", "bucks": 150, "rewards": ["Bike unlocked", "Friendship +1"]})
		await shot("mission-complete", 1.5)
		mc.dismiss(); await frames(3)
	# --- map
	host.map.visible = true
	await shot("map", 1.0)
	if host.map.has_method("open_at"):
		host.map.open_at(Vector2.ZERO, 2.0); await shot("map-zoomed", 0.8)
	host.map.visible = false
	await frames(3)
	# --- photo mode
	var ph = ex.photo
	await close_all()
	await settle(0.5)
	print("B93UI photo can_enter ", ph.can_enter() if ph else "none", " screen ", cui.screen() if cui else null)
	if ph and ph.enter():
		await shot("photo", 1.0)
		ph.exit(true); await frames(3)
	# --- conversation done; dialogue question / cutscene caption
	var cp = load("res://ui/cutscene_player.gd").new()
	root.add_child(cp)
	await frames(3)
	if cp and cp.has_method("show_line"):
		cp.visible = true
		cp.set_letterbox(true)
		cp.show_line("Mike", "mike", "Grab a slice, then ride the trail with me. Greenville looks best from a bike seat.")
		cp.finish_typing()
		await shot("cutscene-line", 0.8)
		cp.show_wait(cp.skip_prompt())
		await shot("cutscene-skip", 0.5)
		cp.queue_free()
	print("B93UI done ", n)
	quit(0)
