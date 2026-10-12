# The Wardrobe screen (title menu Wardrobe, pause menu Wardrobe; docs/CHECKPOINT-wardrobe.md). In the menus theme:
# a Fraunces heading, Source Sans small-caps labels, gold focus, rounded panels. Pickers for Build, Skin (7 swatches),
# Hair (9 styles), Hair colour (6 swatches), Face (4 per build), Outfit (12) and a live turntable preview of the
# rider (a SubViewport with the build's glb, the idle clip, the look applied through player.gd apply_look; headless:
# no viewport). Randomise, Done. Done commits the look: save["appearance"] (+ the legacy "outfit"), the local rider and
# the co-op host (net.gd send_appearance). Esc / Back also leaves (it keeps the edit). b39: New Game opens it as "Your
# rider" (Back / Randomise / Start game); each slot keeps its own look; phones in portrait stack preview over list.
extends Control

const MENUS = preload("res://ui/menus.gd")
const PLAYER = preload("res://player/player.gd")
const GEAR = preload("res://player/gear_visuals.gd")
const FACE := PI + deg_to_rad(28.0)   # rest pose: a front three-quarter view (the glbs face -Z, the camera sits on +Z)
const SWAY := deg_to_rad(35.0)        # the turntable rocks +-35 deg around it, so the face and outfit front stay in view
const SWAY_HZ := 0.07
var _t := 0.0

signal done(look: Dictionary)
signal cancelled                 # b39 new game: Back returns to the difficulty / mode step

var menus: Node
var look := {}
var rows := {}                 # key -> {label: Label, value: Label, buttons: Array}
var preview: SubViewport
var stage: Node3D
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

func _init(m: Node, start: Dictionary, opts := {}):
	menus = m
	look = PLAYER.normalize(start)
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
	var dim := ColorRect.new()  # over the title vista or the paused game
	dim.color = Color(MENUS.INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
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
	head.text = "Player %d's rider" % guest_player if guest_player > 0 else "Your rider" if new_game else "Wardrobe"
	body.add_child(head)
	body.add_child(_rule())
	if new_game:
		var sub := Label.new()
		sub.name = "Intro"
		sub.text = "Pick a body type and clothes for this game. You can change them any time in Pause → Wardrobe."
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
		body.add_child(sub)
		intro = sub
	var w := PLAYER.wardrobe()
	v.add_child(_row_choice("build", "Body type", w.get("builds", []).map(func(b): return [b.id, "Masculine" if b.id == "male" else "Feminine"])))
	v.add_child(_row_swatches("skin_tone", "Skin", w.get("skin_tones", [])))
	v.add_child(_row_stepper("hair", "Hair", w.get("hair", [])))
	v.add_child(_row_swatches("hair_colour", "Hair color", w.get("hair_colours", [])))
	v.add_child(_row_stepper("face", "Face", []))
	v.add_child(_row_stepper("outfit", "Outfit", w.get("outfits", [])))
	v.add_child(_row_stepper("trailkit", "Trail kit", _options("trailkit")))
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
	_layout()
	get_viewport().size_changed.connect(_layout)
	v.minimum_size_changed.connect(_layout.call_deferred)
	(rows.build.buttons[0] as Control).grab_focus.call_deferred()

# b39: landscape keeps the list on the left and the turntable on the right; portrait (phones) stacks the turntable over
# the list, both full width.
# b40 UX (Bennett had to scroll to reach Start): the panel tries denser arrangements until the whole thing fits the
# screen: roomy (one column, intro line) -> tight (no intro, closer rows) -> two columns (a wider panel, the turntable
# gets narrower; in portrait it also gets shorter). The footer is outside the scroll, so even the last resort keeps
# Start on screen; the scroll then only moves the pickers.
const MODES := [["roomy", 1, true, 7], ["tight", 1, false, 3], ["two_col", 2, false, 4]]
func _layout():
	if _laying or panel == null or not is_inside_tree(): return
	_laying = true
	var s := get_viewport().get_visible_rect().size
	var portrait := s.y > s.x * 1.05
	var narrow := s.x < 480.0 * dp
	footer.add_theme_constant_override("separation", 6 if narrow else 10)
	for button: Button in footer.get_children():
		button.add_theme_font_size_override("font_size", int((16 if narrow else 22) * dp))
		for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
			var style := theme.get_stylebox(style_name, "Button").duplicate() as StyleBox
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
			box.anchor_top = 0.04; box.anchor_bottom = 0.96
		for k in ["offset_left", "offset_right", "offset_top", "offset_bottom"]: box.set(k, 0.0)
	# a grid keeps a width it had in a wider arrangement until its parent sorts again: shrink it to fit now
	rows_box.size = Vector2(0.0, rows_box.size.y)
	scroll.queue_sort()
	_laying = false

var _preview_frac := 0.36

# Lays the rows out for one arrangement: [name, columns, intro shown, row separation].
const ORDER_1 := ["build", "skin_tone", "hair", "hair_colour", "face", "outfit", "trailkit"]
const ORDER_2 := ["build", "hair", "skin_tone", "face", "hair_colour", "outfit", "trailkit"]  # two columns: the look / the styles
func _apply_mode(md: Array):
	rows_box.columns = md[1]
	var order: Array = ORDER_2 if md[1] == 2 else ORDER_1
	for i in order.size():
		if rows.has(order[i]) and rows[order[i]].has("box"): rows_box.move_child(rows[order[i]].box, i)
	rows_box.add_theme_constant_override("v_separation", int(md[3] * dp))
	for key in ["skin_tone", "hair_colour"]:  # smaller swatches side by side with the steppers
		if not rows.has(key): continue
		var compact: bool = md[1] == 2 or get_viewport().get_visible_rect().size.x < 480.0 * dp
		var sw: float = 31.0 if compact else 38.0
		for b in rows[key].buttons: (b as Control).custom_minimum_size = Vector2(sw, sw) * dp
		if rows[key].buttons.size() > 0: rows[key].buttons[0].get_parent().add_theme_constant_override("separation", int((6 if compact else 10) * dp))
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
	l.text = text.to_upper()
	h.add_child(l)
	var val := Label.new()
	val.name = "Value"
	val.theme_type_variation = "SmallCaps"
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

# Skin / hair colour: round swatches; the chosen one wears a gold ring.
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

# Hair / face / outfit: a stepper ‹ name › (controller friendly: left / right on the arrows).
func _row_stepper(key: String, text: String, _opts: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = text.replace(" ", "")
	v.add_child(_head(key, text))
	rows[key].box = v
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for d in [[-1, "‹"], [1, "›"]]:
		var b := Button.new()
		b.name = "Prev" if d[0] < 0 else "Next"
		b.text = d[1]
		b.custom_minimum_size = Vector2(46, 40) * dp
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(func(): step(key, d[0]))
		rows[key].buttons.append(b)
		if d[0] < 0:
			h.add_child(b)
			var name_l := Label.new()
			name_l.name = "Name"
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # b40: a long outfit name never widens the panel
			name_l.custom_minimum_size.x = 160.0 * dp
			name_l.add_theme_font_size_override("font_size", 19)
			h.add_child(name_l)
			rows[key].name = name_l
		else:
			h.add_child(b)
	v.add_child(h)
	return v

func _options(key: String) -> Array:  # [{id, display}] for a stepper
	var w := PLAYER.wardrobe()
	match key:
		"trailkit":
			var options := [{"id": "", "display": "None"}]
			for id in ["trailkit_sunset_scarf", "trailkit_picnic_pack", "trailkit_firefly_wings"]:
				var entry := GEAR.item(id)
				if not entry.is_empty(): options.append({"id": id, "display": entry.name})
			return options
		"face": return w.get("faces", {}).get(look.build, [])
		"hair": return w.get("hair", [])
		"outfit": return w.get("outfits", [])
	return []

func step(key: String, d: int):
	var opts := _options(key)
	if opts.is_empty():
		return
	var selected = GEAR.equipped(look, "trailkit") if key == "trailkit" else look[key]
	var i: int = opts.map(func(e): return e.id).find(selected)
	set_value(key, opts[(i + d + opts.size()) % opts.size()].id)

func set_value(key: String, v):
	var a := look.duplicate()
	if key == "trailkit":
		a.gear = a.get("gear", {}).duplicate()
		if v == "": a.gear.erase("trailkit")
		else: a.gear.trailkit = v
	else: a[key] = v
	look = PLAYER.normalize(a)  # a face that the new build lacks falls back to Classic
	_refresh()

func randomise():
	var w := PLAYER.wardrobe()
	var kit = _options("trailkit").pick_random().id
	var b: String = ["male", "female"].pick_random()
	look = PLAYER.normalize({"build": b, "skin_tone": randi() % w.skin_tones.size(), "hair_colour": randi() % w.hair_colours.size(),
		"hair": PLAYER.ids("hair").pick_random(), "face": PLAYER.ids("faces", b).pick_random(), "outfit": PLAYER.ids("outfits").pick_random(), "gear": {"trailkit": kit}})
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
	for e in _options(key):
		if e.id == (GEAR.equipped(look, "trailkit") if key == "trailkit" else look[key]):
			return e.display
	return ""

func _refresh():
	for key in rows:
		var r: Dictionary = rows[key]
		r.value.text = ("\u00B7  " + _display(key)).to_upper() if key in ["build", "skin_tone", "hair_colour"] else ""
		if r.has("name"):
			r.name.text = _display(key)
		if key == "build":
			for b in r.buttons: b.set_pressed_no_signal(b.name == look.build)
		elif key in ["skin_tone", "hair_colour"]:
			for i in r.buttons.size(): r.buttons[i].set_pressed_no_signal(i == look[key])
	if key_note():
		rows.hair.value.text = "\u00B7  TUCKED UNDER THE HELMET"
	_update_preview()

func key_note() -> bool:
	return PLAYER.helmet(look.outfit)

# --- live preview -----------------------------------------------------------------------------------------

func _build_preview():
	box = SubViewportContainer.new()
	box.name = "Preview"
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.6
	sun.rotation_degrees = Vector3(-38, 32, 0)
	preview.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.75, 0.85, 1.0)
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
	var disc := MeshInstance3D.new()  # a soft warm pad under the feet
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.55
	cm.height = 0.02
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.12, 0.08, 0.05)
	dm.roughness = 1.0
	disc.material_override = dm
	disc.position.y = -0.01
	preview.add_child(disc)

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

func _fit_preview_camera():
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
	preview_camera.position = Vector3(0, center_y, maxf(3.0, distance))
	preview_camera.look_at(Vector3(0, center_y, 0))

func _process(dt):
	if stage:
		_t += dt
		stage.rotation.y = FACE + SWAY * sin(TAU * SWAY_HZ * _t)
