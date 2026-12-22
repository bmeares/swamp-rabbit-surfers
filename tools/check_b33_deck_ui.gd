extends SceneTree
# b33 Steam Deck UI: every screen opened at 1280x800 with a simulated pad (Steam Input presents an Xbox pad).
# For each screen: a focused control inside it, D-pad traversal moves focus, B closes it, no text smaller than
# MIN_PX real pixels, nothing text-bearing clipped off the 16:10 screen.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b33_deck_ui.gd [-- --render] [-- --audit]
# --render (rendered run, e.g. on the Mac) saves stills to build/b33-qa/.
const OUT := "res://../build/b33-qa/"
const MIN_PX := 18.0   # smallest text on the Deck's 7" 1280x800 screen at the Deck default UI size
var failures := 0
var assertions := 0
var host: Node
var cui: Node
var render := false
var audit := false
var only: PackedStringArray = []

func check(ok: bool, text: String):
	assertions += 1
	print("B33_DECK ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 3):
	for i in n: await process_frame

# ControllerUI refreshes focus / fit / font floor every 0.15 s of real time; headless frames are much faster.
func settle(sec := 0.4):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

func pad(button: int, hold := 0):
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
		if pressed: for i in hold: await process_frame
	await process_frame

func stick(axis: int, v: float, n := 1):
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = v
	Input.parse_input_event(e)
	for i in n: await process_frame
	var z := InputEventJoypadMotion.new()
	z.device = 0
	z.axis = axis
	z.axis_value = 0.0
	Input.parse_input_event(z)
	await process_frame

func shot(name: String):
	if not render: return
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("B33_DECK STILL ", name)

# Real pixels per design unit for a control: canvas layer / container transform x window stretch.
func scale_of(c: CanvasItem) -> float:
	return root.get_final_transform().x.x * c.get_global_transform_with_canvas().x.length()

func _texts(n: Node, out: Array):
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is CanvasLayer and not n.visible: return
	if n is Control and n.modulate.a > 0.05:
		var t := ""
		if n is Label or n is Button or n is LineEdit: t = n.text
		elif n is RichTextLabel: t = n.get_parsed_text()
		if t.strip_edges() != "" and n.size.x > 1: out.append(n)
	for c in n.get_children(): _texts(c, out)

func font_px(c: Control) -> float:
	var key := "normal_font_size" if c is RichTextLabel else "font_size"
	return c.get_theme_font_size(key) * scale_of(c)

func in_scroll(c: Node, top: Node) -> bool:
	var p := c.get_parent()
	while p and p != top.get_parent():
		if p is ScrollContainer: return true
		p = p.get_parent()
	return false

# Font floor and clipping over one screen's subtree.
func measure(name: String, top: Node):
	var texts := []
	_texts(top, texts)
	var small := []
	var clipped := []
	var vis := root.get_visible_rect()
	var k := root.get_final_transform().x.x
	var real := Rect2(Vector2.ZERO, vis.size * k).grow(3)
	for c: Control in texts:
		var px := font_px(c)
		if px < MIN_PX - 0.01: small.append("%s(%.1f '%s')" % [c.name, px, String(c.text if not c is RichTextLabel else c.get_parsed_text()).left(24).replace("\n", " ")])
		if not in_scroll(c, top):
			var xf := c.get_global_transform_with_canvas()
			var r := Rect2(xf.origin * k, c.size * xf.get_scale() * k)
			if not real.encloses(r): clipped.append("%s(%s)" % [c.name, r])
	# b33 QA: a ScrollContainer with horizontal scrolling off lets wider content spill past its right edge (the
	# journal's mission log ran off the 16:10 screen); its text is exempt from the clip test above, so check the width.
	var wide := []
	for sc: ScrollContainer in top.find_children("*", "ScrollContainer", true, false) + ([top] if top is ScrollContainer else []):
		if not sc.is_visible_in_tree() or sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED: continue
		var sx := sc.get_global_transform_with_canvas()
		var sr := Rect2(sx.origin * k, sc.size * sx.get_scale() * k)
		if not real.encloses(sr):  # it takes its content's min width, so it grows off screen with it
			wide.append("%s(%s)" % [sc.get_parent().name, sr])
			if audit:
				for d: Control in sc.find_children("*", "Control", true, false):
					if d.get_combined_minimum_size().x > 470.0 and d.get_children().all(func(x): return not (x is Control and x.get_combined_minimum_size().x > 470.0)):
						print("  AUDIT wide ", d.get_path(), " ", d.get_class(), " min ", d.get_combined_minimum_size().x, " '", str(d.get("text")).left(60), "'")
	check(wide.is_empty(), "%s: scrolled content fits its width %s" % [name, " ".join(wide.slice(0, 4))])
	check(small.is_empty(), "%s: text at least %d px (%d labels) %s" % [name, MIN_PX, texts.size(), " ".join(small.slice(0, 6))])
	check(clipped.is_empty(), "%s: nothing clipped at 16:10 %s" % [name, " ".join(clipped.slice(0, 4))])
	if audit:
		for c: Control in texts: print("  AUDIT ", name, " ", c.get_class(), " ", c.name, " ", "%.1f" % font_px(c))

func focus_in(top: Node) -> Control:
	var f: Control = (top as Window).gui_get_focus_owner() if top is Window else root.gui_get_focus_owner()
	return f if f and (f == top or top.is_ancestor_of(f)) and f.is_visible_in_tree() else null

# The whole contract for one modal screen.
func screen_contract(name: String, open: Callable, closes := true, traverse := true):
	if not only.is_empty() and name not in only: return
	await open.call()
	await frames(4)
	await settle()
	var top: Node = cui.screen()
	check(top != null, name + ": opens as a controller screen")
	if top == null: return
	if audit: print("  AUDIT screen ", name, " = ", top.get_path())
	await shot(name)
	var f := focus_in(top)
	check(f != null, "%s: a control has focus (%s)" % [name, f.name if f else "none"])
	if f and traverse:
		var focusables: Array[Control] = []
		cui._focusables(top, focusables)
		if focusables.size() > 1:
			# Confirm buttons and the first two conversation replies sit side
			# by side. Down must never activate a same-row alternative.
			var horizontal := name == "pause_confirm"
			if name == "conversation":
				var rect := f.get_global_rect()
				for option in focusables:
					var other := option.get_global_rect()
					if other.position.x >= rect.end.x and absf(other.get_center().y-rect.get_center().y)<rect.size.y*.45:
						horizontal = true
			await pad(JOY_BUTTON_DPAD_RIGHT if horizontal else JOY_BUTTON_DPAD_DOWN)
			var g := focus_in(top)
			check(g != null and g != f, "%s: D-pad moves focus (%s -> %s)" % [name, f.name, g.name if g else "none"])
			await pad(JOY_BUTTON_DPAD_LEFT if horizontal else JOY_BUTTON_DPAD_UP)
			if horizontal: check(focus_in(top)==f, name+": Left returns to the first choice")
	if audit and host.content: print("  AUDIT quest log visible after ", name, ": ", host.content.log_panel.visible)
	measure(name, top)
	if closes:
		await pad(JOY_BUTTON_B)
		await frames(4)
		var still: bool = is_instance_valid(top) and cui.screen() == top
		check(not still, name + ": B backs out")

func run():
	render = "--render" in OS.get_cmdline_user_args()
	audit = "--audit" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	cui = root.get_node("ControllerUI")
	var UISIZE = load("res://ui/ui_size.gd")
	UISIZE.choose(root, "Large")   # the Deck default
	print("B33_DECK stretch ", root.get_final_transform().x.x, " visible ", root.get_visible_rect().size)
	cui.pad_active = true
	await frames(4)
	# --- title screens
	await screen_contract("title", func(): host.menus.show_title(), false)
	await screen_contract("title_settings", func():
		host.menus.title_ui.get_node("Menu/Settings").grab_focus()
		await pad(JOY_BUTTON_A))
	await screen_contract("slots", func(): host.menus.show_slots())
	await screen_contract("mode_choice", func(): host.menus.show_mode_choice(2))
	host._offline()
	await frames(2)
	host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.disable_3d = false
	await frames(10)
	var life = host.lifestyle
	# --- pause and its pages
	await screen_contract("pause", func(): host.menus.open_pause())
	await screen_contract("pause_confirm", func():
		host.menus.open_pause()
		await frames(2)
		host.menus.confirm_title())
	host.menus.close_pause()
	var ex = root.get_node("Interact").explore
	await screen_contract("journal", func():
		host.menus.open_pause()
		await frames(2)
		ex.open_page("Journal"))
	host.menus.close_pause()
	await screen_contract("postcards", func():
		host.menus.open_pause()
		await frames(2)
		ex.open_page("Postcards"))
	host.menus.close_pause()
	await frames(4)
	await screen_contract("wardrobe", func(): host.menus.open_wardrobe())
	await screen_contract("updates", func(): host.menus.open_updates())
	# --- world panels
	await screen_contract("store", func(): life.shop())
	await screen_contract("collection", func(): life.open_collection())
	await screen_contract("actions", func(): life.open_actions())
	await screen_contract("world_missions", func(): host.world_missions.open_board())
	await screen_contract("mission_help", func(): host.world_missions.open_help())
	await screen_contract("info_cards", func(): host.get_node("InfoCards").open_library())
	var vendors: Array = life.progression.vendors()
	if not vendors.is_empty():
		await screen_contract("vendor", func(): life.progression.open_vendor(vendors[0]))
	var npc_id: String = host.content.npcs.keys()[0]
	await screen_contract("conversation", func(): host.content.open_talk(npc_id))
	var rid: String = host.content.data.restaurants.keys()[0]
	await screen_contract("restaurant", func(): host.content.open_menu(rid))
	await screen_contract("travel", func(): host._travel_menu())
	var crowd := root.get_node_or_null("Crowd")
	if crowd and crowd.get("pedicab"):
		await screen_contract("bike_taxi", func(): crowd.pedicab.toggle_phone())
	if only.is_empty() or "extras" in only:
		await extras(life, ex)
	print("B33_DECK %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", assertions, failures])
	quit(1 if failures else 0)

func pause_page() -> String:
	for k in host.menus.TOUCH_TABS:
		var pg: Control = host.menus.pause_ui.find_child(k + "Page", true, false)
		if pg and pg.visible: return k
	return ""

# Non-modal overlays and the controller extras.
func extras(life, ex):
	var UISIZE = load("res://ui/ui_size.gd")
	check(not host.content.log_panel.visible, "D-pad inside menus never toggles the quest log")
	check(UISIZE.SIZES.Large == 1.2 and absf(root.get_final_transform().x.x - 1.2) < 0.01, "Deck default UI size is Large (x1.2 on 1280x800)")
	# LB / RB switch the pause tabs; the Display tab has the size option and it applies live.
	host.menus.open_pause()
	await settle()
	var p0 := pause_page()
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	var p1 := pause_page()
	check(p0 == "Game" and p1 == "World", "RB moves the pause menu to the next tab (%s -> %s)" % [p0, p1])
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(pause_page() == "Controls", "LB walks round to the last settings page (B is the way back to the ride)")
	var f := focus_in(host.menus.pause_ui)
	check(f != null and not String(f.name).ends_with("Tab"), "after a tab switch focus lands in the page (%s)" % (f.name if f else "none"))
	check(not host.map.visible, "LB in a menu never opens the map")
	var size_pick: OptionButton = host.menus.pause_ui.find_child("UiSize", true, false)
	check(size_pick != null and size_pick.get_item_text(size_pick.selected).begins_with("Large"), "Display tab: Text & menu size (Large selected)")
	if size_pick:
		size_pick.select(2)
		size_pick.item_selected.emit(2)
		await frames(2)
		check(absf(root.get_final_transform().x.x - 1.32) < 0.01, "choosing Larger rescales the UI live")
		UISIZE.choose(root, "Large")
		await frames(2)
	# Confirm panel: D-pad reaches "Save and return", B cancels back to the pause menu.
	host.menus.confirm_title()
	await settle()
	await pad(JOY_BUTTON_DPAD_RIGHT)
	var c: Node = cui.screen()
	f = focus_in(c) if c else null
	check(c != null and c.name == "Confirm" and f != null and f.name == "Ok", "D-pad reaches Save and return in the confirm panel")
	await pad(JOY_BUTTON_B)
	await settle(0.2)
	check(cui.screen() == host.menus.pause_ui and host.menus.pause_ui.get_node_or_null("Confirm") == null, "B cancels the confirm panel, the pause menu stays")
	host.menus.close_pause()
	await settle(0.2)
	# Collection tabs.
	life.open_collection()
	await settle()
	var t0: String = life.panel.tab
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(is_instance_valid(life.panel) and life.panel.tab != t0, "RB switches the collection tab (%s -> %s)" % [t0, life.panel.tab if is_instance_valid(life.panel) else "?"])
	life.close_panel()
	await settle(0.2)
	# The right stick scrolls a long page even while focus sits on a button.
	var long := ""
	for i in 40: long += "Line %d of a long Greenville page that has no buttons of its own to focus.\n" % i
	life.show_panel("A long page", long)
	life.button("Back", life.close_panel)
	await settle()
	var sc: ScrollContainer = cui.scroller(life.panel)
	var v0: int = sc.scroll_vertical if sc else -1
	var m := InputEventJoypadMotion.new()
	m.device = 0
	m.axis = JOY_AXIS_RIGHT_Y
	m.axis_value = 1.0
	Input.parse_input_event(m)
	await settle(0.35)
	m = m.duplicate()
	m.axis_value = 0.0
	Input.parse_input_event(m)
	await frames(2)
	check(sc != null and sc.scroll_vertical > v0 + 20, "right stick scrolls a long page (%d -> %d)" % [v0, sc.scroll_vertical if sc else -1])
	life.close_panel()
	await settle(0.2)
	# Info card overlay: View reads it (b40 UX: no buttons; a click / tap on the card reads it too).
	var info = host.get_node("InfoCards")
	var keep := {"free_play": host.save.get("free_play"), "quests": host.save.get("quests")}
	host.save.free_play = true
	host.save.quests = {}
	info.current = {"id": "b33", "title": "Falls Park", "body": "The Reedy River falls.", "source": ""}
	info.minimized = false
	info.elapsed = 0.0
	info._company = false  # a card waits while somebody to talk to stands beside her; here nobody does
	info._look_t = 60.0
	await frames(3)
	check(info.panel.visible and info.hint.text.contains("View"), "info card names View on a pad (b40: a buttonless notice, the hint line)")
	await pad(JOY_BUTTON_BACK)
	for k in keep:
		if keep[k] == null: host.save.erase(k)
		else: host.save[k] = keep[k]
	await frames(2)
	check(is_instance_valid(life.panel) and life.panel.title == "Falls Park", "View reads the info card on screen")
	life.close_panel()
	await settle(0.2)
	# HUD text.
	measure("hud", host.get_node("HUD"))
	# Map: hint bar, B closes.
	host.map.visible = true
	await settle()
	check(cui.screen() == host.map, "map: opens as a controller screen")
	await shot("map")
	var hints := []
	_texts(host.map.pad_ui, hints)
	var small := hints.filter(func(c): return font_px(c) < MIN_PX - 0.01).map(func(c): return "%s %.1f" % [c.name, font_px(c)])
	check(small.is_empty(), "map: hint bar and search text at least %d px %s" % [MIN_PX, small])
	await pad(JOY_BUTTON_B)
	await settle(0.2)
	check(not host.map.visible, "map: B closes")
	# Ride picker.
	var sel = load("res://ui/vehicle_selector.gd").new(host.me())
	root.add_child(sel)
	await frames(2)
	sel.open_selector([{"id": "walk", "available": true, "current": true}, {"id": "bike", "available": true, "current": false}])
	await frames(2)
	measure("ride_picker", sel)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(sel.selected == 1 and sel.buttons[1].has_theme_stylebox_override("normal"), "ride picker: D-pad moves the gold frame")
	await pad(JOY_BUTTON_B)
	check(not sel.is_open, "ride picker: B cancels")
	sel.queue_free()
	# Photo mode: readable key strip, B leaves.
	var ph = ex.photo
	if ph and ph.enter():
		await settle()
		await shot("photo")
		measure("photo_mode", ph.chrome)
		await pad(JOY_BUTTON_B)
		await settle(0.5)
		check(not ph.active, "photo mode: B leaves")
	if audit:
		var guide = host.lifestyle.guide if host.lifestyle else null
		if guide: measure("mission_guide(VISUAL, report)", guide)
