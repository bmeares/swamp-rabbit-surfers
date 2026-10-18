extends PanelContainer
# b32 Greenville Collection: owned and locked gear, ride kit, perks, keepsakes and milestones, with what each
# locked item needs. Lives as lifestyle.panel, so ui/controller_ui.gd gives it D-pad focus (one linear chain:
# Close, tabs, the list, the action button), A presses, and B / Esc closes it. Mouse and touch work the same:
# tap a tab, tap a row to select (an owned accessory toggles on/off), drag the list to scroll.
const MENUS = preload("res://ui/menus.gd")
const GEAR = preload("res://player/gear_visuals.gd")
const TABS := ["Gear", "Ride kit", "Perks", "Keepsakes", "Secrets", "Milestones"]
var life: Node
var tab := "Gear"
var selected := ""
var dp := 1.0
var title: Label
var summary: Label
var tabs_row: Container       # whichever of tab_flow / tab_hbox holds the tab buttons now (layout() picks)
var tab_flow: HFlowContainer  # wraps the tabs onto rows (desktop, Deck, portrait phones)
var tab_strip: ScrollContainer  # one row that drags / scrolls sideways (short landscape screens, or very many tabs)
var tab_hbox: HBoxContainer
var tab_note: Label           # a provider tab's full title ("Friends · 3 met · 1 best friend") under the tab row
var list: VBoxContainer
var scroll: ScrollContainer
var body: BoxContainer
var d_name: Label
var d_status: Label
var d_text: Label
var action: Button
var close: Button
var rows := {}        # key -> Button
var d_bar: Control
var d_fill := -1.0    # 0..1 progress toward a locked item / milestone, -1 hides the bar
var d_view: SubViewportContainer
var d_port: SubViewport
var d_cam: Camera3D
var d_model: Node3D
var d_yaw := 0.0
var _t := 0.0
var entries := {}     # key -> entry dictionary

# b36 (STAGE: main.gd skips its LB map toggle while a "shoulder_capture" node captures the shoulders): LB / RB switch tabs here
func is_capturing_shoulder_input() -> bool:
	return is_visible_in_tree()

func _ready():
	add_to_group("shoulder_capture")
	name = "Collection"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	title = Label.new()
	title.text = "Greenville Collection"
	title.theme_type_variation = "Heading"
	titles.add_child(title)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # b36 release: wraps rather than truncating to "Greenville C..."
	summary = Label.new()
	summary.theme_type_variation = "SmallCaps"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # b36: the long counts line wraps instead of widening the panel
	titles.add_child(summary)
	close = Button.new()
	close.name = "Close"
	close.text = "Close"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(life.close_panel)
	header.add_child(close)
	# b36: the tabs never push the panel wider than the screen. They wrap in a flow (tab_flow) or, when wrapping would
	# eat too much height, sit in one sideways-dragging strip (tab_strip). Both carry "pad_tabs" (b33: LB / RB switch
	# tabs on a pad); only the one in use is visible, and ControllerUI.cycle_tab only reads visible rows.
	tab_flow = HFlowContainer.new()
	tab_flow.name = "TabFlow"
	tab_flow.set_meta("pad_tabs", true)
	tab_flow.add_theme_constant_override("h_separation", 6)
	tab_flow.add_theme_constant_override("v_separation", 6)
	outer.add_child(tab_flow)
	tab_strip = preload("res://ui/touch_scroll.gd").new()
	tab_strip.name = "TabStrip"
	tab_strip.set_horizontal(true)
	tab_strip.follow_focus = true
	tab_strip.visible = false
	outer.add_child(tab_strip)
	tab_hbox = HBoxContainer.new()
	tab_hbox.name = "TabRow"
	tab_hbox.set_meta("pad_tabs", true)
	tab_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hbox.add_theme_constant_override("separation", 6)
	tab_strip.add_child(tab_hbox)
	tabs_row = tab_flow
	tab_note = Label.new()
	tab_note.name = "TabNote"
	tab_note.theme_type_variation = "SmallCaps"
	tab_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab_note.visible = false
	outer.add_child(tab_note)
	_rebuild_tabs()
	body = BoxContainer.new()  # horizontal on desktop / Deck, stacked on portrait phones (layout())
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	outer.add_child(body)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.3
	scroll.follow_focus = true
	body.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var detail := PanelContainer.new()
	detail.name = "Detail"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ds := StyleBoxFlat.new()
	ds.bg_color = Color(MENUS.INK, 0.55)
	ds.border_color = Color(MENUS.ACCENT, 0.45)
	ds.set_border_width_all(1)
	ds.set_corner_radius_all(10)
	ds.set_content_margin_all(16)
	detail.add_theme_stylebox_override("panel", ds)
	body.add_child(detail)
	var dcol := VBoxContainer.new()  # b36: the card's text scrolls inside it; the action button stays at the bottom
	dcol.add_theme_constant_override("separation", 8)
	detail.add_child(dcol)
	var dscroll := preload("res://ui/touch_scroll.gd").new()
	dscroll.name = "DetailScroll"
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dcol.add_child(dscroll)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 8)
	dscroll.add_child(dv)
	d_name = Label.new()
	d_name.theme_type_variation = "Heading"
	d_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(d_name)
	d_status = Label.new()
	d_status.theme_type_variation = "SmallCaps"
	d_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(d_status)
	d_bar = Control.new()
	d_bar.name = "Progress"
	d_bar.custom_minimum_size.y = 10
	d_bar.draw.connect(func():
		if d_fill < 0.0: return
		var r := Rect2(Vector2.ZERO, d_bar.size)
		d_bar.draw_style_box(_pill_box(Color(MENUS.TEXT, 0.16)), r)
		if d_fill > 0.0: d_bar.draw_style_box(_pill_box(MENUS.ACCENT), Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * d_fill), r.size.y))))
	dv.add_child(d_bar)
	d_text = Label.new()
	d_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_text.add_theme_constant_override("line_spacing", 4)
	dv.add_child(d_text)
	# a small live model of the selected item (same mannequin / prop as the Reedy Rides store)
	d_view = SubViewportContainer.new()
	d_view.name = "Preview"
	d_view.stretch = true
	d_view.custom_minimum_size.y = 210
	d_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(d_view)
	d_port = SubViewport.new()
	d_port.own_world_3d = true
	d_port.transparent_bg = true
	d_port.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	d_view.add_child(d_port)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	d_port.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	d_port.add_child(sun)
	d_cam = Camera3D.new()
	d_port.add_child(d_cam)
	action = Button.new()
	action.name = "Action"
	action.alignment = HORIZONTAL_ALIGNMENT_CENTER
	action.pressed.connect(_act)
	dcol.add_child(action)
	get_viewport().size_changed.connect(layout)
	layout()
	refresh()

func layout():
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = life.main.menus.touch_theme(dp)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10251efa")
	style.border_color = Color("e4bc75")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18 * dp)
	add_theme_stylebox_override("panel", style)
	var view := get_viewport().get_visible_rect().size
	var m := 24.0 * dp if view.x > 700 else 8.0
	offset_left = m; offset_top = m; offset_right = -m; offset_bottom = -m
	title.add_theme_font_size_override("font_size", int((24 if view.x < view.y * 1.05 else 30) * dp))
	body.vertical = view.x < view.y * 1.05  # portrait phones: the detail card sits under the list
	for b in tabs_row.get_children() + [close, action]: b.custom_minimum_size.y = 44 * dp
	for b in list.get_children(): b.custom_minimum_size.y = 62 * dp
	close.custom_minimum_size.x = 120 * dp
	# the live model gets at most ~a third of the screen height (a short Deck / phone landscape view keeps its text)
	d_view.custom_minimum_size.y = clampf(view.y * 0.3, 110.0 * dp, 260.0 * dp)
	scroll.size_flags_stretch_ratio = 1.3
	var detail: Control = body.get_node("Detail")
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio = 0.75 if body.vertical else 1.0  # portrait: the card under the list, a bit shorter
	_layout_tabs(view, m)

# b36: every tab gets its natural width up to a cap (longer titles end in an ellipsis), then the tabs either wrap in
# tab_flow or, when that would need more rows than the screen can spare, go in the one-row tab_strip.
func _layout_tabs(view: Vector2, m: float):
	var avail := view.x - 2.0 * m - 2.0 * 18.0 * dp - 4.0
	var cap := minf(avail, 340.0 * dp)
	var sep := 6.0
	var line := 0.0
	var rows_n := 1
	for t: Button in tabs_row.get_children():
		t.custom_minimum_size = Vector2(0, 44 * dp)
		# measured from the font: a Button with an overrun mode reports no text width in its minimum size
		var sb: StyleBox = t.get_theme_stylebox("normal")
		var nat := ceilf(t.get_theme_font("font").get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, t.get_theme_font_size("font_size")).x
			+ sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)) + 2.0
		t.clip_text = nat > cap
		t.custom_minimum_size.x = minf(nat, cap)
		var w := t.custom_minimum_size.x
		if line > 0.0 and line + sep + w > avail:
			rows_n += 1
			line = w
		else:
			line += (sep if line > 0.0 else 0.0) + w
	var tall := view.y / dp
	var max_rows := 1 if tall < 560.0 else (2 if tall < 860.0 else 3)
	var use: Container = tab_flow if rows_n <= max_rows else tab_hbox
	if use != tabs_row:
		for t in tabs_row.get_children():
			tabs_row.remove_child(t)
			use.add_child(t)
		tabs_row = use
	tab_flow.visible = tabs_row == tab_flow
	tab_strip.visible = tabs_row == tab_hbox
	tab_strip.custom_minimum_size.y = 44 * dp
	_show_active_tab()

func _show_active_tab():
	if tabs_row != tab_hbox: return
	for t in tabs_row.get_children():
		if t.button_pressed: tab_strip.call_deferred("ensure_control_visible", t)

# b36: the tab row is TABS plus one tab per "collection_provider" node (HOME, SOCIAL, SEASONS), before Milestones.
# Rebuilt by refresh() whenever the set of providers changes (they can join the tree after the screen opens).
func _tab_names() -> Array:
	var names: Array = TABS.slice(0, TABS.size() - 1)
	for t in _provider_tabs():
		if t not in names: names.append(t)
	names.append(TABS[TABS.size() - 1])
	return names

func _rebuild_tabs():
	var names := _tab_names()
	var have: Array = tabs_row.get_children().map(func(b): return b.get_meta("tab_key", b.text))
	if have == names: return
	for c in tabs_row.get_children():
		tabs_row.remove_child(c)
		c.queue_free()
	var group := ButtonGroup.new()
	for k in names:
		var t := Button.new()
		t.name = _tab_node_name(str(k))
		t.set_meta("tab_key", k)
		t.text = _tab_label(str(k))  # a provider's "Friends · 3 met · 1 best friend" reads "Friends"; tab_note shows the rest
		t.tooltip_text = str(k).strip_edges()
		t.toggle_mode = true
		t.button_group = group
		t.theme_type_variation = "ChipButton"
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.custom_minimum_size.y = 44 * dp
		t.pressed.connect(func(): tab = k; selected = ""; refresh())
		tabs_row.add_child(t)
	if tab not in names: tab = names[0]
	if is_inside_tree() and body != null: layout()  # the new set of tabs may wrap differently

static func _tab_label(k: String) -> String:
	var short := k.get_slice(" · ", 0).strip_edges()
	return short if short != "" else k.strip_edges()

static func _tab_node_name(k: String) -> String:
	var n := ""
	for ch in k:
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"): n += ch
	return n + "Tab"

# Providers, defensively: any node in group "collection_provider" with collection_sections() -> Array of
# {title, rows: [{label, value, done}]} (optional per row: text / hint, fill 0..1; per section: text). The tab is named by
# collection_tab_title() when the provider has it, else by its first section's title, else by the node's name.
func _provider_tabs() -> Dictionary:
	var out := {}
	if not is_inside_tree(): return out
	var nodes: Array = get_tree().get_nodes_in_group("collection_provider").filter(func(n): return is_instance_valid(n) and n.has_method("collection_sections"))
	nodes.sort_custom(func(a, b): return str(a.name) < str(b.name))
	for n in nodes:
		var t := ""
		if n.has_method("collection_tab_title"): t = str(n.collection_tab_title())
		if t == "":
			var secs = n.collection_sections()
			if secs is Array and not secs.is_empty() and secs[0] is Dictionary: t = str(secs[0].get("title", ""))
		if t == "": t = str(n.name).capitalize()
		if t in TABS: t += " "  # never shadows a built-in tab
		while out.has(t): t += " "
		out[t] = n
	return out

func _provider_entries(n: Node) -> Array:
	var out: Array = []
	var secs = n.collection_sections()
	if not (secs is Array): return out
	var si := 0
	for sec in secs:
		si += 1
		if not (sec is Dictionary): continue
		var rows_in = sec.get("rows", [])
		if not (rows_in is Array): rows_in = []
		if rows_in.is_empty() and str(sec.get("title", "")) == "": continue
		var done_n := 0
		for r in rows_in:
			if r is Dictionary and bool(r.get("done", false)): done_n += 1
		if secs.size() > 1 or str(sec.get("text", "")) != "":
			out.append({"key": "prov:%s:%d" % [n.name, si], "name": str(sec.get("title", "")), "owned": false, "locked": false, "kind": "section",
				"status": "%d / %d" % [done_n, rows_in.size()], "text": str(sec.get("text", ""))})
		var ri := 0
		for r in rows_in:
			ri += 1
			if not (r is Dictionary): continue
			var done := bool(r.get("done", false))
			var val = r.get("value", "")
			var e := {"key": "prov:%s:%d:%d" % [n.name, si, ri], "name": str(r.get("label", "")), "owned": done, "locked": not done,
				"status": str(val) if val != null else "", "kind": "provider", "text": str(r.get("text", r.get("hint", "")))}
			if r.has("fill"): e.fill = clampf(float(r.fill), 0.0, 1.0)
			out.append(e)
	return out

static func _pill_box(c: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(5)
	return b

# --- entries -------------------------------------------------------------------------------------------
func _save() -> Dictionary:
	return life.progression.st()

func _owned() -> Array:
	return life.progression.owned()

func _worn(id: String) -> bool:
	var it: Dictionary = life.progression.item(id)
	if it.get("kind", "") != "accessory": return false
	var look = _save().get("appearance", {})
	return look is Dictionary and look.get("gear", {}) is Dictionary and str(look.get("gear", {}).get(str(it.slot), "")) == id

func _item_entry(it: Dictionary) -> Dictionary:
	var pg = life.progression
	var own: bool = it.id in _owned()
	var lock: String = pg.lock_reason(it)
	var status := ""
	if own: status = "Wearing" if _worn(it.id) else "Owned"
	elif lock != "": status = lock
	else: status = "%d Rabbit Bucks at Reedy Rides" % int(it.price)
	var slot := str(it.get("slot", it.kind)).replace("_", " ")
	var fill := -1.0
	var r: Dictionary = pg.rule(str(it.get("unlock", it.get("requires", ""))))
	if not r.is_empty(): fill = clampf(pg.metric(r) / maxf(1.0, float(r.get("at", 1))), 0.0, 1.0)
	return {"key": it.id, "name": it.name, "owned": own, "locked": lock != "" and not own, "status": status, "fill": fill,
		"text": str(it.get("description", _default_text(it))), "kind": it.kind, "slot": slot, "item": it}

func _default_text(it: Dictionary) -> String:
	match str(it.kind):
		"vehicle": return "A ride for getting around Greenville."
		"outfit": return "A wardrobe outfit. Choose it any time from the Wardrobe."
		"hair": return "A wardrobe look."
		"helmet_colour": return "A riding-helmet color, shown whenever you ride."
	return ""

func build_entries() -> Array:
	var out: Array = []
	var provs := _provider_tabs()
	if provs.has(tab):
		return _provider_entries(provs[tab])  # in the provider's own order
	var store: Array = life.catalog.store
	match tab:
		"Gear":
			for it in store:
				if (it.kind == "accessory" and str(it.slot) in GEAR.RIDER_SLOTS) or it.kind in ["outfit", "hair", "helmet_colour"]: out.append(_item_entry(it))
		"Ride kit":
			for it in store:
				if (it.kind == "accessory" and str(it.slot) in GEAR.RIDE_SLOTS) or it.kind == "vehicle": out.append(_item_entry(it))
		"Perks":
			for it in store:
				if it.kind in ["perk", "upgrade"]: out.append(_item_entry(it))
		"Keepsakes":
			var m = life.main
			if m.content and m.world_missions:
				for q in m.world_missions.missions():
					if not q.has("souvenir"): continue
					var got: bool = m.world_missions.completed(q.id) or str(q.souvenir.get("id", "")) in _save().get("world_souvenirs", [])
					out.append({"key": "keepsake:" + q.id, "name": q.souvenir.name, "owned": got, "locked": not got, "status": "Collected" if got else "Earned from " + q.title,
						"text": str(q.souvenir.get("description", "")) if got else "Finish the World Mission “%s” with %s to collect this keepsake." % [q.title, m.content.npc(q.giver).name], "kind": "keepsake"})
		"Secrets":
			out = _secret_entries()
			return out  # kept in route order (ears, then caches and stashes), not owned-first
		"Milestones":
			var pg = life.progression
			for r in pg.data.get("unlock_rules", []):
				var done: bool = r.id in pg.prog().unlocked or pg.rule_met(r)
				var names: Array = pg.rule_items(r.id).map(func(it): return it.name)
				var reward := ", ".join(names) if not names.is_empty() else "%d Rabbit Bucks" % int(r.get("bucks", 0))
				out.append({"key": "rule:" + r.id, "name": r.label, "owned": done, "locked": not done, "status": ("Complete · " if done else pg.progress_short(r) + " · ") + reward,
					"fill": clampf(pg.metric(r) / maxf(1.0, float(r.get("at", 1))), 0.0, 1.0), "text": "Reward: " + reward + ("\nAlready yours." if done else "\nRewards are added to your collection the moment the milestone is reached."), "kind": "milestone",
					"preview": pg.rule_items(r.id)[0] if not names.is_empty() else {}})
	out.sort_custom(func(a, b): return int(a.owned) > int(b.owned))
	return out

# b35 integration: EXPLORE's Swamp Rabbit ears, golden caches and secrets (groups "rabbit_ears" / "secrets"). Hidden
# ones read "???" until an overlook or a glint reveals them. Empty when EXPLORE's nodes are absent.
const NEEDS := {"walk": "On foot", "swim": "Swim or wade", "jetpack": "Jetpack", "elevator": "Take the elevator"}
func _needs_text(n: String) -> String:
	if NEEDS.has(n): return NEEDS[n]
	if n.begins_with("hops:"): return "%s midair hop%s" % [n.trim_prefix("hops:"), "" if n == "hops:1" else "s"]
	return n.capitalize()

func _secret_entries() -> Array:
	var out: Array = []
	var ears: Node = get_tree().get_first_node_in_group("rabbit_ears")
	var sec: Node = get_tree().get_first_node_in_group("secrets")
	if ears == null or sec == null: return out
	var x: Dictionary = sec.extras() if sec.has_method("extras") else {}
	var n := int(x.get("ears", ears.count()))
	var tot := int(x.get("ears_total", 14))
	out.append({"key": "ears", "name": "Swamp Rabbit ears", "owned": n >= tot, "locked": n == 0, "status": "%d / %d · %d hops in a row" % [n, tot, int(x.get("max_hops", n + 1))],
		"fill": float(n) / float(maxi(1, tot)), "kind": "ears",
		"text": "Each ear adds one more midair hop on foot: press Jump again in the air. Six come from the story chapters, %d are hidden around Greenville and three are sold at the Ear Keeper's Cart (or in Reedy Rides)." % [tot - 9]})
	for e in ears.entries():
		if e.source == "hidden": continue  # listed below with the other secrets, hidden until revealed
		var got: bool = e.found
		var st := "Found" if got else ("Finish a story chapter" if e.source == "story" else "%d Rabbit Bucks · Reedy Rides or the Ear Keeper's Cart" % int(e.price))
		out.append({"key": "ear:" + str(e.id), "name": str(e.name), "owned": got, "locked": not got, "status": st, "kind": "ear",
			"text": str(e.hint) + ("\nOne more midair hop." if got else "")})
	var tails := get_tree().get_first_node_in_group("rabbit_tails")
	if tails:
		out.append({"key": "tails", "name": "Swamp Rabbit tails", "owned": tails.count() > 0, "locked": false, "status": "%d found · %d sprint rings" % [tails.count(), 1 + tails.count()], "kind": "tails", "text": "Each tail adds a full sprint ring. Find tails in Greenville, earn them from friends’ missions, or shop at Reedy Rides. Sprint and recovery perks work across every ring."})
	var hood := {}
	var legs := get_tree().get_first_node_in_group("rabbit_legs")
	if legs:
		out.append({"key":"legs", "name":"Swamp Rabbit Legs", "owned":legs.count()>0, "locked":false,
			"status":"%d pairs · +%d%% sprint speed" % [legs.count(), legs.count()*5], "kind":"legs",
			"text":"Each pair adds 5% sprint speed on foot or on wheels. Find pairs in Greenville, earn them from missions, or shop at Reedy Rides."})
	if sec.has_method("neighborhood_progress"): hood = sec.neighborhood_progress()
	for r in sec.collection():
		var kind := "Swamp Rabbit Legs" if r.kind == "legs" else ("Swamp Rabbit tail" if r.kind == "tail" else ("Swamp Rabbit ear" if r.kind == "ear" else ("Golden cache" if r.kind == "cache" else "Stash")))
		var got: bool = r.found
		var hp: Array = hood.get(r.neighborhood, [0, 0])
		var st := ("Found" if got else ("Revealed · " if r.revealed else "Hidden · ") + _needs_text(str(r.needs))) + " · " + str(r.neighborhood)
		var txt := "%s · %s" % [kind, str(r.place)]
		if r.hint != "": txt += "\n" + str(r.hint)
		elif not got: txt += "\nTake in the view from an overlook, or follow a glint, to learn where it is."
		if int(r.value) > 0: txt += "\nWorth %d Rabbit Bucks." % int(r.value)
		txt += "\n%s: %d / %d secrets found." % [str(r.neighborhood), int(hp[0]), int(hp[1])]
		out.append({"key": "secret:" + str(r.id), "name": str(r.name), "owned": got, "locked": not got, "status": st, "kind": "secret", "text": txt})
	if not x.is_empty():
		var best := float(x.get("race_best_s", 0.0))
		out.append({"key": "explore_extras", "name": "Explorer's log", "owned": false, "locked": false, "kind": "log",
			"status": "Overlooks %d / %d · golden rabbit streak %d" % [int(x.overlooks), int(x.overlooks_total), int(x.daily_streak)],
			"text": "Scenic overlooks taken in: %d / %d\nGolden rabbits of the day: %d found, streak %d\nSwamp Rabbit race: %d wins%s\nMice on Main prize: %s" % [
				int(x.overlooks), int(x.overlooks_total), int(x.daily_total), int(x.daily_streak), int(x.race_wins),
				(", best %.1f s" % best) if best > 0.0 else "", "claimed" if x.mice_prize else "find all nine mice"]})
	return out

func counts() -> String:
	var own := _owned()
	var gear := 0; var gear_all := 0; var perks := 0; var perks_all := 0
	for it in life.catalog.store:
		if it.kind in ["accessory", "outfit", "hair", "helmet_colour", "vehicle"]:
			gear_all += 1
			if it.id in own: gear += 1
		elif it.kind in ["perk", "upgrade"]:
			perks_all += 1
			if it.id in own: perks += 1
	var keep := 0; var keep_all := 0
	var m = life.main
	if m.content and m.world_missions:
		for q in m.world_missions.missions():
			if not q.has("souvenir"): continue
			keep_all += 1
			if m.world_missions.completed(q.id): keep += 1
	var line := "%d Rabbit Bucks  ·  gear %d / %d  ·  perks %d / %d  ·  keepsakes %d / %d" % [int(_save().get("bucks", 0)), gear, gear_all, perks, perks_all, keep, keep_all]
	var ears: Node = get_tree().get_first_node_in_group("rabbit_ears") if is_inside_tree() else null
	var sec: Node = get_tree().get_first_node_in_group("secrets") if is_inside_tree() else null
	if ears and sec:
		var rows: Array = sec.collection()
		line += "  ·  ears %d / %d  ·  secrets %d / %d" % [ears.count(), ears.TOTAL, rows.filter(func(r): return r.found).size(), rows.size()]
	return line

func refresh():
	if not is_inside_tree(): return
	summary.text = counts().to_upper()
	_rebuild_tabs()
	for t in tabs_row.get_children(): t.set_pressed_no_signal(t.get_meta("tab_key", t.text) == tab)
	var full := str(tab).strip_edges()
	tab_note.text = full.to_upper()
	tab_note.visible = full != _tab_label(tab)
	_show_active_tab()
	var focus_key := ""
	var fo := get_viewport().gui_get_focus_owner()
	for k in rows:
		if rows[k] == fo: focus_key = k
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	rows.clear()
	entries.clear()
	var all := build_entries()
	for e in all:
		entries[e.key] = e
		var b := _row(e)
		var key: String = e.key
		b.focus_entered.connect(func(): select(key))
		b.pressed.connect(func(): press(key))
		list.add_child(b)
		rows[key] = b
	if selected == "" or not entries.has(selected): selected = all[0].key if not all.is_empty() else ""
	show_detail()
	if focus_key != "" and rows.has(focus_key): rows[focus_key].grab_focus()
	elif (fo == null or not is_ancestor_of(fo)) and not rows.is_empty(): rows[all[0].key].grab_focus()
	ControllerUI.focus_screen(self)

# A row: a drawn state dot (gold = yours, ring = locked, cream = in the store), the name, and a dimmer status line.
func _row(e: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Row_" + str(e.key).replace(":", "_")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 62 * dp
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14 * dp
	h.offset_right = -10 * dp
	h.add_theme_constant_override("separation", int(12 * dp))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var dot := Control.new()
	dot.custom_minimum_size = Vector2(16, 16) * dp
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var owned: bool = e.owned
	var locked: bool = e.locked
	var section: bool = e.get("kind", "") == "section"
	dot.draw.connect(func():
		if section: return
		var c := dot.size / 2.0
		var r := minf(c.x, c.y) - 1.0
		if owned:
			dot.draw_circle(c, r, MENUS.ACCENT)
			dot.draw_circle(c, r * 0.42, Color("fff1d6"))
		elif locked: dot.draw_arc(c, r - 1.0, 0.0, TAU, 24, Color(MENUS.TEXT, 0.5), 2.0, true)
		else: dot.draw_circle(c, r * 0.55, Color(MENUS.TEXT, 0.85)))
	h.add_child(dot)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var n := Label.new()
	n.text = str(e.name)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.add_theme_font_size_override("font_size", int(18 * dp))
	n.add_theme_color_override("font_color", Color("ffe2a6") if owned else Color(MENUS.TEXT, 0.62 if locked else 0.95))
	if section:
		n.theme_type_variation = "SmallCaps"
		n.add_theme_color_override("font_color", MENUS.ACCENT)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var st := Label.new()
	st.text = str(e.status)
	st.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	st.add_theme_font_size_override("font_size", int(15 * dp))
	st.add_theme_color_override("font_color", Color(MENUS.ACCENT, 0.95) if owned else Color(MENUS.TEXT, 0.55 if locked else 0.72))
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(st)
	return b

func select(key: String):
	if not entries.has(key): return
	selected = key
	show_detail()

func press(key: String):
	var was := selected
	select(key)
	var e: Dictionary = entries.get(key, {})
	if was == key and e.get("kind", "") == "accessory" and e.owned: _act()

func show_detail():
	var e: Dictionary = entries.get(selected, {})
	d_name.text = e.get("name", "Nothing here yet")
	d_status.text = str(e.get("status", "")).to_upper()
	d_status.add_theme_color_override("font_color", Color("e4bc75") if e.get("owned", false) else Color(MENUS.TEXT, 0.85))
	var t := str(e.get("text", ""))
	if e.has("item") and e.item.get("modes", []) and e.kind == "accessory":
		t += "\nWorks with: " + ", ".join(e.item.modes.map(func(m): return str(m).replace("_", " ")))
	d_text.text = t
	d_fill = float(e.get("fill", -1.0)) if e.get("locked", false) else -1.0
	d_bar.visible = d_fill >= 0.0
	d_bar.queue_redraw()
	_show_model(e)
	action.visible = true
	action.disabled = false
	if e.is_empty():
		action.visible = false
	elif e.kind == "accessory" and e.owned:
		action.text = "Take off" if _worn(e.key) else "Wear it"
	elif e.has("item") and not e.owned and not e.locked:
		action.text = "Visit Reedy Rides"
	else:
		action.visible = false

func _show_model(e: Dictionary):
	if is_instance_valid(d_model): d_model.free()
	d_model = null
	var it: Dictionary = e.get("item", e.get("preview", {}))
	d_view.visible = not it.is_empty() and not body.vertical  # portrait phones keep the list roomy: text detail only
	if not d_view.visible: return
	var view: Dictionary = preload("res://ui/gear_preview.gd").build(life, it)
	d_model = view.model
	d_port.add_child(d_model)
	d_cam.position = view.camera
	d_cam.look_at(view.target)
	d_cam.fov = view.fov * 0.85
	d_yaw = view.yaw
	preload("res://ui/gear_preview.gd").play(view)

func _act():
	var e: Dictionary = entries.get(selected, {})
	if e.is_empty(): return
	if e.kind == "accessory" and e.owned:
		life.equip_item(e.item, not _worn(e.key))
		refresh()
	elif e.has("item") and not e.owned and not e.locked:
		life.close_panel()
		life.main.menus.open_store()  # b35: open the store in place (no trip)

func _process(dt):
	_t += dt
	if is_instance_valid(d_model): d_model.rotation.y = d_yaw - 0.6 + sin(_t * 0.4) * 0.5
	var view := get_viewport().get_visible_rect().size
	if size.x > view.x + 1.0 or size.y > view.y + 1.0: layout()

# --- the unlock toast (progression.gd queues these) ----------------------------------------------------
static func make_toast(life: Node, head: String, line: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_script(preload("res://ui/toast_guard.gd"))  # b36: hidden while the pause menu / map / a panel is open
	p.name = "UnlockToast"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(MENUS.INK, 0.88)
	sb.border_color = MENUS.ACCENT
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20; sb.content_margin_right = 22; sb.content_margin_top = 10; sb.content_margin_bottom = 12
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 14
	p.add_theme_stylebox_override("panel", sb)
	p.theme = MENUS.make_theme()
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var a := Label.new()
	a.theme_type_variation = "SmallCaps"
	a.text = head.to_upper()
	a.add_theme_font_size_override("font_size", 16)
	v.add_child(a)
	var b := Label.new()
	b.theme_type_variation = "Heading"
	b.text = line
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", MENUS.GOLD)
	v.add_child(b)
	var c := Label.new()
	c.text = "See it in Pause → Collection, or Actions → Collection"
	c.add_theme_font_size_override("font_size", 15)
	c.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.8))
	v.add_child(c)
	p.modulate.a = 0.0
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.position.y = 232  # below the mission guide card (top centre, ~215 px tall)
	return p
