extends PanelContainer
# b36 HOME: the Village Catalog, a stand by the cottage door (docs/CHECKPOINT-b36-home.md). lifestyle.panel while open
# (ControllerUI: focus, B / Esc close, LB / RB switch the tab row). Tabs: Shop (by category, a turning preview, Buy and
# Buy & place), Storage (place a stored piece), Room (wall and floor colours), Rating (the cosiness score and tips).
var home: Node
var tab := "Shop"
var cat := "Furniture"
var sel := ""
var dp := 1.0
var tabs_row: HBoxContainer
var cats_row: HFlowContainer
var list: VBoxContainer
var scroll: ScrollContainer
var detail: VBoxContainer
var name_l: Label
var desc_l: Label
var price_l: Label
var buy_b: Button
var place_b: Button
var bucks_l: Label
var viewport: SubViewport
var cam: Camera3D
var model: Node3D
var _t := 0.0
const TABS := ["Shop", "Storage", "Room", "Rating"]

func _ready():
	name = "VillageCatalog"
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
	t.text = "Village Catalog"
	t.theme_type_variation = "Heading"
	t.add_theme_font_size_override("font_size", int(26 * dp))
	head.add_child(t)
	bucks_l = Label.new()
	bucks_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bucks_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bucks_l.add_theme_color_override("font_color", Color("e4bc75"))
	head.add_child(bucks_l)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.custom_minimum_size = Vector2(130 * dp, 44 * dp)
	close.pressed.connect(func(): home.main.lifestyle.close_panel())
	head.add_child(close)
	tabs_row = HBoxContainer.new()
	tabs_row.set_meta("pad_tabs", true)
	outer.add_child(tabs_row)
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
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14 * dp)
	outer.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	body.add_child(left)
	cats_row = HFlowContainer.new()
	left.add_child(cats_row)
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
	body.add_child(detail)
	var pv := SubViewportContainer.new()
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
	buy_b = Button.new()
	buy_b.custom_minimum_size.y = 48 * dp
	buy_b.pressed.connect(_buy)
	detail.add_child(buy_b)
	place_b = Button.new()
	place_b.custom_minimum_size.y = 48 * dp
	place_b.pressed.connect(_place)
	detail.add_child(place_b)
	get_viewport().size_changed.connect(_layout)
	_layout()
	refresh()
	ControllerUI.focus_screen(self)

func _layout():
	var view := get_viewport().get_visible_rect().size
	var bounds := Vector2(minf(view.x - 24 * dp, 980 * dp), minf(view.y - 32 * dp, 640 * dp))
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
	for b in tabs_row.get_children(): b.set_pressed_no_signal(b.text == tab)
	bucks_l.text = "%d Rabbit Bucks" % int(home.st().get("bucks", 0))
	_clear(list)
	_clear(cats_row)
	cats_row.visible = tab == "Shop"
	detail.visible = tab in ["Shop", "Storage"]
	match tab:
		"Shop":
			for c in home.data.categories:
				if c in ["Trophies", "Keepsakes"]: continue
				var b := Button.new()
				b.text = c
				b.theme_type_variation = "ChipButton"
				b.custom_minimum_size.y = 40 * dp
				if c == cat: b.add_theme_color_override("font_color", Color("e4bc75"))
				b.pressed.connect(func(): cat = c; sel = ""; refresh())
				cats_row.add_child(b)
			var first := ""
			for it in home.store_items():
				if it.cat != cat: continue
				if first == "": first = str(it.id)
				var n: int = home.owned_n(str(it.id))
				var id := str(it.id)
				_row("%s   ·   %d%s" % [it.name, int(it.price), ("   ·   own %d" % n) if n > 0 else ""], func(): _select(id), id == sel)
			if sel == "": _select(first, false)
			else: _detail()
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
		"Room":
			var h: Dictionary = home.state()
			_heading("Walls")
			for w in home.data.walls:
				var id := str(w.id)
				var b := _row(("● " if id == str(h.wall) else "○ ") + str(w.name), func(): home.set_colors(id, ""); refresh(), id == str(h.wall))
				b.add_theme_color_override("icon_normal_color", Color(w.color))
				_swatch(b, Color(w.color))
			_heading("Floor")
			for f in home.data.floors:
				var id := str(f.id)
				var b := _row(("● " if id == str(h.floor) else "○ ") + str(f.name), func(): home.set_colors("", id); refresh(), id == str(h.floor))
				_swatch(b, Color(f.color))
		"Rating":
			var r: Dictionary = home.rating()
			_heading("%s · %d cosy points" % [r.tier_name, int(r.score)])
			var nxt: Dictionary = r.next
			var p := ProgressBar.new()
			p.max_value = float(nxt.get("score", r.score)) if not nxt.is_empty() else float(r.score)
			p.value = float(r.score)
			p.show_percentage = false
			p.custom_minimum_size.y = 14 * dp
			list.add_child(p)
			_text("Next: %s at %d points · +%d Rabbit Bucks" % [nxt.name, int(nxt.score), int(nxt.bucks)] if not nxt.is_empty() else "Your cottage is a Greenville Gem. It doesn't get cosier than this.")
			var parts: Dictionary = r.parts
			_text("Pieces %d · Variety %d · Greenville %d · Lights %d · Colours %d" % [parts.pieces, parts.variety, parts.greenville, parts.lights, parts.colours])
			for tip in r.tips: _text("· " + str(tip))
			for tr in home.data.rating.tiers:
				_text(("★ " if str(tr.name) in home.state().tiers else "☆ ") + "%s · %d points · %d Rabbit Bucks" % [tr.name, int(tr.score), int(tr.bucks)])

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

func _select(id: String, focus_buy := true):
	sel = id
	_detail()
	if focus_buy and buy_b.visible and not buy_b.disabled: buy_b.grab_focus()
	elif focus_buy and place_b.visible and not place_b.disabled: place_b.grab_focus()

func _detail():
	if sel == "" or not home.items.has(sel):
		detail.visible = false
		return
	detail.visible = true
	var it: Dictionary = home.items[sel]
	name_l.text = str(it.name)
	desc_l.text = str(it.desc)
	var n: int = home.owned_n(sel)
	var stored: int = home.stored_n(sel)
	var bucks := int(home.st().get("bucks", 0))
	var lock: String = home.lock_reason()
	if tab == "Shop":
		price_l.text = "%d Rabbit Bucks%s" % [int(it.price), ("  ·  you own %d (%d stored)" % [n, stored]) if n > 0 else ""]
		buy_b.visible = true
		buy_b.text = lock if lock != "" else ("Buy" if bucks >= int(it.price) or home.main.free_play() else "Need %d more Rabbit Bucks" % (int(it.price) - bucks))
		buy_b.disabled = lock != "" or (bucks < int(it.price) and not home.main.free_play())
		place_b.text = "Buy and place it now" if home.inside else "Place it at home"
		place_b.visible = home.inside
		place_b.disabled = buy_b.disabled
	else:
		price_l.text = "×%d in storage" % stored
		buy_b.visible = false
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

func _buy():
	var why: String = home.buy(sel)
	if why != "": price_l.text = why
	refresh()

func _place():
	if tab == "Shop":
		var why: String = home.buy(sel)
		if why != "":
			price_l.text = why
			return
	var id := sel
	home.main.lifestyle.close_panel()
	home.begin_placement(id)

func _process(dt: float):
	_t += dt
	if is_instance_valid(model): model.rotation.y = -0.5 + sin(_t * 0.5) * 0.45
