extends PanelContainer
# b36 HOME: the Cottage Catalog, a stand by the cottage door (docs/CHECKPOINT-b36-home.md). lifestyle.panel while open
# ControllerUI handles focus, B / Esc closes, and LB / RB switches tabs. The store uses the same inventory and checkout as Reedy Rides.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const MENUS = preload("res://ui/menus.gd")
var home: Node
var shop_bar: HBoxContainer
var shop_label: Label
var shop_category := 0
var shop_cats: Array = []
var report: VBoxContainer
var _bought := ""
var _last_tab := ""
var sender: TextureRect
var byline: Label
var gift_row: BoxContainer
var enclosed: PanelContainer             # what came with the letter, under the list, so that the whole letter has its page
var stationery: PanelContainer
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
var _preview := {}

func _fit_preview():
	if preview_controls and is_instance_valid(_preview.get("model")) and _preview.model==model:
		preview_controls.frame_piece(cam,_preview,preview_box)

var _t := 0.0
const TABS := ["Storage", "Mail", "Room", "Rating", "Shop"]   # b40: Mail (letters from the cast)

static func _scale(view: Viewport) -> float:
	return preload("res://ui/touch_scroll.gd").dp(view) if preload("res://ui/touch_controls.gd").wanted() else 1.0

# Populate the icon cache over the existing dark frames of the first visit.
# Building a hidden panel would open the newest letter and grant its gift.
static func warm_icons(view: Viewport):
	var scale := _scale(view)
	var tree := view.get_tree()
	ART.ICONS.texture("cottage",roundi(32*scale),P.HONEY,P.PAPER)
	await tree.process_frame
	ART.ICONS.texture("back",roundi(18*scale),P.HONEY)
	await tree.process_frame
	ART.ICONS.texture("postcard",roundi(24*scale),P.HONEY,P.PAPER)

func _ready():
	name = "CottageCatalog"
	dp = _scale(get_viewport())
	theme = home.main.menus.touch_theme(dp)
	add_theme_stylebox_override("panel", P.cover(dp,17.,22))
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
	var crest := TextureRect.new()
	crest.texture = ART.ICONS.texture("cottage",roundi(32*dp),P.HONEY,P.PAPER)
	crest.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(crest)
	head.add_theme_constant_override("separation",roundi(11*dp))
	ART.type(t,ART.heading(),roundi(26*dp),P.PAPER)
	head.add_child(t)
	bucks_l = Label.new()
	bucks_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bucks_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bucks_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(bucks_l,ART.bold(),roundi(17*dp),P.HONEY)
	head.add_child(bucks_l)
	var close := Button.new()
	close.name = "Close"
	close.text = "Back"
	close.theme_type_variation = "ChipButton"
	close.icon = ART.ICONS.texture("back",roundi(18*dp),P.HONEY)
	close.accessibility_name = "Close cottage catalog"
	close.custom_minimum_size = Vector2(96 * dp, 44 * dp)
	close.pressed.connect(func(): home.main.lifestyle.close_panel())
	head.add_child(close)
	tabs_row = HBoxContainer.new()
	tabs_row.set_meta("pad_tabs", true)
	var tab_scroll = preload("res://ui/touch_scroll.gd").new()
	tab_scroll.set_horizontal(true)
	tab_scroll.follow_focus = true
	tabs_row.add_theme_constant_override("separation",roundi(7*dp))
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
	body = BoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14 * dp)
	outer.add_child(body)
	left = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = .86
	body.add_child(left)
	shop_bar = HBoxContainer.new()
	shop_bar.name = "Shelf"
	shop_bar.add_theme_constant_override("separation",roundi(6*dp))
	left.add_child(shop_bar)
	shop_label = Label.new()
	shop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(shop_label,ART.heading(),roundi(21*dp),P.GOLD)
	for step in [-1,1]:
		var arrow := P.arrow(step,"Previous collection" if step<0 else "Next collection",dp)
		arrow.pressed.connect(func(): _step_shelf(step))
		shop_bar.add_child(arrow)
		if step < 0: shop_bar.add_child(shop_label)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6 * dp)
	scroll.add_child(list)
	enclosed = PanelContainer.new()
	enclosed.name = "Enclosed"
	enclosed.add_theme_stylebox_override("panel",MENUS._box(P.PAPER,P.OAT,2,15,roundi(10*dp),roundi(10*dp)))
	left.add_child(enclosed)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 8 * dp)
	detail_scroll = preload("res://ui/touch_scroll.gd").new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	body.add_child(detail_scroll)
	stationery = PanelContainer.new()
	stationery.name = "LetterPaper"
	stationery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stationery.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stationery.add_theme_stylebox_override("panel",MENUS._box(P.PAPER,P.OAT,2,15,roundi(19*dp),roundi(16*dp)))
	detail_scroll.add_child(stationery)
	stationery.add_child(detail)
	report = VBoxContainer.new()
	report.name = "CozyPoints"
	report.add_theme_constant_override("separation",roundi(9*dp))
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stationery.add_child(report)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation",roundi(12*dp))
	detail.add_child(top)
	sender = TextureRect.new()
	sender.name = "Sender"
	sender.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sender.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sender.custom_minimum_size = Vector2(55,55)*dp
	sender.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sender)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_theme_constant_override("separation",0)
	top.add_child(heading)
	byline = Label.new()
	ART.type(byline,ART.bold(),roundi(16*dp),P.EDGE)
	byline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(byline)
	var rule := ColorRect.new()
	rule.color = P.OAT
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	rule.custom_minimum_size.y = 2
	detail.add_child(rule)
	gift_row = BoxContainer.new()
	gift_row.add_theme_constant_override("separation",roundi(12*dp))
	var pv := SubViewportContainer.new()
	preview_box = pv
	pv.resized.connect(_fit_preview)
	pv.mouse_filter = Control.MOUSE_FILTER_STOP
	pv.gui_input.connect(func(event):
		if preview_controls and preview_controls.input(event, pv.size.y): pv.accept_event())
	pv.stretch = true
	pv.custom_minimum_size = Vector2(300, 200) * dp
	gift_row.add_child(pv)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	pv.add_child(viewport)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = P.PAPER
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("fff4e0")
	we.environment.ambient_light_energy = 0.56
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.light_color = Color("fff2df")
	sun.light_energy = 1.28
	viewport.add_child(sun)
	cam = Camera3D.new()
	viewport.add_child(cam)
	name_l = Label.new()
	ART.type(name_l,ART.heading(),roundi(24*dp),P.WALNUT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(name_l)
	desc_l = Label.new()
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(desc_l,ART.body(),roundi(18*dp),P.LEATHER)
	desc_l.add_theme_constant_override("line_spacing",roundi(2*dp))
	desc_l.add_theme_constant_override("paragraph_spacing",roundi(7*dp))
	detail.add_child(desc_l)
	detail.add_child(gift_row)
	var actions := VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation",roundi(7*dp))
	gift_row.add_child(actions)
	price_l = Label.new()
	price_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(price_l,ART.bold(),roundi(16*dp),P.MOSS)
	actions.add_child(price_l)
	place_b = Button.new()
	place_b.custom_minimum_size.y = 48 * dp
	place_b.pressed.connect(_place)
	P.primary_button(place_b,dp)
	place_b.add_theme_font_size_override("font_size",roundi(18*dp))
	place_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actions.add_child(place_b)
	hint_l = Label.new()
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_l.add_theme_font_size_override("font_size", int(14 * dp))
	ART.type(hint_l,ART.body(),roundi(15*dp),P.OAT)
	outer.add_child(hint_l)
	get_viewport().size_changed.connect(_layout)
	minimum_size_changed.connect(_queue_layout)
	desc_l.minimum_size_changed.connect(_queue_layout)
	_layout()
	refresh()
	ControllerUI.focus_screen(self)
	for b in list.get_children():
		if b is Button and not b.disabled:
			b.grab_focus.call_deferred()
			break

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
	left.size_flags_stretch_ratio = 0.4 if narrow else (.56 if tab == "Mail" else .86)
	detail_scroll.size_flags_stretch_ratio = 0.6 if narrow else 1.0
	scroll.custom_minimum_size.y = 120 * dp if narrow else 0.0
	gift_row.vertical = tab != "Mail" or view.x < 530*dp
	var place: Container = enclosed if tab == "Mail" and not narrow else detail
	if gift_row.get_parent() != place: gift_row.reparent(place, false)
	enclosed.visible = place == enclosed and preview_box.visible and detail.visible
	var height := clampf(view.y/dp-(435 if tab=="Shop" else 407),128,212)
	preview_box.custom_minimum_size = (Vector2(100,96) if tab=="Mail" else Vector2(0,126 if narrow else height))*dp
	preview_box.size_flags_horizontal = SIZE_EXPAND_FILL if gift_row.vertical else SIZE_FILL
	preview_box.size_flags_vertical = SIZE_SHRINK_CENTER
	title_l.add_theme_font_size_override("font_size", int((21 if narrow else 26) * dp))
	var bounds := Vector2(minf(view.x - 24 * dp, 1020 * dp), minf(view.y - 32 * dp, (900 if narrow else 640) * dp))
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
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", ART.bold())
	b.add_theme_font_size_override("font_size",roundi(17*dp))
	b.add_theme_color_override("font_color",P.GOLD if pressed else P.PAPER)
	b.add_theme_stylebox_override("normal",MENUS._box(P.LEATHER,P.HONEY if pressed else P.EDGE,2 if pressed else 1,12,roundi(14*dp),roundi(8*dp)))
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
	if _last_tab!=tab:
		var device := preload("res://ui/input_prompts.gd").device()
		var verb := "collection" if tab=="Shop" else "scroll"
		match device:
			"pad": hint_l.text = "LB / RB tabs · LT / RT %s · A choose · B close" % verb
			"touch": hint_l.text = "Tap an item to see it up close" if tab=="Shop" else "Tap a tab, then a piece"
			_: hint_l.text = "Q / E tabs · Z / X %s · Enter choose · Esc close" % verb
		list_position = 0
		_bought = ""
		focus_id = sel   # empty on a new tab, the remembered piece when she comes back to its shelf
		detail_scroll.scroll_vertical = 0
		_last_tab = tab
	shop_bar.visible = tab=="Shop"
	report.visible = tab=="Rating"
	for b in tabs_row.get_children(): b.set_pressed_no_signal(b.text.begins_with(tab))
	bucks_l.text = "%d Rabbit Bucks" % int(home.st().get("bucks", 0))
	_clear(list)
	detail.visible = tab in ["Shop", "Storage", "Mail"]
	for b in tabs_row.get_children():
		if b.text.begins_with("Mail"): b.text = "Mail" + (" (%d)" % home.unread_n() if home.unread_n() > 0 else "")
	match tab:
		"Shop":
			_shelf()
		"Storage":
			var s: Array = home.storage()
			if s.is_empty():
				var l := Label.new()
				l.text = "Everything you own is on display. Visit the shop to find something new."
				ART.type(l,ART.body(),roundi(18*dp),P.OAT)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				list.add_child(l)
				detail.visible = false
			for e in s:
				var id := str(e.id)
				var row := _row("%s   ·   ×%d" % [e.name, int(e.n)], func(): _select(id), id == sel)
				row.set_meta("catalog_row",id)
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
				_envelope(l,unread)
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
			_rating()
	detail_scroll.visible = detail.visible or report.visible
	home.catalog_tab = tab
	_queue_layout()
	_restore_list.call_deferred(focus_id, list_position)

func _step_shelf(direction: int):
	if shop_cats.is_empty(): return
	shop_category = posmod(shop_category+direction,shop_cats.size())
	sel = ""
	_bought = ""
	scroll.scroll_vertical = 0
	refresh()
	if list.get_child_count()>0: list.get_child(0).grab_focus()

func _shelf():
	var stock: Array = home.store_items()
	shop_cats.clear()
	for item in stock:
		if not item.cat in shop_cats: shop_cats.append(item.cat)
	if shop_cats.is_empty():
		_text("Nothing for sale today.")
		detail.visible = false
		return
	shop_category = posmod(shop_category,shop_cats.size())
	var category: String = shop_cats[shop_category]
	shop_label.text = category
	var first := ""
	var found := false
	for item in stock:
		if item.cat!=category: continue
		var id := str(item.id)
		if first=="": first = id
		found = found or sel==id
		var price := "" if home.main.free_play() else "   ·   %d" % int(item.price)
		var row := _row(str(item.name)+price,func(): _select(id),id==sel)
		row.set_meta("catalog_row",id)
		row.focus_entered.connect(func():
			if sel!=id and tab=="Shop": _select(id,false))
	_select(sel if found else first,false)

func _purchase():
	if _bought==sel:
		# A second press opens the newly acquired piece, never a second sale.
		if home.inside:
			home.main.lifestyle.close_panel()
			home.begin_placement(sel)
			home.shopping = true
		else:
			tab = "Storage"
			refresh()
		return
	var failure: String = home.buy(sel)
	if not failure.is_empty():
		price_l.text = failure
		return
	_bought = sel
	bucks_l.text = "%d Rabbit Bucks" % int(home.st().get("bucks",0))
	_checkout(home.items[sel])

func _checkout(it: Dictionary):
	var free: bool = home.main.free_play()
	var price := int(it.price)
	var owned := int(home.owned_n(sel))
	price_l.text = "%d cozy points  ·  %d owned" % [int(it.get("cozy",0)),owned]
	byline.text = "Reedy Rides  ·  "+str(it.cat)
	byline.visible = get_viewport().get_visible_rect().size.y>660*dp
	place_b.show()
	place_b.disabled = false
	if _bought==sel:
		price_l.text = "Delivered to storage  ·  %d owned" % owned
		place_b.text = "Place it now" if home.inside else "See in storage"
	elif free:
		place_b.text = "Add to storage"
	elif price>int(home.st().get("bucks",0)):
		place_b.disabled = true
		place_b.text = "Need %d more Rabbit Bucks" % (price-int(home.st().get("bucks",0)))
	else:
		place_b.text = "Buy for %d Rabbit Bucks" % price

func _rating():
	_clear(report)
	var r: Dictionary = home.rating()
	var state: Dictionary = home.state()
	_heading(str(r.tier_name))
	var points := Label.new()
	ART.type(points,ART.bold(),roundi(19*dp),P.PAPER)
	points.text = "%d cozy points" % int(r.score)
	list.add_child(points)
	var bar := ProgressBar.new()
	bar.max_value = maxf(1.,float(r.next.get("score",r.score)))
	bar.value = r.score
	bar.show_percentage = false
	bar.custom_minimum_size.y = 13*dp
	bar.add_theme_stylebox_override("background",MENUS._box(P.LEATHER,P.EDGE,1,8))
	bar.add_theme_stylebox_override("fill",MENUS._box(P.HONEY,P.GOLD,1,8))
	list.add_child(bar)
	if not r.next.is_empty():
		_text("%d more to reach %s" % [int(r.next.score)-int(r.score),r.next.name])
	else:
		_text("You’ve earned every cottage reward.")
	for tr in home.data.rating.tiers:
		var got: bool = str(tr.name) in state.tiers
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",roundi(9*dp))
		var emblem := TextureRect.new()
		emblem.texture = preload("res://ui/icons.gd").texture("check" if got else "leaf",roundi(24*dp),P.GOLD if got else P.OAT)
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(emblem)
		var name_tag := Label.new()
		ART.type(name_tag,ART.bold(),roundi(17*dp),P.PAPER if got else P.OAT)
		name_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_tag.text = "%s  ·  %d" % [tr.name,int(tr.score)]
		row.add_child(name_tag)
		var reward := Label.new()
		ART.type(reward,ART.bold(),roundi(16*dp),P.HONEY)
		reward.text = "Earned" if got else "+%d bucks" % int(tr.bucks)
		row.add_child(reward)
		list.add_child(row)
	_report_line("Your room",true)
	for key in ["pieces","variety","greenville","lights","colours"]:
		var row := HBoxContainer.new()
		var text := Label.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ART.type(text,ART.body(),roundi(18*dp),P.LEATHER)
		text.text = {"pieces":"Furniture & decor","lights":"Lighting","greenville":"Local keepsakes","colours":"Color pairing"}.get(key,key.capitalize())
		row.add_child(text)
		var score := Label.new()
		ART.type(score,ART.bold(),roundi(18*dp),P.MOSS)
		score.text = "+%d" % int(r.parts[key])
		row.add_child(score)
		report.add_child(row)
	if not r.tips.is_empty():
		_report_line("Try this",true)
		_report_line(r.tips[0],false)
	elif r.next.is_empty():
		_report_line("Welcome home, Greenville Gem.",true)

func _report_line(copy: String, heading: bool):
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(line,ART.heading() if heading else ART.body(),roundi((21 if heading else 18)*dp),P.WALNUT)
	line.text = copy
	report.add_child(line)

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
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(l,ART.heading(),roundi(22*dp),P.GOLD)
	list.add_child(l)

func _text(t: String):
	var l := Label.new()
	ART.type(l,ART.body(),roundi(18*dp),P.OAT)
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

func _portrait(info: Dictionary) -> Texture2D:
	var path := "res://sunday/portraits/%s.png" % str(info.get("from",""))
	if ResourceLoader.exists(path): return load(path)
	return ART.ICONS.texture("postcard",roundi(40*dp),P.EDGE,P.HONEY)

func _envelope(info: Dictionary, unread: bool):
	var id := str(info.id)
	var b := _row("",_select.bind(id))
	b.set_meta("catalog_row",id)
	b.custom_minimum_size.y = roundi(63*dp)
	b.accessibility_name = "%s, %s" % [info.from_name,info.title]
	b.tooltip_text = b.accessibility_name
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10*dp
	row.offset_right = -10*dp
	row.add_theme_constant_override("separation",roundi(10*dp))
	var face := TextureRect.new()
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.texture = _portrait(info)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size.x = 46*dp
	row.add_child(face)
	var copy := VBoxContainer.new()
	copy.mouse_filter = MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.add_theme_constant_override("separation",0)
	row.add_child(copy)
	for first in [true,false]:
		var l := Label.new()
		l.name = "Author" if first else "Subject"
		l.text = str(info.from_name if first else info.title)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ART.type(l, ART.bold() if first else ART.body(), roundi((18 if first else 16)*dp), P.PAPER)
		copy.add_child(l)
	var mark := TextureRect.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.name = "Unread"
	mark.texture = ART.ICONS.texture("postcard",roundi(24*dp),P.HONEY,P.PAPER)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.visible = unread
	row.add_child(mark)
	# Keep the cream ink legible under keyboard, controller and mouse focus.
	for state in ["focus","hover","pressed","hover_pressed"]:
		b.add_theme_stylebox_override(state,MENUS._box(Color.TRANSPARENT if state=="focus" else P.LEATHER,P.PAPER,2,12,0,0))

func _sync_rows():
	for b in list.get_children():
		var id := str(b.get_meta("catalog_row",""))
		if id.is_empty(): continue
		var here := id==sel
		b.add_theme_stylebox_override("normal",MENUS._box(Color("754931") if here else P.LEATHER,P.HONEY if here else P.EDGE,2 if here else 1,12,roundi(14*dp),roundi(8*dp)))
		var mark = b.find_child("Unread",true,false)
		if mark and here: mark.hide()

func _select(id: String, focus_place := true):
	if _detail_id != tab + ":" + id:
		detail_scroll.scroll_vertical = 0
		_detail_id = tab + ":" + id
	if id!=sel: _bought = ""
	sel = id
	if tab == "Shop":
		home.catalog_shelf = shop_category
		home.catalog_piece = id
	_detail()
	_sync_rows()
	detail_scroll.visible = detail.visible
	_queue_layout()
	if focus_place and tab in ["Storage","Shop"] and place_b.visible and not place_b.disabled: place_b.grab_focus()

func _letter_detail():
	var l: Dictionary = home.letter(sel)
	detail.visible = true
	home.read_letter(sel)
	sender.visible = true
	sender.texture = _portrait(l)
	byline.visible = true
	byline.text = "From %s" % l.from_name
	name_l.text = str(l.title)
	desc_l.text = home.letter_text(l).replace("\n\n", "\n")
	var gift: Dictionary = home.letter_gift(l)
	var piece := str(gift.get("id", ""))   # empty for seeds and for what went into her bag
	preview_box.visible = not gift.is_empty()
	price_l.text = "%s\n%s" % [gift.name, gift.where] if not gift.is_empty() else ""
	place_b.visible = home.inside and piece != "" and home.stored_n(piece) > 0
	place_b.text = "Place gift"
	place_b.disabled = false
	if is_instance_valid(model): model.queue_free()
	model = null
	if not gift.is_empty():
		var pv: Dictionary = gift.preview
		model = pv.model
		viewport.add_child(model)
		preview_controls = preload("res://home/inspect_camera.gd").new()
		_preview = pv
		_fit_preview()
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
	sender.visible = false
	byline.visible = false
	var it: Dictionary = home.items[sel]
	name_l.text = str(it.name)
	desc_l.text = str(it.desc)
	var stored: int = home.stored_n(sel)
	price_l.text = "×%d in storage" % stored
	place_b.visible = home.inside
	place_b.text = "Place it now"
	place_b.disabled = stored <= 0
	if tab=="Shop": _checkout(it)
	if is_instance_valid(model): model.queue_free()
	var pv: Dictionary = home.preview(sel)
	model = pv.model
	viewport.add_child(model)
	preview_controls = preload("res://home/inspect_camera.gd").new()
	_preview = pv
	_fit_preview()

func _place():
	if tab=="Shop":
		_purchase()
		return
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
	return detail_scroll if detail_scroll.is_visible_in_tree() and (tab=="Rating" or (tab in ["Storage", "Mail","Shop"] and sel != "")) else scroll

func _cat_step(step: int):
	if tab=="Shop":
		_step_shelf(step)
		return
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
