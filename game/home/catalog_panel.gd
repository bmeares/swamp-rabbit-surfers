extends PanelContainer
# b36 HOME: the Cottage Catalog, a stand by the cottage door (docs/CHECKPOINT-b36-home.md). lifestyle.panel while open
# ControllerUI handles focus, B / Esc closes, and LB / RB switches tabs. Purchases use the main Reedy Rides shop.
var home: Node
var tab := "Storage"
var sel := ""
var dp := 1.0
var tabs_row: HBoxContainer
var list: VBoxContainer
var scroll: ScrollContainer
var detail_scroll: ScrollContainer
var body: BoxContainer
var left: VBoxContainer
var preview_box: SubViewportContainer
var title_l: Label
var _detail_id := ""
var _layout_pending := false
var detail: VBoxContainer
var name_l: Label
var desc_l: Label
var price_l: Label
var place_b: Button
var bucks_l: Label
var hint_l: Label
var viewport: SubViewport
var cam: Camera3D
var model: Node3D
var preview_controls: RefCounted
var _t := 0.0
const TABS := ["Storage", "Mail", "Room", "Rating", "Shop"]   # b40: Mail (letters from the cast)

func _ready():
	name = "CottageCatalog"
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = home.main.menus.touch_theme(dp)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("10251efa")
	sb.border_color = Color("e4bc75")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16 * dp)
	add_theme_stylebox_override("panel", sb)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10 * dp)
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var t := Label.new()
	title_l = t
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.text = "Cottage Catalog"
	t.theme_type_variation = "Heading"
	t.add_theme_font_size_override("font_size", int(26 * dp))
	head.add_child(t)
	bucks_l = Label.new()
	bucks_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bucks_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bucks_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bucks_l.add_theme_color_override("font_color", Color("e4bc75"))
	head.add_child(bucks_l)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.custom_minimum_size = Vector2(96 * dp, 44 * dp)
	close.pressed.connect(func(): home.main.lifestyle.close_panel())
	head.add_child(close)
	tabs_row = HBoxContainer.new()
	tabs_row.set_meta("pad_tabs", true)
	var tab_scroll = preload("res://ui/touch_scroll.gd").new()
	tab_scroll.set_horizontal(true)
	tab_scroll.follow_focus = true
	outer.add_child(tab_scroll)
	tab_scroll.add_child(tabs_row)
	tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := ButtonGroup.new()
	for k in TABS:
		var b := Button.new()
		b.text = k
		b.toggle_mode = true
		b.button_group = g
		b.theme_type_variation = "ChipButton"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44 * dp
		b.pressed.connect(func(): tab = k; sel = ""; refresh())
		tabs_row.add_child(b)
	if tab == "" or (tab == "Shop" and home.unread_n() > 0 and home.inside): tab = "Mail"
	body = BoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14 * dp)
	outer.add_child(body)
	left = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	body.add_child(left)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	left.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6 * dp)
	scroll.add_child(list)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 8 * dp)
	detail_scroll = preload("res://ui/touch_scroll.gd").new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	body.add_child(detail_scroll)
	detail_scroll.add_child(detail)
	var pv := SubViewportContainer.new()
	preview_box = pv
	pv.mouse_filter = Control.MOUSE_FILTER_STOP
	pv.gui_input.connect(func(event):
		if preview_controls and preview_controls.input(event, pv.size.y): pv.accept_event())
	pv.stretch = true
	pv.custom_minimum_size = Vector2(300, 200) * dp
	detail.add_child(pv)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	pv.add_child(viewport)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color("203d34")
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("fff4e0")
	we.environment.ambient_light_energy = 0.7
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	viewport.add_child(sun)
	cam = Camera3D.new()
	viewport.add_child(cam)
	name_l = Label.new()
	name_l.add_theme_font_size_override("font_size", int(21 * dp))
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(name_l)
	desc_l = Label.new()
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.custom_minimum_size.x = 280 * dp
	detail.add_child(desc_l)
	price_l = Label.new()
	price_l.add_theme_color_override("font_color", Color("e4bc75"))
	detail.add_child(price_l)
	place_b = Button.new()
	place_b.custom_minimum_size.y = 48 * dp
	place_b.pressed.connect(_place)
	detail.add_child(place_b)
	hint_l = Label.new()
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_l.add_theme_font_size_override("font_size", int(14 * dp))
	hint_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	match preload("res://ui/input_prompts.gd").device():
		"pad": hint_l.text = "LB / RB tabs · LT / RT scroll · A choose · B close"
		"touch": hint_l.text = "Tap a tab, then a piece"
		_: hint_l.text = "Q / E tabs · Z / X scroll · Enter choose · Esc close"
	outer.add_child(hint_l)
	get_viewport().size_changed.connect(_layout)
	minimum_size_changed.connect(_queue_layout)
	desc_l.minimum_size_changed.connect(_queue_layout)
	_layout()
	refresh()
	ControllerUI.focus_screen(self)

# Containers may briefly grow while wrapped text is measured at its old width.
# Reapply viewport bounds once that content/minimum-size cascade has settled.
func _queue_layout():
	if _layout_pending: return
	_layout_pending = true
	_apply_queued_layout.call_deferred()

func _apply_queued_layout():
	_layout_pending = false
	if is_inside_tree(): _layout()

func _layout():
	var view := get_viewport().get_visible_rect().size
	var narrow := view.x < 820 * dp
	body.vertical = narrow
	left.size_flags_stretch_ratio = 0.4 if narrow else 1.15
	detail_scroll.size_flags_stretch_ratio = 0.6 if narrow else 1.0
	scroll.custom_minimum_size.y = 120 * dp if narrow else 0.0
	preview_box.custom_minimum_size = Vector2(0 if narrow else 300, 140 if narrow else 200) * dp
	desc_l.custom_minimum_size.x = 0 if narrow else 280 * dp
	title_l.add_theme_font_size_override("font_size", int((21 if narrow else 26) * dp))
	var bounds := Vector2(minf(view.x - 24 * dp, 980 * dp), minf(view.y - 32 * dp, (900 if narrow else 640) * dp))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = bounds
	position = (view - bounds) * 0.5

func _row(text: String, f: Callable, pressed := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 46 * dp
	if pressed: b.add_theme_color_override("font_color", Color("e4bc75"))
	b.pressed.connect(f)
	list.add_child(b)
	return b

func _clear(n: Node):
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func refresh():
	if not is_instance_valid(home): return
	var owner := get_viewport().gui_get_focus_owner()
	var focus_id := str(owner.get_meta("catalog_row", "")) if owner and list.is_ancestor_of(owner) else ""
	var list_position := scroll.scroll_vertical
	for b in tabs_row.get_children(): b.set_pressed_no_signal(b.text.begins_with(tab))
	bucks_l.text = "%d Rabbit Bucks" % int(home.st().get("bucks", 0))
	_clear(list)
	detail.visible = tab in ["Shop", "Storage", "Mail"]
	for b in tabs_row.get_children():
		if b.text.begins_with("Mail"): b.text = "Mail" + (" (%d)" % home.unread_n() if home.unread_n() > 0 else "")
	match tab:
		"Shop":
			detail.visible = false
			_text("Browse plants, furniture and decorations in Reedy Rides’ Interior Design Department. Purchases arrive in your cottage storage.")
			_row("Visit Reedy Rides · Interior Design", func():
				home.main.lifestyle.close_panel()
				home.main.menus.open_store()
				var shop = home.main.lifestyle.panel
				if shop and "category" in shop:
					shop.category = "Interior Design"
					shop.refresh(), false)
		"Storage":
			var s: Array = home.storage()
			if s.is_empty():
				var l := Label.new()
				l.text = "Nothing in storage. Everything you own is on show, or buy something from the Shop tab."
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				list.add_child(l)
				detail.visible = false
			for e in s:
				var id := str(e.id)
				_row("%s   ·   ×%d" % [e.name, int(e.n)], func(): _select(id), id == sel)
			if sel == "" and not s.is_empty(): _select(str(s[0].id), false)
			elif sel != "": _detail()
		"Mail":
			var ls: Array = home.delivered()
			if ls.is_empty():
				_text("No letters yet. Friends write when there's news, so keep helping around town.")
				detail.visible = false
			for l in ls:
				var id := str(l.id)
				var unread: bool = not bool(home.mail()[id].get("read", false))
				_row(("● " if unread else "   ") + "%s   ·   %s" % [l.from_name, l.title], func(): _select(id), id == sel)
			if sel == "" and not ls.is_empty(): _select(str(ls[0].id), false)
			elif sel != "": _detail()
		"Room":
			var h: Dictionary = home.state()
			_heading("Walls")
			for w in home.data.walls:
				var id := str(w.id)
				var b := _row(("● " if id == str(h.wall) else "○ ") + str(w.name), func(): home.set_colors(id, ""); refresh(), id == str(h.wall))
				b.set_meta("catalog_row", "wall:" + id)
				b.add_theme_color_override("icon_normal_color", Color(w.color))
				_swatch(b, Color(w.color))
			_heading("Floor")
			for f in home.data.floors:
				var id := str(f.id)
				var b := _row(("● " if id == str(h.floor) else "○ ") + str(f.name), func(): home.set_colors("", id); refresh(), id == str(h.floor))
				b.set_meta("catalog_row", "floor:" + id)
				_swatch(b, Color(f.color))
		"Rating":
			var r: Dictionary = home.rating()
			_heading("%s · %d cozy points" % [r.tier_name, int(r.score)])
			var nxt: Dictionary = r.next
			var p := ProgressBar.new()
			p.max_value = float(nxt.get("score", r.score)) if not nxt.is_empty() else float(r.score)
			p.value = float(r.score)
			p.show_percentage = false
			p.custom_minimum_size.y = 14 * dp
			list.add_child(p)
			_text("Next: %s at %d points · +%d Rabbit Bucks" % [nxt.name, int(nxt.score), int(nxt.bucks)] if not nxt.is_empty() else "Your cottage is a Greenville Gem. It doesn't get cozier than this.")
			var parts: Dictionary = r.parts
			_text("Pieces %d · Variety %d · Greenville %d · Lights %d · Colors %d" % [parts.pieces, parts.variety, parts.greenville, parts.lights, parts.colours])
			for tip in r.tips: _text("· " + str(tip))
			for tr in home.data.rating.tiers:
				_text(("★ " if str(tr.name) in home.state().tiers else "☆ ") + "%s · %d points · %d Rabbit Bucks" % [tr.name, int(tr.score), int(tr.bucks)])
	detail_scroll.visible = detail.visible
	_queue_layout()
	_restore_list.call_deferred(focus_id, list_position)

func _restore_list(focus_id: String, position_y: int):
	if not is_inside_tree(): return
	for row in list.get_children():
		if focus_id != "" and str(row.get_meta("catalog_row", "")) == focus_id:
			row.grab_focus()
			break
	scroll.scroll_vertical = position_y

func _heading(t: String):
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", int(19 * dp))
	l.add_theme_color_override("font_color", Color("e4bc75"))
	list.add_child(l)

func _text(t: String):
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(l)

func _swatch(b: Button, c: Color):
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(34, 22) * dp
	r.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	r.position = Vector2(-44 * dp, -11 * dp)
	b.add_child(r)
	r.anchor_left = 1.0
	r.anchor_right = 1.0
	r.anchor_top = 0.5
	r.anchor_bottom = 0.5
	r.offset_left = -46 * dp
	r.offset_right = -12 * dp
	r.offset_top = -11 * dp
	r.offset_bottom = 11 * dp

func _select(id: String, focus_place := true):
	if _detail_id != tab + ":" + id:
		detail_scroll.scroll_vertical = 0
		_detail_id = tab + ":" + id
	sel = id
	_detail()
	detail_scroll.visible = detail.visible
	_queue_layout()
	if focus_place and tab == "Storage" and place_b.visible and not place_b.disabled: place_b.grab_focus()

func _letter_detail():
	var l: Dictionary = home.letter(sel)
	detail.visible = true
	home.read_letter(sel)
	name_l.text = "%s · from %s" % [l.title, l.from_name]
	desc_l.text = str(l.text)
	var g := str(l.get("gift", ""))
	var it: Dictionary = home.items.get(g, {})
	preview_box.visible = not it.is_empty()
	price_l.text = ("Enclosed: %s · %s" % [it.name, "in your storage" if home.stored_n(g) > 0 else "on show"]) if not it.is_empty() else ""
	place_b.visible = home.inside and home.stored_n(g) > 0
	place_b.text = "Place the %s now" % str(it.get("name", "gift")).to_lower()
	place_b.disabled = false
	if is_instance_valid(model): model.queue_free()
	model = null
	if not it.is_empty():
		var pv: Dictionary = home.preview(g)
		model = pv.model
		viewport.add_child(model)
		cam.fov = pv.fov
		cam.position = pv.camera
		cam.look_at(pv.target)
		preview_controls = preload("res://home/inspect_camera.gd").new()
		preview_controls.setup(cam, pv.target, pv.camera)
	for b in tabs_row.get_children():
		if b.text.begins_with("Mail"): b.text = "Mail" + (" (%d)" % home.unread_n() if home.unread_n() > 0 else "")

func _detail():
	if tab == "Mail" and sel != "":
		_letter_detail()
		return
	if sel == "" or not home.items.has(sel):
		detail.visible = false
		return
	detail.visible = true
	preview_box.visible = true
	var it: Dictionary = home.items[sel]
	name_l.text = str(it.name)
	desc_l.text = str(it.desc)
	var stored: int = home.stored_n(sel)
	price_l.text = "×%d in storage" % stored
	place_b.visible = home.inside
	place_b.text = "Place it now"
	place_b.disabled = stored <= 0
	if is_instance_valid(model): model.queue_free()
	var pv: Dictionary = home.preview(sel)
	model = pv.model
	viewport.add_child(model)
	cam.fov = pv.fov
	cam.position = pv.camera
	cam.look_at(pv.target)
	preview_controls = preload("res://home/inspect_camera.gd").new()
	preview_controls.setup(cam, pv.target, pv.camera)

func _place():
	if tab == "Mail":
		var g := str(home.letter(sel).get("gift", ""))
		home.main.lifestyle.close_panel()
		home.begin_placement(g)
		return
	var id := sel
	home.main.lifestyle.close_panel()
	home.begin_placement(id)

# Shoulder buttons choose tabs; triggers page the focused list.
var _trig := [false, false]
func preferred_scroller() -> ScrollContainer:
	return detail_scroll if detail_scroll.is_visible_in_tree() and tab in ["Storage", "Mail"] and sel != "" else scroll

func _cat_step(step: int):
	var active := preferred_scroller()
	active.scroll_vertical += step * maxi(80, int(active.size.y * 0.7))

func _tab_step(step: int):
	tab = TABS[(TABS.find(tab) + step + TABS.size()) % TABS.size()]
	sel = ""
	refresh()
	for b in list.get_children():
		if b is Button:
			b.grab_focus()
			break

func _input(e: InputEvent):
	if not is_visible_in_tree(): return
	if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_trigger(0 if e.axis == JOY_AXIS_TRIGGER_LEFT else 1, e.axis_value)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_Q: _tab_step(-1)
			KEY_E: _tab_step(1)
			KEY_Z: _cat_step(-1)
			KEY_X: _cat_step(1)
			_: return
		get_viewport().set_input_as_handled()

func _trigger(i: int, amount: float):
	if amount > 0.6 and not _trig[i]:
		_trig[i] = true
		_cat_step(-1 if i == 0 else 1)
	elif amount < 0.3: _trig[i] = false

func _process(dt: float):
	_t += dt
	# Preview inspection keeps the orientation and zoom selected by the player.
