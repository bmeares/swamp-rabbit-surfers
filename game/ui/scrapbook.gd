extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const TABS := ["Journal", "Fish", "Postcards", "Photo requests", "Info cards", "Collection"]
var tabs: Array = TABS.duplicate()
var pause_area: Control
const TOUCH = preload("res://ui/touch_controls.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
var ex: Node                 # interact/explore.gd
var main: Node
var tab := "Journal"
var tabs_row: HFlowContainer
var area: Control
var buttons := {}
var current: Control
var _open_info := ""

func _init(explore: Node, start_tab := ""):
	ex = explore
	main = explore.main if explore else null
	name = "Scrapbook"
	if main and main.free_play() and main.content and main.content.get("friends") and main.content.friends.get("whereabouts"):
		tabs.insert(1,"Neighbors")
		# Keep an active visit in reach. A first ride opens on things
		# the rider can do, before any portraits have filled in.
		if start_tab == "" and (main.content.visiting != "" or main.content.friends.whereabouts.heading_for() != ""):
			start_tab = "Neighbors"
	if main == null or not main.has_node("Fishing"): tabs.erase("Fish")
	tab = start_tab if start_tab in tabs else tabs[0]

func _ready():
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	# The whole sheet, including custom-drawn pages, uses a single type
	# scale. The pause panel's theme already includes the device density.
	if TOUCH.wanted() and main and main.menus: theme = main.menus.touch_theme(1.0)
	# Suppress both pointer and controller focus on the underlying pause page.
	pause_area = get_parent().get_node_or_null("SafeArea")
	if pause_area:
		pause_area.hide()
		tree_exiting.connect(_return_to_pause)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	title.add_theme_constant_override("separation", 10)
	var emblem := TextureRect.new()
	emblem.name = "Emblem"
	emblem.texture = ART.ICONS.texture("journal",36,P.HONEY,P.PAPER)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(emblem)
	var h := Label.new()
	h.name = "Title"
	h.text = "Scrapbook"
	ART.type(h,ART.heading(),32,P.PAPER)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(h)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(gap)
	if has_node("/root/Events"):
		var won := _note(preload("res://ui/map_screen.gd").whats_on_text(get_tree()), 0.9)
		won.name = "WhatsOn"
		ART.type(won,ART.bold(),15,P.GOLD)
		won.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		won.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		won.autowrap_mode = TextServer.AUTOWRAP_OFF
		won.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		won.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		won.size_flags_stretch_ratio = 9
		won.max_lines_visible = 2
		title.add_child(won)
	var close := Button.new()
	close.name = "Close"
	close.text = "Back"
	close.icon = ART.ICONS.texture("back",18,P.GOLD)
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_book)
	title.add_child(close)
	v.add_child(title)
	tabs_row = HFlowContainer.new()
	tabs_row.name = "Tabs"
	tabs_row.set_meta("pad_tabs", true)
	tabs_row.add_theme_constant_override("h_separation", 6)
	tabs_row.add_theme_constant_override("v_separation", 6)
	var group := ButtonGroup.new()
	for k in tabs:
		var b := Button.new()
		b.name = k.replace(" ", "") + "Tab"
		b.text = k
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "ChipButton"
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for key in ["pressed","hover_pressed"]:
			b.add_theme_stylebox_override(key,MENUS._box(P.HONEY,P.GOLD,2,14,12,6))
			b.add_theme_color_override("font_"+key+"_color",P.INK)
		b.add_theme_stylebox_override("focus",MENUS._box(Color.TRANSPARENT,Color.WHITE,3,14,12,6))
		b.pressed.connect(show_tab.bind(k))
		tabs_row.add_child(b)
		buttons[k] = b
	v.add_child(tabs_row)
	area = Control.new()
	area.name = "Area"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	v.add_child(area)
	_place()
	get_viewport().size_changed.connect(_place)
	show_tab(tab)

func _return_to_pause():
	if is_instance_valid(pause_area) and not pause_area.is_queued_for_deletion(): pause_area.show()

func _place():
	var vp := get_viewport().get_visible_rect().size
	var unit := SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.0
	var inset: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var origin := Vector2(inset[0],inset[1])
	var room := (vp - origin - Vector2(inset[2],inset[3])) / unit
	var narrow := room.x < 620 or room.y < 460
	var sb := MENUS._box(P.WALNUT,P.PAPER,3,24,10 if narrow else 20,9 if narrow else 14)
	sb.shadow_color = Color(P.INK, .4)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0,6)
	add_theme_stylebox_override("panel",sb)
	var header := get_child(0).get_node("TitleRow")
	header.get_node("Emblem").visible = not narrow
	header.get_node("Title").add_theme_font_size_override("font_size",23 if narrow else 32)
	var info := header.get_node_or_null("WhatsOn")
	if info: info.visible = not narrow and room.x > 850 and info.text != ""
	header.get_node("Close").custom_minimum_size.y = 44 if TOUCH.wanted() else 0
	var short_names := {"Photo requests":"Requests", "Info cards":"Info", "Postcards":"Photos"}
	for k in buttons:
		var b: Button = buttons[k]
		b.custom_minimum_size.y = 44 if TOUCH.wanted() else 42
		b.accessibility_name = k
		b.text = short_names.get(k,k) if room.x < 820 else k
		b.add_theme_font_size_override("font_size",15 if narrow else 16)
	SCROLL.scale_sheet(self,unit)
	size = (room - Vector2(18,18)).min(Vector2(1020,708)).floor()
	position = (origin + (room - size) * unit * .5).round()

func close_book(focus_pause := true):
	if focus_pause and is_instance_valid(current) and current.has_method("close_print") and current.close_print():
		return
	if ex and ex.get("page") == self: ex.page = null
	queue_free()
	if not focus_pause or not main or not main.menus or not main.menus.pause_ui: return
	var b: Control = main.menus.pause_ui.find_child("ScrapbookButton",true,false)
	if pause_area: pause_area.show()
	if b: b.grab_focus.call_deferred()

# A quick shoulder press can replace the page before its deferred focus runs.
# Look up the active page again instead of focusing its detached predecessor.
func _focus_page(page: Control, target: Control):
	if is_instance_valid(page) and page==current and is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus()

func show_tab(k: String):
	if not buttons.has(k): return
	tab = k
	for t in buttons: buttons[t].set_pressed_no_signal(t == k)
	if is_instance_valid(current):
		if current.get_parent(): current.get_parent().remove_child(current)
		current.queue_free()
	current = null
	match k:
		"Neighbors": current = preload("res://ui/neighbor_album.gd").new(self)
		"Journal": current = _host("res://ui/journal.gd", k)
		"Fish": current = preload("res://ui/fish_album.gd").new(self, main.get_node("Fishing"))
		"Postcards": current = _host("res://ui/postcards.gd", k)
		"Photo requests": current = _requests()
		"Info cards": current = _info_cards()
		"Collection": current = _collection()
	if current and current.get_parent() == null: area.add_child(current)
	if current:
		current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if TOUCH.wanted() and k in ["Photo requests", "Postcards"]:
		# Their first action comes after the introduction. On a short
		# screen, do not auto-scroll past the picture or the instructions.
		_focus_page.call_deferred(current,buttons[k])
	elif k == "Neighbors":
		var first: Control = current.grid.get_child(0)
		if main.content.visiting != "": first = current.grid.get_node(main.content.visiting)
		_focus_page.call_deferred(current,first)
	elif k == "Fish": _focus_page.call_deferred(current,current.first())
	else:
		var pick := _first_focus(current)
		_focus_page.call_deferred(current, pick if pick else buttons[k])

func _first_focus(node: Node) -> Control:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion(): return null
	if node is CanvasItem and not node.visible: return null
	if node is Control and node.focus_mode == Control.FOCUS_ALL and not (node is BaseButton and node.disabled): return node
	for c in node.get_children():
		var hit := _first_focus(c)
		if hit: return hit
	return null

# An existing page (journal.gd / postcards.gd) inside the area: no frame of its own, no Close (the Scrapbook has one).
func _host(path: String, k: String) -> Control:
	var page: Control = load(path).new()
	page.name = k
	page.set("ex", ex)
	if k == "Journal": page.set("in_book",true)
	if k in ["Journal", "Postcards"]: page.set("book", self)
	area.add_child(page)
	page.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var c := page.find_child("Close", true, false)
	if c: c.queue_free()
	return page

func _scroll_list() -> Array:  # [ScrollContainer, VBoxContainer]
	var sc: ScrollContainer = preload("res://ui/touch_scroll.gd").new() if preload("res://ui/touch_controls.gd").wanted() else ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	if TOUCH.wanted(): sc.show_position()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	return [sc, v]

func _note(text: String, alpha := 0.78) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", Color(MENUS.TEXT, alpha))
	return l

func _head(text: String, right := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	l.add_theme_font_size_override("font_size", 22)
	h.add_child(l)
	if right != "":
		var g := Control.new()
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(g)
		var r := Label.new()
		r.text = right.to_upper()
		r.theme_type_variation = "SmallCaps"
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(r)
	return h

# Photo requests: each neighbour's ask, its state, its reward, and "Show on map" (photo_requests.track).
func _requests() -> Control:
	var sv := _scroll_list()
	var v: VBoxContainer = sv[1]
	var content = main.get("content") if main else null
	var pr = content.get("photo_requests") if content else null
	var rows: Array = pr.journal_rows() if pr and pr.has_method("journal_rows") else []
	v.add_child(_head("Photo requests", ("Delivered %d / %d" % [pr.state().delivered.size(), pr.by_id.size()]) if pr else ""))
	v.add_child(_note("Take a postcard, then bring it to your neighbor. Choose a request to mark it on the map."))
	for r in rows:
		var card := PanelContainer.new()
		card.name = "Request_" + str(r.id)
		var fill := P.GOLD if r.tracked else P.PAPER
		card.add_theme_stylebox_override("panel", MENUS._box(fill, P.HONEY if r.tracked else P.OAT, 2, 16, 14, 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var face := TextureRect.new()
		face.name = "Neighbor"
		var path := "res://sunday/portraits/%s.png" % str(pr.by_id[r.id].npc)
		face.texture = load(path) if ResourceLoader.exists(path) else ART.ICONS.texture("postcard", 48, P.LEATHER)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var width: float = 86.0 if size.x > 760 else 60.0
		face.custom_minimum_size = Vector2.ONE * width
		row.add_child(face)
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_theme_constant_override("separation", 2)
		var t := _note(str(r.title))
		ART.type(t, ART.heading(), 21, P.INK)
		stack.add_child(t)
		var who := _note("%s   ·   %d Rabbit Bucks" % [r.npc, int(r.bucks)])
		ART.type(who, ART.bold(), 16, P.LEATHER)
		stack.add_child(who)
		var line := _note("Photo taken! Bring it to %s." % r.npc if r.status == "taken" else str(r.hint))
		ART.type(line, ART.body(), 17, P.INK)
		stack.add_child(line)
		var b := Button.new()
		b.name = "Track"
		b.text = "Clear pin" if r.tracked else "Show on map"
		b.accessibility_name = "%s, %s, %s" % [b.text, r.title, r.npc]
		b.icon = ART.ICONS.texture("check" if r.tracked else "map", 20, P.HONEY)
		b.theme_type_variation = "ChipButton"
		b.custom_minimum_size = Vector2(150, 44)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func():
			pr.track(str(r.id))
			var keep := card.name
			show_tab("Photo requests")
			var again := current.find_child(keep, true, false)
			if again: _focus_page.call_deferred(current,again.find_child("Track",true,false)))
		row.add_child(stack)
		if size.x < 730: stack.add_child(b)
		else: row.add_child(b)
		card.add_child(row)
		v.add_child(card)
	if rows.is_empty():
		v.add_child(_note("No requests just now. Ask a neighbor if they’d like a photo."))
	return sv[0]

# Info cards: the saved place cards and the Greenville notes you have read, newest first. A row opens its text in place.
func _info_cards() -> Control:
	var sv := _scroll_list()
	var v: VBoxContainer = sv[1]
	var cards: Node = main.get_node_or_null("InfoCards") if main else null
	var entries: Array = cards.library_entries() if cards and cards.has_method("library_entries") else []
	v.add_child(_head("Info cards", "%d saved" % entries.size()))
	v.add_child(_note("Open a card to read it again."))
	if cards and cards.has_method("state"):
		var auto := CheckButton.new()
		auto.name = "AutoCards"
		auto.text = "Show cards as you explore"
		if TOUCH.wanted(): auto.custom_minimum_size.y = 44
		auto.button_pressed = not bool(cards.state().get("hidden", false))
		auto.toggled.connect(func(on):
			cards.state().hidden = not on
			if cards.has_method("persist"): cards.persist())
		v.add_child(auto)
	for e in entries:
		var b := Button.new()
		b.name = "Card_" + str(e.get("id", "")).replace(":", "_")
		b.text = str(e.get("title", ""))
		b.icon = ART.ICONS.texture("arrow_down" if _open_info == str(e.id) else "arrow_right", 23, P.HONEY)
		b.custom_minimum_size.y = 48
		b.add_theme_constant_override("h_separation", 12)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.pressed.connect(func():
			_open_info = "" if _open_info == str(e.get("id", "")) else str(e.get("id", ""))
			var keep := b.name
			show_tab("Info cards")
			var again := current.find_child(keep, true, false) if current else null
			if again: _focus_page.call_deferred(current,again))
		v.add_child(b)
		if _open_info == str(e.get("id", "")):
			var body := _note(str(e.get("body", "")) + ("\n\nSource: " + str(e.source) if str(e.get("source", "")) != "" else ""), 0.92)
			body.name = "Body"
			ART.type(body, ART.body(), 18, P.INK)
			var sheet := PanelContainer.new()
			sheet.add_theme_stylebox_override("panel", MENUS._box(P.PAPER, P.GOLD, 1, 12, 20, 16))
			sheet.add_child(body)
			v.add_child(sheet)
	if entries.is_empty():
		v.add_child(_note("No cards yet. Wander a park or pass a landmark and one will turn up."))
	return sv[0]

# Direct entry into the existing inspect / equip screen from each divider.
func _collection() -> Control:
	var sv := _scroll_list()
	var v: VBoxContainer = sv[1]
	var life = main.get("lifestyle") if main else null
	if not life:
		v.add_child(_note("Your collection will appear once you’re in town."))
		return sv[0]
	v.add_child(_head("Collection","%d Rabbit Bucks" % int(main.save.get("bucks",0))))
	var grid := GridContainer.new()
	grid.name = "Dividers"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",10)
	v.add_child(grid)
	var labels := {
		"Gear":"Clothes and accessories", "Ride kit":"Bikes and upgrades",
		"Perks":"Tools for exploring", "Keepsakes":"Gifts and souvenirs",
		"Secrets":"Rabbit ears and caches", "Milestones":"Rewards from your rides"
	}
	for category in preload("res://ui/trinkets.gd").DIVIDERS:
		var b := Button.new()
		b.name = category.replace(" ","") + "Divider"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.accessibility_name = category + ". " + labels[category]
		for state in ["normal","hover","pressed","focus"]:
			var idle: bool = state == "normal"
			b.add_theme_stylebox_override(state, MENUS._box(P.PAPER if idle else P.HONEY,P.PAPER,2,18,6,6))
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_top = 7
		column.offset_bottom = -10
		column.add_theme_constant_override("separation",0)
		b.add_child(column)
		var patch := TextureRect.new()
		patch.texture = load("res://ui/trinkets/%s.png" % preload("res://ui/trinkets.gd").DIVIDERS[category])
		patch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		patch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		patch.size_flags_vertical = Control.SIZE_EXPAND_FILL
		patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(patch)
		var title := Label.new()
		ART.type(title,ART.heading(),21,P.INK)
		title.text = category
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		var tag := Label.new()
		ART.type(tag,ART.body(),16,P.LEATHER)
		tag.text = labels[category]
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(tag)
		b.pressed.connect(func():
			close_book(false)
			main.menus.close_pause()
			life.open_collection(category))
		grid.add_child(b)
	var fit := func():
		if not is_instance_valid(grid): return
		grid.columns = 3 if area.size.x > 616 else (2 if area.size.x > 407 else 1)
		var h := clampf((area.size.y - 67) * .5,126.,234.) if grid.columns == 3 else 141.
		for item in grid.get_children(): item.custom_minimum_size.y = h
	sv[0].resized.connect(fit)
	fit.call()
	return sv[0]

func _unhandled_input(e: InputEvent):
	if not is_visible_in_tree(): return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_book()
