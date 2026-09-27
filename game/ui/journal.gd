# Journal page (pause menu -> JOURNAL): a panel beside the pause column in the menus' theme (ui/menus.gd make_theme).
# Title row: "Journal" in Fraunces with the species progress "7 / 11" in gold small caps. Wildlife: a card per species
# world/wildlife.gd shows (name; when and where it is seen; once seen, its one-line fact and a "first seen at <place>,
# <date>" stamp; unseen cards keep the fact back). Hidden spots, "found 3 / 8": found ones carry their name, the lore
# and the frame they unlocked; the rest a gentle hint. Scrolls; Close (or the link again, or Esc) leaves.
extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
var ex: Node
var progress: Label
var spots_progress: Label

func _ready():
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 72 + 460 + 28
	offset_right = -56
	offset_top = 36
	offset_bottom = -36
	var j: Dictionary = ex.journal()
	var wl: Node = ex.main.wildlife
	var species: Array = wl.SPECIES if wl else []
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	var h := Label.new()
	h.text = "Journal"
	h.theme_type_variation = "Heading"
	title.add_child(h)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(gap)
	progress = Label.new()
	progress.name = "Progress"
	progress.theme_type_variation = "SmallCaps"
	progress.add_theme_font_size_override("font_size", 18)
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.text = "%d / %d" % [species.filter(func(s): return j.species.has(s.id)).size(), species.size()]
	title.add_child(progress)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): ex.open_page(name))
	title.add_child(close)
	v.add_child(title)
	v.add_child(_rule())
	v.add_child(_section("Activities", "Choose one adventure. Progress is saved as you explore."))
	var activities := VBoxContainer.new()
	activities.name = "Activities"
	activities.add_theme_constant_override("separation", 8)
	v.add_child(activities)
	_refresh_activities(activities)
	v.add_child(_rule())
	v.add_child(_section("Wildlife", "Stand near an animal and watch it for a moment: within eight metres, a second and a half."))
	var grid := GridContainer.new()
	grid.name = "Species"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for s in species:
		grid.add_child(_species_card(s, j.species.get(s.id, {})))
	v.add_child(grid)
	var sp_list: Array = ex.spots.list
	var found: int = sp_list.filter(func(s): return j.spots.has(s.id)).size()
	var head := _section("Hidden spots", "Eight quiet places along the trail and in the parks. Each one leaves you a postcard frame.")
	spots_progress = Label.new()
	spots_progress.name = "SpotsProgress"
	spots_progress.theme_type_variation = "SmallCaps"
	spots_progress.text = "FOUND %d / %d" % [found, sp_list.size()]
	head.get_child(0).add_child(spots_progress)
	v.add_child(head)
	var sl := VBoxContainer.new()
	sl.name = "Spots"
	sl.add_theme_constant_override("separation", 10)
	for s in sp_list:
		sl.add_child(_spot_card(s, j.spots.get(s.id, {})))
	v.add_child(sl)
	sc.add_child(v)
	add_child(sc)
	close.grab_focus()

func _refresh_activities(box: VBoxContainer):
	for child in box.get_children(): child.queue_free()
	for a in ex.minigames.entries():
		var card := PanelContainer.new()
		card.name = a.id
		card.add_theme_stylebox_override("panel", card_box(a.done or a.selected))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := Label.new()
		title.text = a.name
		title.theme_type_variation = "Heading"
		title.add_theme_font_size_override("font_size", 19)
		words.add_child(title)
		var desc := Label.new()
		desc.text = a.hint
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		words.add_child(desc)
		if a.kind == "architecture":
			var facts: Dictionary = a.get("facts", {})
			var found: Dictionary = ex.minigames.state().progress.get(a.id, {})
			for key in found:
				if facts.has(key):
					var fact := Label.new()
					fact.text = facts[key]
					fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					fact.add_theme_font_size_override("font_size", 13)
					words.add_child(fact)
		row.add_child(words)
		var action := Button.new()
		action.name = "Select"
		action.theme_type_variation = "ChipButton"
		action.text = "DONE" if a.done else ("ACTIVE" if a.selected else ("UNLOCK LATER" if a.locked else "SELECT"))
		action.disabled = a.done or a.selected or a.locked or a.total == 0
		action.tooltip_text = "Zoo exhibits are being prepared." if a.total == 0 else ("Finish the story milestone first." if a.locked else "")
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action.pressed.connect(func():
			ex.minigames.select(a.id)
			_refresh_activities(box))
		row.add_child(action)
		var count := Label.new()
		count.text = "%d / %d" % [a.found, a.total]
		count.theme_type_variation = "SmallCaps"
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(count)
		card.add_child(row)
		box.add_child(card)

func _rule() -> TextureRect:
	var r := TextureRect.new()
	r.texture = MENUS._gradient(Vector2(1, 0), [[0.0, Color(MENUS.ACCENT, 0.85)], [0.6, Color(MENUS.ACCENT, 0.4)], [1.0, Color(MENUS.ACCENT, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(320, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r

func _section(title: String, line: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var h := Label.new()
	h.text = title
	h.theme_type_variation = "Heading"
	h.add_theme_font_size_override("font_size", 24)
	row.add_child(h)
	v.add_child(row)
	var l := Label.new()
	l.text = line
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.7))
	v.add_child(l)
	return v

static func card_box(seen: bool) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.2, 0.135, 0.085, 0.62) if seen else Color(MENUS.INK, 0.45)
	b.border_color = Color(MENUS.ACCENT, 0.4 if seen else 0.14)
	b.set_border_width_all(1)
	b.set_corner_radius_all(6)
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 10
	b.content_margin_bottom = 12
	return b

func _species_card(s: Dictionary, seen: Dictionary) -> PanelContainer:
	var c := PanelContainer.new()
	c.name = s.id
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_stylebox_override("panel", card_box(not seen.is_empty()))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var n := Label.new()
	n.name = "Name"
	n.text = s.name
	n.theme_type_variation = "Heading"
	n.add_theme_font_size_override("font_size", 20)
	n.add_theme_constant_override("shadow_outline_size", 0)
	if seen.is_empty():
		n.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	v.add_child(n)
	var w := Label.new()
	w.text = s.seen.to_upper()
	w.theme_type_variation = "SmallCaps"
	w.add_theme_font_size_override("font_size", 12)
	w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.62))
	v.add_child(w)
	var f := Label.new()
	f.name = "Fact"
	f.text = s.fact if seen else "Not seen yet."
	f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f.add_theme_font_size_override("font_size", 15)
	if seen.is_empty():
		f.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.45))
	v.add_child(f)
	if seen:
		var st := Label.new()
		st.name = "Stamp"
		st.text = ("First seen at %s, %s" % [seen.get("place", "Greenville"), seen.get("short", seen.get("date", ""))]).to_upper()
		st.theme_type_variation = "SmallCaps"
		st.add_theme_font_size_override("font_size", 12)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(st)
	c.add_child(v)
	return c

func _spot_card(s: Dictionary, found: Dictionary) -> PanelContainer:
	var c := PanelContainer.new()
	c.name = s.id
	c.add_theme_stylebox_override("panel", card_box(not found.is_empty()))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	var n := Label.new()
	n.name = "Name"
	n.text = s.name if found else "An undiscovered place"
	n.theme_type_variation = "Heading"
	n.add_theme_font_size_override("font_size", 20)
	n.add_theme_constant_override("shadow_outline_size", 0)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if found.is_empty():
		n.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	row.add_child(n)
	if found:
		var sw := ColorRect.new()  # the frame's colours, a small swatch
		sw.color = Color(s.reward.border)
		sw.custom_minimum_size = Vector2(22, 22)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var inner := ColorRect.new()
		inner.color = Color(s.reward.rule)
		inner.position = Vector2(6, 6)
		inner.size = Vector2(10, 10)
		sw.add_child(inner)
		row.add_child(sw)
	v.add_child(row)
	var l := Label.new()
	l.name = "Lore"
	l.text = s.lore if found else s.hint
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	if found.is_empty():
		l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	v.add_child(l)
	if found:
		var st := Label.new()
		st.name = "Stamp"
		st.text = ("Found %s, %s  ·  %s frame" % [found.get("short", ""), found.get("clock", ""), s.reward.name]).to_upper()
		st.theme_type_variation = "SmallCaps"
		st.add_theme_font_size_override("font_size", 12)
		v.add_child(st)
	c.add_child(v)
	return c
