# The Wardrobe screen (title menu Wardrobe, pause menu Wardrobe; docs/CHECKPOINT-wardrobe.md). In the menus theme:
# a Fraunces heading, Source Sans small-caps labels, gold focus, rounded panels. Pickers for Build, Skin (7 swatches),
# Hair (9 styles), Hair colour (6 swatches), Face (4 per build), Outfit (12), Glasses (12 pairs, 9 frame colors) and a live turntable preview of the
# rider (a SubViewport with the build's glb, the idle clip, the look applied through player.gd apply_look; headless:
# no viewport). Randomise, Done. Done commits the look: save["appearance"] (+ the legacy "outfit"), the local rider and
# the co-op host (net.gd send_appearance). Esc / Back also leaves (it keeps the edit). b39: New Game opens it as "Your
# rider" (Back / Randomise / Start game); each slot keeps its own look; phones in portrait stack preview over list.
extends Control

const MENUS = preload("res://ui/menus.gd")
const PLAYER = preload("res://player/player.gd")
const GEAR = preload("res://player/gear_visuals.gd")
const FACE := PI + deg_to_rad(9.0)   # rest pose: a front three-quarter view (the glbs face -Z, the camera sits on +Z)
const SWAY := deg_to_rad(22.0)        # the turntable rocks +-22 deg around it, so the face and outfit front stay in view
const SWAY_HZ := 0.07
var _t := 0.0

signal done(look: Dictionary)
signal cancelled                 # b39 new game: Back returns to the difficulty / mode step

var menus: Node
var look := {}
var rows := {}                 # key -> {label: Label, value: Label, buttons: Array}
var preview: SubViewport
var stage: Node3D
var studio: Control
var _spin := 0.
var _since_turn := 10.
var _touch_id := -1
var _dragging := false
var _zoom: Tween
var _changing_view := false
var _still: bool = preload("res://player/feel_prefs.gd").reduce_motion()
var rider: Node3D
var _rider_build := ""
var new_game := false            # b39: opened by New Game (Back / Randomise / Start game; heading "Your rider")
var dp := 1.0
var panel: PanelContainer
var box: SubViewportContainer
var rows_box: GridContainer
var scroll: ScrollContainer
var footer: HBoxContainer
var intro: Label
var arrangement := ""            # b40 UX: the arrangement _layout chose ("roomy", "tight", "two_col", ...; checks)
var _laying := false
var guest_player := 0
var pad_device := -1
var foreign_pad := Callable()
var preview_camera: Camera3D
var party_mode := false
var page := 0                  # which of the tabs is open
var dress_up := true            # the first tab: the whole rider is in view, the others look at the head
var tab_buttons: Array[Button]=[]
var costume_cards := {}
var costume_grid: GridContainer
var outfit_cards := {}
var glasses_cards := {}
var _own_frame_color := false    # she chose a color herself: the next pair keeps it
var look_caption: Label
const DRESS_ROWS := ["costume","head","outfit","trailkit"]
const GLASSES_ROWS := ["glasses","glasses_colour"]

func _init(m: Node, start: Dictionary, opts := {}):
	menus = m
	party_mode = bool(opts.get("party_mode", false))
	look = PLAYER.normalize(start)
	if not party_mode:
		look.gear = look.get("gear", {}).duplicate()
		for slot in look.gear.keys():
			if str(look.gear[slot]).begins_with("party_") or slot == "trailkit": look.gear.erase(slot)
	_own_frame_color = look.glasses != "none" and look.glasses_colour != _pair_color(look.glasses)
	new_game = bool(opts.get("new_game", false))
	guest_player = int(opts.get("guest_player", 0))
	pad_device = int(opts.get("pad_device", -1))
	foreign_pad = opts.get("foreign_pad", Callable())
	name = "Wardrobe"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_meta("on_back", back)

func _ready():
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = menus.touch_theme(dp) if touch and menus and menus.has_method("touch_theme") else MENUS.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	studio = preload("res://ui/fitting_room.gd").new()
	studio.name = "BikeShop"
	add_child(studio)
	panel = PanelContainer.new()
	panel.name = "Panel"
	var dressing_style:=StyleBoxFlat.new()
	dressing_style.bg_color=MENUS.PINE; dressing_style.border_color=MENUS.TEXT
	dressing_style.shadow_color=Color("27170d55"); dressing_style.shadow_size=12; dressing_style.shadow_offset=Vector2(0,6)
	dressing_style.set_border_width_all(3); dressing_style.set_corner_radius_all(28)
	dressing_style.content_margin_left=22*dp; dressing_style.content_margin_right=22*dp
	dressing_style.content_margin_top=18*dp; dressing_style.content_margin_bottom=18*dp
	panel.add_theme_stylebox_override("panel",dressing_style)
	# b40 UX: heading on top, the pickers in a scroll (only a last resort: _layout picks a denser arrangement first) and
	# the Back / Randomise / Start footer pinned under them, so Start is always on screen at every size.
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", int(7 * dp))
	var sc: ScrollContainer = preload("res://ui/touch_scroll.gd").new() if touch else ScrollContainer.new()
	sc.name = "Scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll = sc
	var v := GridContainer.new()
	rows_box = v
	v.name = "Rows"
	v.columns = 1
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("v_separation", 7)
	v.add_theme_constant_override("h_separation", int(22 * dp))
	var head := Label.new()
	head.name = "Heading"
	head.theme_type_variation = "Heading"
	head.add_theme_font_size_override("font_size",roundi(36*dp))
	head.text = ("Player %d · Your rider" % guest_player if guest_player > 0 else "Your rider") if not party_mode else "Party dressing room"
	body.add_child(head)
	body.add_child(_rule())
	var tabs:=HBoxContainer.new()
	tabs.name="WardrobeTabs"
	tabs.set_meta("pad_tabs",true)
	tabs.add_theme_constant_override("separation",8)
	var group:=ButtonGroup.new()
	for index in 3:
		var tab:=Button.new()
		tab.name=["DressUpTab","FaceHairTab","GlassesTab"][index]
		tab.text=["Dress up" if party_mode else "Outfits","Face & hair","Glasses"][index]
		tab.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.toggle_mode=true; tab.button_group=group
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y=44*dp
		tab.button_pressed=index==0
		tab.pressed.connect(func(): select_tab(index))
		tabs.add_child(tab); tab_buttons.append(tab)
	body.add_child(tabs)
	tabs.visible = true
	look_caption=Label.new(); look_caption.name="LookCaption"
	look_caption.add_theme_color_override("font_color",Color("ffe1a6"))
	look_caption.add_theme_font_size_override("font_size",roundi(15*dp))
	look_caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(look_caption)
	look_caption.visible = party_mode
	if new_game and party_mode:
		var sub := Label.new()
		sub.name = "Intro"
		sub.text = "Pick a costume, mix in a hat, and make it yours."
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_size_override("font_size",roundi(15*dp))
		sub.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
		body.add_child(sub)
		intro = sub
	var w := PLAYER.wardrobe()
	v.add_child(_row_choice("build", "Body type", w.get("builds", []).map(func(b): return [b.id, "Masculine" if b.id == "male" else "Feminine"])))
	v.add_child(_row_swatches("skin_tone", "Skin", w.get("skin_tones", [])))
	v.add_child(_row_stepper("hair", "Hair", w.get("hair", [])))
	v.add_child(_row_swatches("hair_colour", "Hair color", w.get("hair_colours", [])))
	v.add_child(_row_stepper("face", "Face", []))
	if party_mode:
		v.add_child(_row_costumes())
		v.add_child(_row_stepper("head", "Hat", _options("head")))
	if party_mode:
		v.add_child(_row_stepper("outfit", "Outfit", w.get("outfits", [])))
	else:
		v.add_child(_closet("outfit", "Clothes", 4, w.outfits, outfit_cards, func(o): return preload("res://ui/closet_icons.gd").patch(o.id)))
	if party_mode: v.add_child(_row_stepper("trailkit", "Trail kit", _options("trailkit")))
	v.add_child(_closet("glasses", "Pairs", 5, w.glasses, glasses_cards, func(o):
		var paint: Dictionary = w.glasses_colours[o.get("colour", 0)]
		return preload("res://ui/closet_icons.gd").glasses(o.id, Color(paint.get("blend", paint.srgb)))))
	v.add_child(_row_swatches("glasses_colour", "Frame color", w.glasses_colours))
	var room := Control.new()   # keeps the ring round the chosen color off the buttons below
	room.custom_minimum_size.y = 4 * dp
	rows.glasses_colour.box.add_child(room)
	sc.add_child(v)
	body.add_child(sc)
	var buttons := HBoxContainer.new()
	buttons.name = "Footer"
	buttons.add_theme_constant_override("separation", 10)
	var acts: Array = [["Back", back], ["Randomize", randomise], ["Start", finish]] if new_game else [["Randomize", randomise], ["Done", finish]]
	if guest_player > 0: acts = [["Keep look", back], ["Randomize", randomise], ["Done", finish]]
	for b in acts:
		var bt := Button.new()
		bt.name = b[0]
		bt.text = "Start game" if b[0] == "Start" else b[0]
		if touch: bt.custom_minimum_size.y = ceilf(48 * dp)
		bt.alignment = HORIZONTAL_ALIGNMENT_CENTER
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.pressed.connect(b[1])
		buttons.add_child(bt)
	footer = buttons
	body.add_child(buttons)
	panel.add_child(body)
	add_child(panel)
	if DisplayServer.get_name() != "headless":
		_build_preview()
	_refresh()
	select_tab(true)
	get_viewport().size_changed.connect(_layout)
	v.minimum_size_changed.connect(_layout.call_deferred)
	tab_buttons[0].grab_focus.call_deferred()

# b39: landscape keeps the list on the left and the turntable on the right; portrait (phones) stacks the turntable over
# the list, both full width.
# b40 UX (Bennett had to scroll to reach Start): the panel tries denser arrangements until the whole thing fits the
# screen: roomy (one column, intro line) -> tight (no intro, closer rows) -> two columns (a wider panel, the turntable
# gets narrower; in portrait it also gets shorter). The footer is outside the scroll, so even the last resort keeps
# Start on screen; the scroll then only moves the pickers.
const MODES := [["roomy", 1, true, 7], ["tight", 1, false, 3], ["two_col", 2, false, 4]]
func _layout():
	# Back queues deletion before a same-frame viewport resize/minimum-size flush.
	# Dismissed controls must not enqueue fresh deferred layout work.
	if _laying or panel == null or not is_inside_tree() or is_queued_for_deletion(): return
	_laying = true
	var s := get_viewport().get_visible_rect().size
	var portrait := s.y > s.x * 1.05
	for card in outfit_cards.values():
		card.custom_minimum_size.y = clampf(s.y*.12,52*dp,98*dp)
	for card in glasses_cards.values():
		card.custom_minimum_size.y = clampf(s.y*.1,52*dp,78*dp)
	var narrow := s.x < 480.0 * dp
	for index in 3:  # three words side by side on a phone: smaller, without the little pictures
		var tab := tab_buttons[index]
		tab.icon = null if narrow else (preload("res://ui/closet_icons.gd").glasses_tab(int(22*dp),MENUS.ACCENT) if index == 2 else preload("res://ui/icons.gd").texture(["shirt","person"][index],int(22*dp),MENUS.ACCENT))
		tab.add_theme_font_size_override("font_size",roundi((15 if narrow else 18)*dp))
		for state in ["normal","hover","pressed","hover_pressed","focus"]:
			tab.remove_theme_stylebox_override(state)
			if not narrow: continue
			var style := tab.get_theme_stylebox(state).duplicate()
			style.content_margin_left = 6 * dp
			style.content_margin_right = 6 * dp
			tab.add_theme_stylebox_override(state,style)
	footer.add_theme_constant_override("separation", 6 if narrow else 10)
	for button: Button in footer.get_children():
		button.add_theme_font_size_override("font_size", int((16 if narrow else 22) * dp))
		for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
			var style := theme.get_stylebox(style_name, "Button").duplicate() as StyleBox
			if button.name in ["Start","Done"] and style is StyleBoxFlat:
				style.bg_color = MENUS.ACCENT if style_name == "normal" else MENUS.GOLD
				style.border_color = MENUS.TEXT
				for state in ["normal","focus","hover","pressed"]:
					button.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",MENUS.INK)
			if narrow:
				style.content_margin_left = 8 * dp
				style.content_margin_right = 8 * dp
			button.add_theme_stylebox_override(style_name, style)
	var m := 16.0 * dp
	var edge := minf(16.0 * dp, s.y * 0.03)
	var chosen := ""
	var fit := Vector2.ZERO
	var tries: Array = []
	for md in MODES:
		if page != 1 and md[1]>1: continue
		tries.append([md, 0.36 if md[0] == "roomy" else 0.3])
	if portrait: tries.append([MODES[1], 0.22])
	for t in tries:
		var md: Array = t[0]
		if portrait and md[1] > 1: continue # two wide steppers cannot fit a phone; scroll the single column instead
		_apply_mode(md)
		var need := _needed(((s.x - 2.0 * m) if portrait else minf(470.0 * dp, s.x * 0.5)) - 48.0)
		var avail_h: float = (s.y * (1.0 - t[1]) - m) if portrait else (s.y - 2.0 * edge)
		# At enlarged UI sizes, use some outer margin before requiring picker scrolling.
		# Keep at least eight logical pixels above and below the complete wardrobe.
		if not portrait and need.y > avail_h and need.y <= s.y - 16.0 * dp:
			avail_h = need.y
		var max_w: float = (s.x - 2.0 * m) if portrait else (minf(470.0 * dp, s.x * 0.5) if md[1] == 1 else s.x * 0.72)
		chosen = md[0]
		fit = Vector2(max_w, minf(need.y, avail_h))
		if portrait: fit.y = avail_h
		if need.y <= avail_h and need.x <= max_w + 0.5:
			if portrait: _preview_frac = t[1]
			break
		if portrait: _preview_frac = t[1]
	arrangement = chosen
	if portrait:
		panel.anchor_left = 0.0; panel.anchor_right = 1.0; panel.anchor_top = _preview_frac; panel.anchor_bottom = 1.0
		panel.offset_left = m; panel.offset_right = -m; panel.offset_top = 0; panel.offset_bottom = -m
	else:
		var base := minf(470.0 * dp, s.x * 0.5)
		var w := clampf(_needed(base - 48.0).x, base, maxf(base, fit.x))
		panel.anchor_left = 0.0; panel.anchor_right = 0.0; panel.anchor_top = 0.0; panel.anchor_bottom = 0.0
		panel.offset_left = minf(72.0, s.x * 0.05); panel.offset_right = panel.offset_left + w
		panel.offset_top = (s.y - fit.y) * 0.5; panel.offset_bottom = panel.offset_top + fit.y
	if box:
		if portrait:
			box.anchor_left = 0.1; box.anchor_right = 0.9; box.anchor_top = 0.0; box.anchor_bottom = _preview_frac
		else:
			box.anchor_left = clampf((panel.offset_right + 8.0) / maxf(s.x, 1.0), 0.3, 0.86); box.anchor_right = 0.995
			box.anchor_top = .04 if dress_up else 0.
			box.anchor_bottom = .96 if dress_up else 1.
		for k in ["offset_left", "offset_right", "offset_top", "offset_bottom"]: box.set(k, 0.0)
		studio.frame(box.get_rect(),not dress_up)
		_fit_preview_camera.call_deferred()
	# a grid keeps a width it had in a wider arrangement until its parent sorts again: shrink it to fit now
	rows_box.size = Vector2(0.0, rows_box.size.y)
	scroll.queue_sort()
	scroll.clip_contents = portrait or _needed().y > fit.y + 1.0   # when all of it fits, the cursor's ring may reach past the edge
	_laying = false

var _preview_frac := 0.36

# Lays the rows out for one arrangement: [name, columns, intro shown, row separation].
const ORDER_1 := ["costume","head","outfit","trailkit","build", "skin_tone", "hair", "hair_colour", "face", "glasses", "glasses_colour"]
const ORDER_2 := ["build", "hair", "skin_tone", "face", "hair_colour", "costume","head","outfit", "trailkit", "glasses", "glasses_colour"]  # two columns: the look / the styles
func _apply_mode(md: Array):
	rows_box.columns = md[1]
	var order: Array = ORDER_2 if md[1] == 2 else ORDER_1
	var position := 0
	for key in (order if party_mode else ["build", "skin_tone", "hair", "hair_colour", "face", "outfit", "glasses", "glasses_colour"]):
		if rows.has(key) and rows[key].has("box"):
			rows_box.move_child(rows[key].box, position)
			position += 1
	rows_box.add_theme_constant_override("v_separation", int(md[3] * dp))
	for key in SWATCHES:  # smaller swatches side by side with the steppers
		if not rows.has(key): continue
		var compact: bool = md[1] == 2 or get_viewport().get_visible_rect().size.x < 480.0 * dp
		var sw: float = 31.0 if compact else 38.0
		for b in rows[key].buttons: (b as Control).custom_minimum_size = Vector2(sw, sw) * dp
		if rows[key].buttons.size() > 0: rows[key].buttons[0].get_parent().add_theme_constant_override("separation", int((6 if compact else mini(10, 72 / rows[key].buttons.size())) * dp))
	if intro: intro.visible = md[2]

# The panel's full size for the current arrangement: its own frame and fixed parts plus every picker row (the scroll
# itself asks for no height).
# An autowrapped label measures one word per line until it has a width, so the intro is measured at the given width.
func _needed(text_w := 0.0) -> Vector2:
	var pm := panel.get_combined_minimum_size()
	var rm := rows_box.get_combined_minimum_size()
	if intro and intro.visible:
		pm.x -= intro.get_combined_minimum_size().x
		pm.y -= intro.get_combined_minimum_size().y
		var f := intro.get_theme_font("font")
		var fs := intro.get_theme_font_size("font_size")
		var w := maxf(text_w if text_w > 0.0 else panel.size.x - 48.0, 120.0)
		pm.y += f.get_multiline_string_size(intro.text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y + 4.0
	return Vector2(maxf(pm.x, rm.x + 48.0), pm.y + rm.y)

func back():
	if new_game or guest_player > 0:
		cancelled.emit()
		queue_free()
	else:
		finish()

func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(MENUS.ACCENT, 0.45)
	r.custom_minimum_size = Vector2(260, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r

func _head(key: String, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.theme_type_variation = "SmallCaps"
	l.add_theme_font_size_override("font_size",roundi(14*dp))
	l.text = text.to_upper()
	h.add_child(l)
	var val := Label.new()
	val.name = "Value"
	val.theme_type_variation = "SmallCaps"
	val.add_theme_font_size_override("font_size",roundi(13*dp))
	val.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.72))
	h.add_child(val)
	rows[key] = {"label": l, "value": val, "buttons": []}
	return h

# Build: two chips (a toggle group).
func _row_choice(key: String, text: String, opts: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = text.replace(" ", "")
	v.add_child(_head(key, text))
	rows[key].box = v
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for o in opts:
		var b := Button.new()
		b.name = o[0]
		b.text = o[1]
		b.add_theme_font_size_override("font_size",roundi(18*dp))
		b.theme_type_variation = "ChipButton"
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): set_value(key, o[0]))
		h.add_child(b)
		rows[key].buttons.append(b)
	v.add_child(h)
	return v

const SWATCHES := ["skin_tone", "hair_colour", "glasses_colour"]
# Skin / hair / frame colour: round swatches; the chosen one wears a gold ring.
func _row_swatches(key: String, text: String, opts: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = text.replace(" ", "")
	v.add_child(_head(key, text))
	rows[key].box = v
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.name = "Swatches"
	h.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	for i in opts.size():
		var b := Button.new()
		b.name = "s%d" % i
		b.tooltip_text = opts[i].display
		b.custom_minimum_size = Vector2(38, 38) * dp
		b.toggle_mode = true
		b.button_group = group
		var c := Color(opts[i].srgb)
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = c if st != "focus" else Color(0, 0, 0, 0)
			sb.set_corner_radius_all(int(19 * dp))
			sb.anti_aliasing = true
			sb.set_border_width_all(3 if st in ["pressed", "hover_pressed", "focus"] else (2 if st == "hover" else 1))
			sb.border_color = MENUS.ACCENT if st in ["pressed", "hover_pressed", "focus"] else Color(MENUS.TEXT, 0.55 if st == "hover" else 0.3)
			if st in ["pressed", "hover_pressed"]:
				sb.expand_margin_left = 3
				sb.expand_margin_right = 3
				sb.expand_margin_top = 3
				sb.expand_margin_bottom = 3
			if st == "focus":  # b48: the pad cursor is a wider pale-gold halo outside the chosen ring, never mistaken for it
				sb.border_color = MENUS.GOLD
				sb.set_border_width_all(int(maxf(2.0, 2.0 * dp)))
				sb.set_corner_radius_all(int(24 * dp))
				for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: sb.set_expand_margin(side, 5.0 * dp)
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func(): set_value(key, i))
		h.add_child(b)
		rows[key].buttons.append(b)
	v.add_child(h)
	return v

# A pair of arrows frames the current choice.
func _row_stepper(key: String, text: String, _opts: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = text.replace(" ", "")
	v.add_child(_head(key, text))
	rows[key].box = v
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for d: int in [-1, 1]:
		var b := Button.new()
		b.name = "Prev" if d<0 else "Next"
		var action := ("Previous " if d<0 else "Next ")+text.to_lower()
		preload("res://ui/arrow_button.gd").fit(b,Vector2i(d,0),action,dp)
		b.pressed.connect(func(): step(key,d))
		rows[key].buttons.append(b)
		if d<0:
			h.add_child(b)
			var name_l := Label.new()
			name_l.name = "Name"
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # b40: a long outfit name never widens the panel
			name_l.custom_minimum_size.x = 160.0 * dp
			name_l.add_theme_font_size_override("font_size",roundi(19*dp))
			h.add_child(name_l)
			rows[key].name = name_l
		else:
			h.add_child(b)
	v.add_child(h)
	return v

func _options(key: String) -> Array:  # [{id, display}] for a stepper
	var w := PLAYER.wardrobe()
	match key:
		"head", "costume":
			var options: Array=[{"id":"","display":"No hat" if key=="head" else "My clothes"}]
			for entry: Dictionary in GEAR.items().values():
				if str(entry.get("slot",""))!=key: continue
				if key=="head" and not str(entry.id).begins_with("party_hat_") and entry.id!=GEAR.equipped(look,"head"): continue
				options.append({"id":entry.id,"display":entry.name})
			return options
		"trailkit":
			var options := [{"id": "", "display": "None"}]
			for id in ["trailkit_sunset_scarf", "trailkit_picnic_pack", "trailkit_firefly_wings"]:
				var entry := GEAR.item(id)
				if not entry.is_empty(): options.append({"id": id, "display": entry.name})
			return options
		"face": return w.get("faces", {}).get(look.build, [])
		"glasses": return w.get("glasses", [])
		"hair": return w.get("hair", [])
		"outfit": return w.get("outfits", [])
	return []

func step(key: String, d: int):
	var opts := _options(key)
	if opts.is_empty():
		return
	var selected = GEAR.equipped(look, key) if key in ["trailkit","head","costume"] else look[key]
	var i: int = opts.map(func(e): return e.id).find(selected)
	set_value(key, opts[(i + d + opts.size()) % opts.size()].id)

func set_value(key: String, v):
	var a := look.duplicate()
	if key in ["trailkit","head","costume"]:
		a.gear = a.get("gear", {}).duplicate()
		if v == "": a.gear.erase(key)
		else: a.gear[key] = v
		if key=="costume" and v!="":
			var entry:=GEAR.item(str(v))
			a.outfit=entry.get("outfit","casual")
			if str(entry.get("hat",""))!="": a.gear.head=entry.hat
	else: a[key] = v
	if key == "glasses_colour": _own_frame_color = true
	if key == "glasses" and not _own_frame_color:
		a.glasses_colour = _pair_color(v)
	look = PLAYER.normalize(a)  # a face that the new build lacks falls back to Classic
	_refresh()

# The color a pair starts with, as its card shows it.
func _pair_color(id: String) -> int:
	for pair in _options("glasses"): if pair.id == id: return pair.get("colour", 0)
	return 0

func randomise():
	var w := PLAYER.wardrobe()
	var kit = _options("trailkit").pick_random().id if party_mode else ""
	var b: String = ["male", "female"].pick_random()
	look = PLAYER.normalize({"build": b, "skin_tone": randi() % w.skin_tones.size(), "hair_colour": randi() % w.hair_colours.size(),
		"hair": PLAYER.ids("hair").pick_random(), "face": PLAYER.ids("faces", b).pick_random(), "outfit": PLAYER.ids("outfits").pick_random(), "gear": {"trailkit": kit}}.merged(PLAYER.random_glasses()))
	if party_mode and randf()<.8:
		var costumes: Array=GEAR.PARTY_ITEMS.filter(func(entry): return entry.slot=="costume")
		var chosen: Dictionary=costumes.pick_random()
		look.gear=look.get("gear",{}).duplicate()
		look.gear.costume=chosen.id; look.gear.head=chosen.hat; look.outfit=chosen.outfit
		look=PLAYER.normalize(look)
	_refresh()

func finish():
	done.emit(look)
	queue_free()

func _unhandled_input(e: InputEvent):
	if guest_player > 0 and pad_input(e):
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()

# A joining rider's wardrobe belongs to that controller; shared menus resume afterward.
func pad_input(e: InputEvent) -> bool:
	if guest_player <= 0: return false
	if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and e.device == pad_device: return false
	if foreign_pad.is_valid(): foreign_pad.call(e)
	return true

func _display(key: String) -> String:
	var w := PLAYER.wardrobe()
	match key:
		"build": return "Masculine" if look.build == "male" else "Feminine"
		"skin_tone": return w.skin_tones[look.skin_tone].display
		"hair_colour": return w.hair_colours[look.hair_colour].display
		"glasses_colour": return w.glasses_colours[look.glasses_colour].display if look.glasses != "none" else ""
	for e in _options(key):
		if e.id == (GEAR.equipped(look, key) if key in ["trailkit","head","costume"] else look[key]):
			return e.display
	return ""

func _refresh():
	for key in rows:
		var r: Dictionary = rows[key]
		r.value.text = ("\u00B7  " + _display(key)).to_upper() if key == "build" or key in SWATCHES else ""
		if r.has("name"):
			r.name.text = _display(key)
		if key == "build":
			for b in r.buttons: b.set_pressed_no_signal(b.name == look.build)
		elif key in SWATCHES:
			for i in r.buttons.size(): r.buttons[i].set_pressed_no_signal(i == look[key])
	# Without glasses there is nothing to color: the row keeps its place, so the panel does not jump.
	rows.glasses_colour.box.modulate.a = 0.0 if look.glasses == "none" else 1.0
	for b: Button in rows.glasses_colour.buttons:
		b.disabled = look.glasses == "none"
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE if b.disabled else Control.MOUSE_FILTER_STOP
	for id in glasses_cards: glasses_cards[id].set_pressed_no_signal(id == look.glasses)
	if key_note():
		rows.hair.value.text = "\u00B7  TUCKED UNDER YOUR HAT"
	var chosen:=GEAR.equipped(look,"costume")
	for id in outfit_cards: outfit_cards[id].set_pressed_no_signal(id==look.outfit)
	for id in costume_cards:
		costume_cards[id].set_pressed_no_signal(id==chosen)
	if look_caption:
		look_caption.text=(GEAR.item(chosen).name+" · "+str(GEAR.item(chosen).get("hint",""))) if chosen!="" else ("Your clothes. Your chaos." if party_mode else "Everyday clothes · Ready to explore")
	_update_preview()

func key_note() -> bool:
	return PLAYER.helmet(look.outfit) or GEAR.equipped(look,"head")!=""

# --- live preview -----------------------------------------------------------------------------------------

# Drag anywhere on the turntable. Left/right on the right stick use the
# same angular speed on Steam Deck and on an individual guest's controller.
func turn_preview(angle: float):
	if not stage or is_zero_approx(angle): return
	if not _still and _since_turn>2.:
		_spin = wrapf(stage.rotation.y-FACE,-PI,PI)
	_spin = wrapf(_spin+angle,-PI,PI)
	_since_turn = 0.
	stage.rotation.y = FACE+_spin

func _turn_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventScreenTouch:
		if event.pressed and _touch_id<0: _touch_id = event.index
		elif event.index==_touch_id: _touch_id = -1
	elif event is InputEventMouseMotion and _dragging and _touch_id<0:
		turn_preview(event.relative.x*TAU/maxf(1.,box.size.x))
	elif event is InputEventScreenDrag and event.index==_touch_id:
		turn_preview(event.relative.x*TAU/maxf(1.,box.size.x))

func _build_preview():
	box = SubViewportContainer.new()
	box.name = "Preview"
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	box.gui_input.connect(_turn_input)
	preview = SubViewport.new()
	preview.own_world_3d = true
	preview.transparent_bg = true
	preview.msaa_3d = Viewport.MSAA_4X
	box.add_child(preview)
	add_child(box)
	stage = Node3D.new()
	stage.rotation.y = FACE
	preview.add_child(stage)
	preview_camera = Camera3D.new()
	preview_camera.fov = 26.0
	preview_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	preview.add_child(preview_camera)
	preview.size_changed.connect(_fit_preview_camera)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffebc9")
	sun.light_energy = 1.6
	sun.rotation_degrees = Vector3(-34, 40, 0)
	preview.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("ffe1bf")
	rim.light_energy = 0.7
	rim.rotation_degrees = Vector3(-20, 200, 0)
	preview.add_child(rim)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.62, 0.52)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	preview.add_child(we)
	studio.pedestal(preview)

func _update_preview():
	if stage == null:
		return
	if rider == null or _rider_build != look.build:
		if rider:
			rider.queue_free()
		rider = PLAYER.wardrobe_rider(look)
		_rider_build = look.build
		if rider == null:
			return
		stage.add_child(rider)
		var ap: AnimationPlayer = rider.find_children("*", "AnimationPlayer", true, false).front() if rider.find_children("*", "AnimationPlayer", true, false) else null
		if ap and ap.has_animation("idle"):
			ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			ap.play("idle")
	else:
		PLAYER.apply_look(rider, look)
	_fit_preview_camera.call_deferred()

func _preview_bounds() -> AABB:
	var bounds := AABB()
	var has_bounds := false
	if rider:
		for mesh: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
			if not mesh.is_visible_in_tree() or mesh.mesh == null: continue
			var local: AABB = mesh.get_aabb()
			var transformed: AABB = (stage.global_transform.affine_inverse() * mesh.global_transform) * local
			bounds = bounds.merge(transformed) if has_bounds else transformed
			has_bounds = true
	return bounds if has_bounds else AABB(Vector3(-0.65, 0, -0.65), Vector3(1.3, 2.1, 1.3))

func _frame_selection():
	if not _changing_view: return
	_changing_view = false
	_fit_preview_camera(true)

func _fit_preview_camera(animate := false):
	# Changing anchors can deliver several size notifications before
	# containers finish sorting. Keep the outgoing frame until then.
	if _changing_view: return
	if preview_camera == null or preview == null or stage == null: return
	var bounds := _preview_bounds()
	var center_y := bounds.get_center().y
	var radius := 0.0
	for i in 8:
		var corner := bounds.get_endpoint(i)
		radius = maxf(radius, Vector2(corner.x, corner.z).length())
	var tangent := tan(deg_to_rad(preview_camera.fov) * 0.5)
	var aspect := float(preview.size.x) / maxf(1.0, preview.size.y)
	# Reserve head/foot room for idle motion, hair and the turntable's rotation.
	var distance := maxf(bounds.size.y * 0.5 / (tangent * 0.84), radius / (tangent * maxf(0.1, aspect) * 0.84)) + radius
	var to := Vector3(0,center_y,maxf(3.,distance))
	if not dress_up:
		# A closer framing on the face, hair and neckline. Reserve room
		# above tall buns and party hats at the current aspect ratio.
		var height := maxf(.45,bounds.size.y*.259)
		var depth := maxf(.36,radius*.76)
		to.y = bounds.end.y-height*.79
		to.z = maxf(height/(tangent*.94),depth/(tangent*maxf(.1,aspect)*.76))+depth
	if animate:
		if _zoom: _zoom.kill()
		_zoom = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_zoom.tween_property(preview_camera,"position",to,.24)
	elif not _zoom or not _zoom.is_running():
		preview_camera.position = to

func _process(dt):
	if not stage or not is_visible_in_tree(): return
	if guest_player<=0:
		var key := float(Input.is_physical_key_pressed(KEY_E))-float(Input.is_physical_key_pressed(KEY_Q))
		if key: turn_preview(key*dt*3.5)
	_t += dt
	if _dragging or _touch_id>=0: return
	_since_turn += dt
	if not _still and _since_turn>2.:
		var sway := SWAY if dress_up else SWAY*.52
		var target := FACE + sway * sin(TAU * SWAY_HZ * _t)
		stage.rotation.y = lerp_angle(stage.rotation.y,target,1.-exp(-4.2*dt))


# The number of a tab; true and false are the first two.
func select_tab(which: Variant):
	page = (0 if which else 1) if which is bool else int(which)
	var change := dress_up!=(page==0)
	_changing_view = change and stage != null and not _still
	dress_up = page==0
	for index in tab_buttons.size(): tab_buttons[index].set_pressed_no_signal(index==page)
	for key in rows: rows[key].box.visible = page==(0 if key in DRESS_ROWS else 2 if key in GLASSES_ROWS else 1)
	_layout()
	if _changing_view: _frame_selection.call_deferred()

# Where the cursor starts on a page opened with the shoulder buttons: on what she wears, so A never takes it off.
func page_focus() -> Control:
	for cards in [costume_cards, outfit_cards, glasses_cards]:
		for card: Button in cards.values():
			if card.button_pressed and card.is_visible_in_tree(): return card
	return null

# Picture cards with the name of the chosen one below.
func _closet(key: String, grid_name: String, columns: int, options: Array, cards: Dictionary, picture: Callable) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = key.capitalize()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation",roundi(12*dp))
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = columns
	grid.add_theme_constant_override("h_separation",roundi(9*dp))
	grid.add_theme_constant_override("v_separation",roundi(9*dp))
	v.add_child(grid)
	var caption := Label.new()
	caption.name = "Name"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",roundi(21*dp))
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(caption)
	rows[key] = {"box":v, "buttons":[], "value":caption, "name":caption}
	var group := ButtonGroup.new()
	for option in options:
		var b := Button.new()
		b.name = option.id
		b.tooltip_text = option.display
		b.accessibility_name = option.display
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(48,84)*dp
		b.icon = picture.call(option)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.expand_icon = true
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.toggle_mode = true
		b.button_group = group
		for state in ["normal","pressed","hover","hover_pressed","focus"]:
			var chosen: bool = state in ["pressed","hover_pressed"]
			var style := MENUS._box(MENUS.ACCENT if chosen else MENUS.TEXT,Color("fffef0"),2,16,7,7)
			if state == "focus" or state == "hover":
				style.bg_color = Color.TRANSPARENT if state=="focus" else MENUS.GOLD
				style.border_color = MENUS.ACCENT
				style.set_border_width_all(3)
				style.set_expand_margin_all(4)
			b.add_theme_stylebox_override(state,style)
		b.pressed.connect(func(): set_value(key,option.id))
		grid.add_child(b)
		rows[key].buttons.append(b)
		cards[option.id] = b
	return v

func _row_costumes() -> VBoxContainer:
	var row:=VBoxContainer.new(); row.name="CostumeCards"
	row.add_child(_head("costume","Costume closet")); rows.costume.box=row
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	costume_grid=GridContainer.new(); costume_grid.name="CostumeGrid"; costume_grid.columns=3
	costume_grid.add_theme_constant_override("h_separation",7)
	costume_grid.add_theme_constant_override("v_separation",7)
	costume_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(costume_grid)
	var entries: Array=[{"id":"","name":"My clothes","color":"5fc9b8","hint":"Mix your own look"}]
	entries.append_array(GEAR.PARTY_ITEMS.filter(func(entry): return entry.slot=="costume"))
	var group:=ButtonGroup.new()
	for entry: Dictionary in entries:
		var button:=Button.new()
		button.name="Costume_"+str(entry.id).trim_prefix("party_costume_")
		button.text=str(entry.name).replace(" ","\n")
		button.tooltip_text=str(entry.hint)
		button.toggle_mode=true; button.button_group=group
		button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size=Vector2(0,66)*dp
		button.add_theme_font_size_override("font_size",roundi(16*dp))
		var tint:=Color(str(entry.color))
		for state in ["normal","hover","pressed","hover_pressed","focus"]:
			var style:=StyleBoxFlat.new()
			style.bg_color=Color("433022") if state=="normal" else Color("674934")
			style.border_color=tint if state!="focus" else Color("fff3c6")
			style.set_border_width_all(3 if state in ["pressed","hover_pressed","focus"] else 1)
			style.set_corner_radius_all(10)
			style.content_margin_left=5*dp; style.content_margin_right=5*dp
			style.content_margin_top=7*dp; style.content_margin_bottom=7*dp
			button.add_theme_stylebox_override(state,style)
		button.pressed.connect(func(): set_value("costume",entry.id))
		costume_grid.add_child(button); costume_cards[entry.id]=button; rows.costume.buttons.append(button)
	return row
