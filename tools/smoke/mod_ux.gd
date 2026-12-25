extends RefCounted
# b40 UX (docs/CHECKPOINT-b40-ux.md): the objective line (for some seconds, never beside the card, hidden in the pause menu,
# placed by the overlap arbiter), J / D-pad up shows the card, the info card is a passive notice (no buttons), the
# pause Game tab is down to ~10 buttons with one Scrapbook, and the Scrapbook's five tabs open and close.

var s
var host: Node

func run(smoke) -> void:
	s = smoke
	host = s.host
	var LAYOUT: Script = load("res://ui/ui_layout.gd")
	s.fresh_story_save()
	host.save["mission_guidance_hidden"] = false
	var ob = host.lifestyle.guide.onboarding
	ob.auto_check = false
	ob.stage = ""
	s.c.start_quest("q_mike_pizza")
	var g = host.lifestyle.guide
	var mission_summary: String = s.c.mission_text()
	var mission_key: String = g._objective_key(mission_summary)
	s.root.size = Vector2i(1280, 800)
	g.peek()
	# The prior module's card can still be visible. Wait for this objective's
	# refresh and automatic peek before advancing its timer to test the fade.
	var peeked: bool = await s.until(func(): return g.objective_key == mission_key and g.summary == mission_summary and g.card.text != "" and g.panel.visible and g.panel.modulate.a > 0.9 and not g.obj_panel.visible, 3.0)
	s.check(peeked, "objective: the mission card peeks first, no line under it")
	g.peek_t = g.PEEK_S + 0.1
	g.tell()
	var up: bool = await s.until(func(): return g.obj_panel.visible and g.obj_panel.modulate.a > 0.9, 4.0)
	s.check(up and not g.panel.visible and g.obj_line.text != "", "objective: one line once the card has faded (%s)" % g.obj_line.text)
	var vr: Rect2 = s.root.get_visible_rect()
	var r: Rect2 = g.obj_panel.get_global_rect()
	s.check(vr.encloses(r) and r.size.y < 60.0 and r.position.y < vr.size.y * 0.3, "objective: a short line at the top (%s)" % r)
	var bad := []
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and e.c != g.obj_panel and LAYOUT.showing(e.c) and not LAYOUT.held(e.c) and e.c.get_global_rect().grow(-1.0).intersects(r): bad.append(str(e.c.name))
	s.check(bad.is_empty(), "objective: overlaps no other HUD panel%s" % s.list(bad))
	g.line_t = g.LINE_S
	s.check(await s.until(func(): return not g.obj_panel.visible, 3.0), "objective: the line goes again when it has been read")
	s.check(g.on_quest_log(), "J / D-pad up: re-peeks the card in a story")
	var hud_now: Node = host.get_node("HUD")
	var back: bool = await s.until(func(): return g.panel.visible and g.panel.modulate.a > 0.5 and not g.obj_panel.visible and hud_now.card.modulate.a > 0.5 and hud_now.clock.modulate.a > 0.5, 3.0)
	s.check(back, "J / D-pad up: the card with the clock and the balance, the line steps aside")
	# info card: a passive notice
	var info = host.get_node("InfoCards")
	info.dismiss()
	info.state().hidden = false
	var bt: Array = info.panel.find_children("*", "Button", true, false)
	s.check(bt.is_empty() and info.hint != null, "info card: no buttons on the notice, one hint line")
	# pause: Game tab button count, Scrapbook
	host.menus.open_pause()
	await s.frames(4)
	var pu: Control = host.menus.pause_ui
	s.check(not g.obj_panel.visible, "objective: hidden under the pause menu")
	var game_btns := 0
	for gr in pu.find_children("*", "GridContainer", true, false):
		var prev: Node = gr.get_parent().get_child(gr.get_index() - 1) if gr.get_index() > 0 else null
		if gr.is_visible_in_tree() and prev and str(prev.name).ends_with("Section"): game_btns += gr.get_children().filter(func(b): return b is Button).size()
	s.check(game_btns <= 12 and pu.find_child("GameToolsButton", true, false) != null and pu.find_child("ScrapbookButton", true, false) != null and pu.find_child("JournalButton", true, false) == null,
		"pause Game tab: %d buttons, one Scrapbook and Game tools" % game_btns)
	var controls: Node=pu.find_child("ControlsPage",true,false)
	var steering: Node=controls.find_child("LeftStickSensitivity",true,false)
	var camera: Node=controls.find_child("CameraSensitivity",true,false)
	s.check(steering is HSlider and camera is HSlider,"pause Controls contains both controller sensitivity sliders")
	var separate: Node=controls.find_child("SeparateCamera",true,false)
	s.check(separate is CheckButton and separate.button_pressed==preload("res://player/feel_prefs.gd").separate_camera(),"Controls exposes the live separate-camera preference")
	s.check(preload("res://ui/touch_controls.gd").wanted() or pu.find_child("TouchLookSensitivity",true,false)==null,"desktop settings omit touch-only sensitivity")
	pu.find_child("ControlsTab",true,false).pressed.emit();await s.frames(2)
	s.check(steering!=null and camera!=null and steering.is_visible_in_tree() and camera.is_visible_in_tree(),"selecting Controls reveals steering and camera sensitivity")
	pu.find_child("GameTab",true,false).pressed.emit();await s.frames(1)
	var sb: Control = host.menus.open_scrapbook()
	await s.frames(3)
	if s.check(sb != null and sb.is_visible_in_tree(), "scrapbook: opens over the pause menu"):
		var want: String = load("res://ui/map_screen.gd").whats_on_text(s.root.get_tree()) if s.root.has_node("Events") else ""
		var won: Label = sb.find_child("WhatsOn", true, false)
		s.check((want == "" and (won == null or not won.visible)) or (won != null and won.visible and won.text == want), "scrapbook: the events \"what's on\" line (%s)" % want.replace("\n", " / "))
		var ok := []
		for k in sb.TABS:
			sb.show_tab(k)
			await s.frames(2)
			if is_instance_valid(sb.current) and sb.current.is_visible_in_tree() and vr.grow(1.0).encloses(sb.get_global_rect()): ok.append(k)
		s.check(ok.size() == sb.TABS.size(), "scrapbook: every tab shows inside the screen (%s)" % ", ".join(ok))
		s.check(s.root.get_node("ControllerUI").screen() == sb, "scrapbook: owns the pad focus (B closes it)")
		s.root.get_node("ControllerUI").back()
		await s.frames(2)
		s.check(not is_instance_valid(sb) or sb.is_queued_for_deletion() or not sb.is_inside_tree(), "scrapbook: B closes it")
	host.menus.close_pause()
	await s.frames(2)
	var map = host.map
	var controller = s.root.get_node("ControllerUI")
	var was_touch: bool = map._mobile
	var was_pad: bool = controller.pad_active
	var was_device: int = controller._menu_device
	var was_host_device: int = Engine.get_meta("coop_host_device", -1)
	var prompts: Script = load("res://ui/input_prompts.gd")
	var was_prompt: String = prompts.last_device
	var hud: Node = host.get_node("HUD")
	var was_hud_device: String = hud.device
	map._mobile = true
	map.focus = Vector2.ZERO
	map.show()
	# Exercise the opening-frame race: do not process a frame before the first axis.
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y]:
		var start: Vector2 = map.center()
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis
		motion.axis_value = 0.8
		Input.parse_input_event(motion)
		Input.flush_buffered_events()
		await s.frames(4)
		var panned: bool = map.center().distance_to(start) > 0.1
		if not (map.pad_ui.visible and panned):
			print("MAP_UX_STATE axis=", axis, " hints=", map.pad_ui.visible, " pad=", controller.pad_active, " axes=", map._pad_axes, " center=", map.center(), " before=", start)
		s.check(map.pad_ui.visible and panned, "touchscreen map: joystick %d pans with controller hints" % axis)
		motion.axis_value = 0.0
		Input.parse_input_event(motion)
		Input.flush_buffered_events()
		await s.frames(2)
	map.hide()
	map._mobile = was_touch
	controller.pad_active = was_pad
	controller._menu_device = was_device
	prompts.last_device = was_prompt
	hud.device = was_hud_device
	if was_host_device < 0 and Engine.has_meta("coop_host_device"):
		host.coop._widen_p1()
		Engine.remove_meta("coop_host_device")
	host.save.quests = {}
	host.save.erase("tracked_world_mission")
	s.c.REEDY.begin(s.c, "q_mike_pizza", "bike")
	var shop_hint: bool = await s.until(func(): return g.objective_text().contains("Pause → Reedy Rides · Shop") and not g.target.is_finite(), 3.0)
	s.check(shop_hint and g.road.path.is_empty() and not g.navigation.visible, "Reedy Rides: the reminder points to the pause shortcut and clears the route (%s)" % g.objective_text())
	host.menus.open_pause()
	await s.frames(4)
	var shortcut: Button = host.menus.pause_ui.find_child("ReedyRidesButton", true, false)
	var rider: Node3D = host.me()
	var before := rider.global_transform
	if shortcut: shortcut.pressed.emit()
	var store: Node = host.lifestyle.panel
	s.check(store != null and store.name == "ReedyRides" and store.category == "Gear" and not s.c.REEDY.due(s.c) \
		and not host.travel_pending and rider.global_transform.is_equal_approx(before), "Reedy Rides: the pause shortcut opens Gear in place and clears the reminder")
	host.lifestyle.close_panel()
