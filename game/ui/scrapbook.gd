# b40 UX: the Scrapbook (Pause -> Game -> Scrapbook). One page that merges what used to be four pause buttons: the
# Journal (missions, friends, wildlife, spots, activities), the Postcards album, Photo requests (with "Show on map"),
# Info cards (read in place) and the Collection. A tab row (LB / RB on a pad, the "pad_tabs" meta; click or tap) over
# one content area. The Journal and Postcards pages are the existing ui/journal.gd and ui/postcards.gd, hosted inside
# the area with their own Close hidden. It sits where those pages sat (beside the pause column, full width on narrow
# screens) and is explore.page while open, so B / Esc closes it like before (ui/controller_ui.gd).
extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
const TABS := ["Journal", "Postcards", "Photo requests", "Info cards", "Collection"]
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
	if start_tab in TABS: tab = start_tab

func _ready():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_place()
	get_viewport().size_changed.connect(_place)
	var sb: StyleBoxFlat = MENUS._box(Color(MENUS.INK, 0.97), Color(MENUS.ACCENT, 0.4), 1, 16, 22, 16)
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	var h := Label.new()
	h.text = "Scrapbook"
	h.theme_type_variation = "Heading"
	title.add_child(h)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(gap)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_book)
	title.add_child(close)
	v.add_child(title)
	if has_node("/root/Events"):  # b40 UX: EVENTS' "On now" / "Next" lines, once on open
		var won := _note(preload("res://ui/map_screen.gd").whats_on_text(get_tree()), 0.9)
		won.name = "WhatsOn"
		won.add_theme_color_override("font_color", Color(0.894, 0.737, 0.459))
		won.visible = won.text != ""
		v.add_child(won)
	tabs_row = HFlowContainer.new()
	tabs_row.name = "Tabs"
	tabs_row.set_meta("pad_tabs", true)
	tabs_row.add_theme_constant_override("h_separation", 6)
	tabs_row.add_theme_constant_override("v_separation", 6)
	var group := ButtonGroup.new()
	for k in TABS:
		var b := Button.new()
		b.name = k.replace(" ", "") + "Tab"
		b.text = k
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "ChipButton"
		b.pressed.connect(show_tab.bind(k))
		tabs_row.add_child(b)
		buttons[k] = b
	v.add_child(tabs_row)
	area = Control.new()
	area.name = "Area"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	v.add_child(area)
	show_tab(tab)

# Beside the pause column on a wide screen (where the Journal page sat), the whole screen on a narrow one.
func _place():
	var vp := get_viewport().get_visible_rect().size
	var wide := vp.x >= 1100.0
	offset_left = (72 + 460 + 28) if wide else 12.0
	offset_right = -56 if wide else -12.0
	offset_top = 36 if vp.y >= 600 else 10
	offset_bottom = -36 if vp.y >= 600 else -10

func close_book():
	if ex and ex.get("page") == self: ex.page = null
	queue_free()
	var resume: Control = main.menus.pause_ui.find_child("Resume", true, false) if main and main.menus and main.menus.pause_ui else null
	if resume: resume.grab_focus.call_deferred()

func show_tab(k: String):
	tab = k
	for t in buttons: buttons[t].set_pressed_no_signal(t == k)
	if is_instance_valid(current):
		if current.get_parent(): current.get_parent().remove_child(current)
		current.queue_free()
	current = null
	match k:
		"Journal": current = _host("res://ui/journal.gd", k)
		"Postcards": current = _host("res://ui/postcards.gd", k)
		"Photo requests": current = _requests()
		"Info cards": current = _info_cards()
		"Collection": current = _collection()
	if current and current.get_parent() == null: area.add_child(current)
	if current:
		current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons[k].grab_focus.call_deferred()

# An existing page (journal.gd / postcards.gd) inside the area: no frame of its own, no Close (the Scrapbook has one).
func _host(path: String, k: String) -> Control:
	var page: Control = load(path).new()
	page.name = k
	page.set("ex", ex)
	area.add_child(page)
	page.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var c := page.find_child("Close", true, false)
	if c: c.queue_free()
	return page

func _scroll_list() -> Array:  # [ScrollContainer, VBoxContainer]
	var sc: ScrollContainer = preload("res://ui/touch_scroll.gd").new() if preload("res://ui/touch_controls.gd").wanted() else ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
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
	v.add_child(_note("Neighbors would love a photo. Frame it in photo mode, then hand it over in person. No rush, and new asks turn up as you go."))
	for r in rows:
		var card := PanelContainer.new()
		card.name = "Request_" + str(r.id)
		card.add_theme_stylebox_override("panel", MENUS._box(Color(MENUS.INK, 0.6), Color(MENUS.ACCENT, 0.3), 1, 10, 14, 10))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		var t := Label.new()
		t.text = str(r.title)
		t.add_theme_font_size_override("font_size", 19)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(t)
		var detail: String = ("Photo taken · deliver it to %s" % r.npc) if r.status == "taken" else "%s · asked by %s" % [r.hint, r.npc]
		detail += "  ·  +%d Rabbit Bucks" % int(r.bucks)
		cv.add_child(_note(detail))
		var b := Button.new()
		b.name = "Track"
		b.text = "On your map" if r.tracked else "Show on map"
		b.disabled = bool(r.tracked)
		b.theme_type_variation = "ChipButton"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func():
			pr.track(str(r.id))
			show_tab("Photo requests"))
		cv.add_child(b)
		card.add_child(cv)
		v.add_child(card)
	if rows.is_empty():
		v.add_child(_note("No photo requests right now. Chat with neighbors: someone will ask."))
	return sv[0]

# Info cards: the saved place cards and the Greenville notes you have read, newest first. A row opens its text in place.
func _info_cards() -> Control:
	var sv := _scroll_list()
	var v: VBoxContainer = sv[1]
	var cards: Node = main.get_node_or_null("InfoCards") if main else null
	var entries: Array = []
	if cards and cards.has_method("state"):
		var history: Array = cards.state().get("history", []).duplicate()
		history.reverse()
		entries.append_array(history)
		var lore = get_node_or_null("/root/Events/Lore")
		if lore:
			for c in lore.cards:
				if c.id in lore.read_ids() and not history.any(func(e): return e.id == "lore:" + c.id):
					entries.append({"id": "lore:" + c.id, "title": c.title, "body": c.one_liner + "\n\n" + c.detail, "source": c.source_note})
	v.add_child(_head("Info cards", "%d saved" % entries.size()))
	v.add_child(_note("Place discoveries and Greenville stories you have come across. A card that pops up in town is saved here to read any time."))
	if cards and cards.has_method("state"):
		var auto := CheckButton.new()
		auto.name = "AutoCards"
		auto.text = "Show cards as you explore"
		auto.button_pressed = not bool(cards.state().get("hidden", false))
		auto.toggled.connect(func(on):
			cards.state().hidden = not on
			if cards.has_method("persist"): cards.persist())
		v.add_child(auto)
	for e in entries:
		var b := Button.new()
		b.name = "Card_" + str(e.get("id", "")).replace(":", "_")
		b.text = ("▾  " if _open_info == str(e.get("id", "")) else "▸  ") + str(e.get("title", ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.pressed.connect(func():
			_open_info = "" if _open_info == str(e.get("id", "")) else str(e.get("id", ""))
			var keep := b.name
			show_tab("Info cards")
			var again := current.find_child(keep, true, false) if current else null
			if again: (again as Control).grab_focus.call_deferred())
		v.add_child(b)
		if _open_info == str(e.get("id", "")):
			var body := _note(str(e.get("body", "")) + ("\n\nSource: " + str(e.source) if str(e.get("source", "")) != "" else ""), 0.92)
			body.name = "Body"
			v.add_child(body)
	if entries.is_empty():
		v.add_child(_note("No cards yet. Wander a park or pass a landmark and one will turn up."))
	return sv[0]

# Collection: the counts at a glance and the full screen (gear, ride kit, perks, keepsakes, secrets, friends, homes,
# seasons, milestones) one press away. It is the in-world collection screen, so the pause menu closes first.
func _collection() -> Control:
	var sv := _scroll_list()
	var v: VBoxContainer = sv[1]
	v.add_child(_head("Collection"))
	v.add_child(_note("Gear, ride kit, perks, keepsakes, secrets, friends and milestones: everything you have found and what the rest needs."))
	var life = main.get("lifestyle") if main else null
	if life:
		var b := Button.new()
		b.name = "OpenCollection"
		b.text = "Open the collection"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func():
			main.menus.close_pause()
			life.open_collection())
		v.add_child(b)
	return sv[0]

func _unhandled_input(e: InputEvent):
	if not is_visible_in_tree(): return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_book()
