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
var rows_box: VBoxContainer

func _init(m: Node, start: Dictionary, opts := {}):
	menus = m
	look = PLAYER.normalize(start)
	new_game = bool(opts.get("new_game", false))
	name = "Wardrobe"
	process_mode = Node.PROCESS_MODE_ALWAYS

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
	var sc: ScrollContainer = preload("res://ui/touch_scroll.gd").new() if touch else ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	rows_box = v
	v.name = "Rows"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 7)
	var head := Label.new()
	head.theme_type_variation = "Heading"
	head.text = "Your rider" if new_game else "Wardrobe"
	v.add_child(head)
	v.add_child(_rule())
	if new_game:
		var sub := Label.new()
		sub.name = "Intro"
		sub.text = "Pick a body type and clothes for this game. You can change them any time in Pause → Wardrobe."
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
		v.add_child(sub)
	var w := PLAYER.wardrobe()
	v.add_child(_row_choice("build", "Body type", w.get("builds", []).map(func(b): return [b.id, "Masculine" if b.id == "male" else "Feminine"])))
	v.add_child(_row_swatches("skin_tone", "Skin", w.get("skin_tones", [])))
	v.add_child(_row_stepper("hair", "Hair", w.get("hair", [])))
	v.add_child(_row_swatches("hair_colour", "Hair colour", w.get("hair_colours", [])))
	v.add_child(_row_stepper("face", "Face", []))
	v.add_child(_row_stepper("outfit", "Outfit", w.get("outfits", [])))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	v.add_child(gap)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	var acts: Array = [["Back", back], ["Randomise", randomise], ["Start", finish]] if new_game else [["Randomise", randomise], ["Done", finish]]
	for b in acts:
		var bt := Button.new()
		bt.name = b[0]
		bt.text = "Start game" if b[0] == "Start" else b[0]
		if touch: bt.custom_minimum_size.y = ceilf(48 * dp)
		bt.alignment = HORIZONTAL_ALIGNMENT_CENTER
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.pressed.connect(b[1])
		buttons.add_child(bt)
	v.add_child(buttons)
	sc.add_child(v)
	panel.add_child(sc)
	add_child(panel)
	if DisplayServer.get_name() != "headless":
		_build_preview()
	_layout()
	get_viewport().size_changed.connect(_layout)
	v.minimum_size_changed.connect(_layout)
	_refresh()
	(rows.build.buttons[0] as Control).grab_focus.call_deferred()

# b39: landscape keeps the list on the left and the turntable on the right; portrait (phones) stacks the turntable over
# the list, both full width.
func _layout():
	var s := get_viewport().get_visible_rect().size
	var portrait := s.y > s.x * 1.05
	var m := 16.0 * dp
	if portrait:
		panel.anchor_left = 0.0; panel.anchor_right = 1.0; panel.anchor_top = 0.36; panel.anchor_bottom = 1.0
		panel.offset_left = m; panel.offset_right = -m; panel.offset_top = 0; panel.offset_bottom = -m
	else:
		var w := minf(470.0 * dp, s.x * 0.5)
		panel.anchor_left = 0.0; panel.anchor_right = 0.0; panel.anchor_top = 0.0; panel.anchor_bottom = 1.0
		panel.offset_left = minf(72.0, s.x * 0.05); panel.offset_right = panel.offset_left + w
		# b39: as tall as its rows (centred), scrolling only when the screen is shorter
		var want := (rows_box.get_combined_minimum_size().y if rows_box else 600.0) + 48.0
		var h := minf(want, s.y - 64.0 * minf(dp, 1.0))
		panel.anchor_bottom = 0.0
		panel.offset_top = (s.y - h) * 0.5; panel.offset_bottom = panel.offset_top + h
	if box:
		if portrait:
			box.anchor_left = 0.1; box.anchor_right = 0.9; box.anchor_top = 0.0; box.anchor_bottom = 0.36
		else:
			box.anchor_left = 0.46; box.anchor_right = 0.98; box.anchor_top = 0.04; box.anchor_bottom = 0.96
		for k in ["offset_left", "offset_right", "offset_top", "offset_bottom"]: box.set(k, 0.0)

func back():
	if new_game:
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
		"face": return w.get("faces", {}).get(look.build, [])
		"hair": return w.get("hair", [])
		"outfit": return w.get("outfits", [])
	return []

func step(key: String, d: int):
	var opts := _options(key)
	if opts.is_empty():
		return
	var i: int = opts.map(func(e): return e.id).find(look[key])
	set_value(key, opts[(i + d + opts.size()) % opts.size()].id)

func set_value(key: String, v):
	var a := look.duplicate()
	a[key] = v
	look = PLAYER.normalize(a)  # a face that the new build lacks falls back to Classic
	_refresh()

func randomise():
	var w := PLAYER.wardrobe()
	var b: String = ["male", "female"].pick_random()
	look = PLAYER.normalize({"build": b, "skin_tone": randi() % w.skin_tones.size(), "hair_colour": randi() % w.hair_colours.size(),
		"hair": PLAYER.ids("hair").pick_random(), "face": PLAYER.ids("faces", b).pick_random(), "outfit": PLAYER.ids("outfits").pick_random()})
	_refresh()

func finish():
	done.emit(look)
	queue_free()

func _unhandled_input(e: InputEvent):
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()

func _display(key: String) -> String:
	var w := PLAYER.wardrobe()
	match key:
		"build": return "Masculine" if look.build == "male" else "Feminine"
		"skin_tone": return w.skin_tones[look.skin_tone].display
		"hair_colour": return w.hair_colours[look.hair_colour].display
	for e in _options(key):
		if e.id == look[key]:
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
	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.position = Vector3(0, 1.0, 4.3)
	preview.add_child(cam)
	cam.look_at(Vector3(0, 0.9, 0))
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

func _process(dt):
	if stage:
		_t += dt
		stage.rotation.y = FACE + SWAY * sin(TAU * SWAY_HZ * _t)
