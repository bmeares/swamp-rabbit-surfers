# Title screen (live world from the Liberty Bridge deck toward the falls, drifting), loading screen
# (a bundled vignetted still of Greenville, ui/loading/, + a tips.json tip), pause menu (Esc). One warm, restrained theme:
# Fraunces display serif title, Source Sans 3 buttons and small caps (bundled OFL fonts, ui/fonts/), a left
# reading scrim, dark translucent panels with a gold focus frame. Works headless (no title camera there).
extends CanvasLayer

const ACCENT := Color(0.88, 0.68, 0.42)     # warm gold: rules, focus borders, small caps
const GOLD := Color(1.0, 0.87, 0.64)        # hover / focus text
const TEXT := Color(0.97, 0.92, 0.83)       # cream
const INK := Color(0.07, 0.045, 0.03)       # warm near-black brown: scrims, panels, shadows
const FRAUNCES := "res://ui/fonts/fraunces/Fraunces.ttf"          # OFL, variable: opsz wght SOFT WONK
const SOURCE_SANS := "res://ui/fonts/sourcesans3/SourceSans3.ttf"  # OFL, variable: wght
const TIME_PRESETS := ["Sunrise", "Noon", "Sunset", "Midnight"]
const CONTROLS := "Move W A S D / left stick     Sprint Shift / L3     Jump Space / A\nUse F / X: talk, eat, bus, BCycle, hammock, elevator, planes\nMap M / Back     Quests J / D-pad up     Photo P / R3\nSwitch wheels Tab / Y     Bell B     Paraglider G (falling)     Three Parks Loop R\nBike Taxi C / D-pad down     Co-op chat T, quick phrases 1-5\nPause Esc / Start"

var main: Node
var title_ui: Control
var pause_ui: Control
var title_cam: Camera3D
var cam_base := Transform3D()
var t := 0.0
var vista := {}
var _base_exposure := 0.0
const VISTA = "res://assets/v2/vista/menu_vista.json"

# Codex menu_vista.json: camera position / look-at in the Liberty Bridge + Falls Park frame (fallback:
# the deck looking over the cascade).
func vista_pose(frame: Transform3D) -> Transform3D:
	if vista.is_empty() and FileAccess.file_exists(VISTA):
		vista = JSON.parse_string(FileAccess.get_file_as_string(VISTA))
	var c: Dictionary = vista.get("camera", {"position_m": [0, 1.7, 0], "look_at_m": [0, -0.2, 1]})
	var at: Vector3 = frame * Vector3(c.position_m[0], c.position_m[1], c.position_m[2])
	var look: Vector3 = frame * Vector3(c.look_at_m[0], c.look_at_m[1], c.look_at_m[2])
	return Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
var slider: HSlider
var freeze: CheckButton
var season_pick: OptionButton

func _init():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

# Two bundled OFL families (docs/ATTRIBUTION.md): Fraunces, a soft "wonky" display serif, for the title and
# headings; Source Sans 3, a humanist sans, for buttons and body. Both are variable fonts: each role is a
# FontVariation with explicit axes (the files default to Fraunces Black and Source Sans ExtraLight).
static func _face(path: String, axes: Dictionary, glyph_spacing := 0, features := {}) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(path)
	var ts := TextServerManager.get_primary_interface()
	var tags := {}
	for k in axes:  # 4.7 wants integer tags here: string keys like "wght" are silently ignored
		tags[ts.name_to_tag(k)] = axes[k]
	f.variation_opentype = tags
	f.spacing_glyph = glyph_spacing
	f.opentype_features = features
	return f

static func _box(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 4, mx := 18, my := 7) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.set_corner_radius_all(radius)
	b.set_border_width_all(bw)
	b.border_color = border
	b.content_margin_left = mx
	b.content_margin_right = mx
	b.content_margin_top = my
	b.content_margin_bottom = my
	b.anti_aliasing = true
	return b

# Sizes are in the 1280x720 design canvas (canvas_items stretch): x1.5 on a 1080p screen.
static func make_theme() -> Theme:
	var th := Theme.new()
	var display := _face(FRAUNCES, {"opsz": 144, "wght": 720, "SOFT": 100, "WONK": 1}, -1)  # poster weight, soft wonky display cut
	var heading := _face(FRAUNCES, {"opsz": 72, "wght": 640, "SOFT": 100, "WONK": 1})
	var body := _face(SOURCE_SANS, {"wght": 420})
	var button := _face(SOURCE_SANS, {"wght": 580}, 1)
	var caps := _face(SOURCE_SANS, {"wght": 640}, 5, {"c2sc": 1})  # true small caps from the capitals
	th.default_font = body
	th.default_font_size = 17
	var shadow := Color(INK, 0.7)
	# panels: settings / pause column, popups
	var panel := _box(Color(INK, 0.84), Color(ACCENT, 0.35), 1, 8, 24, 20)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 18
	th.set_stylebox("panel", "PanelContainer", panel)
	# buttons: translucent dark panel; hover warms the fill; focus is a 1 px gold frame with a 3 px gold
	# spine on the left (reads from across the room on a controller); pressed a deeper amber.
	var normal := _box(Color(INK, 0.52))
	var hover := _box(Color(0.3, 0.2, 0.12, 0.72), Color(ACCENT, 0.3), 1)
	var pressed := _box(Color(0.46, 0.31, 0.17, 0.88), Color(ACCENT, 0.6), 1)
	var disabled := _box(Color(INK, 0.3))
	var focus := _box(Color(0, 0, 0, 0), ACCENT, 1)
	focus.border_width_left = 3
	for ty in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		th.set_stylebox("normal", ty, normal)
		th.set_stylebox("hover", ty, hover)
		th.set_stylebox("hover_pressed", ty, pressed)
		th.set_stylebox("pressed", ty, pressed if ty in ["Button", "OptionButton"] else normal)  # toggles keep their switch icon as state
		th.set_stylebox("disabled", ty, disabled)
		th.set_stylebox("focus", ty, focus)
		th.set_font("font", ty, button)
		th.set_font_size("font_size", ty, 22 if ty == "Button" else 18)
		th.set_color("font_color", ty, TEXT)
		th.set_color("font_hover_color", ty, GOLD)
		th.set_color("font_focus_color", ty, GOLD)
		th.set_color("font_pressed_color", ty, Color(1, 0.95, 0.86))
		th.set_color("font_hover_pressed_color", ty, Color(1, 0.95, 0.86))
		th.set_color("font_disabled_color", ty, Color(TEXT, 0.34))
		th.set_color("font_outline_color", ty, shadow)
		th.set_constant("outline_size", ty, 0)
		th.set_constant("h_separation", ty, 12)
	th.set_type_variation("ChipButton", "Button")  # the time presets row
	th.set_font_size("font_size", "ChipButton", 16)
	for st in ["normal", "hover", "hover_pressed", "pressed", "disabled", "focus"]:
		var c: StyleBoxFlat = th.get_stylebox(st, "Button").duplicate()
		c.content_margin_left = 12
		c.content_margin_right = 12
		c.content_margin_top = 6
		c.content_margin_bottom = 6
		th.set_stylebox(st, "ChipButton", c)
	# labels
	th.set_font("font", "Label", body)
	th.set_font_size("font_size", "Label", 17)
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_shadow_color", "Label", Color(INK, 0.55))
	th.set_constant("shadow_offset_x", "Label", 0)
	th.set_constant("shadow_offset_y", "Label", 1)
	th.set_constant("shadow_outline_size", "Label", 3)
	th.set_type_variation("TitleLabel", "Label")
	th.set_font("font", "TitleLabel", display)
	th.set_font_size("font_size", "TitleLabel", 64)
	th.set_constant("line_spacing", "TitleLabel", -12)
	th.set_color("font_shadow_color", "TitleLabel", Color(INK, 0.6))
	th.set_constant("shadow_offset_y", "TitleLabel", 3)
	th.set_constant("shadow_outline_size", "TitleLabel", 12)  # a wide, low-alpha shadow: soft halo over bright water
	th.set_type_variation("Heading", "Label")
	th.set_font("font", "Heading", heading)
	th.set_font_size("font_size", "Heading", 36)
	th.set_constant("shadow_offset_y", "Heading", 2)
	th.set_constant("shadow_outline_size", "Heading", 8)
	th.set_type_variation("SmallCaps", "Label")
	th.set_font("font", "SmallCaps", caps)
	th.set_font_size("font_size", "SmallCaps", 15)
	th.set_color("font_color", "SmallCaps", ACCENT)
	th.set_type_variation("Tip", "Label")  # loading screen
	th.set_font_size("font_size", "Tip", 19)
	th.set_constant("line_spacing", "Tip", 4)
	th.set_constant("shadow_offset_y", "Tip", 2)
	th.set_constant("shadow_outline_size", "Tip", 6)
	# text fields (co-op join code, host IP)
	for st in [["normal", _box(Color(INK, 0.6), Color(ACCENT, 0.25), 1, 6, 14, 8)], ["focus", _box(Color(0, 0, 0, 0), ACCENT, 1, 6, 14, 8)],
			["read_only", _box(Color(INK, 0.3), Color(0, 0, 0, 0), 0, 6, 14, 8)]]:
		th.set_stylebox(st[0], "LineEdit", st[1])
	th.set_font("font", "LineEdit", body)
	th.set_font_size("font_size", "LineEdit", 17)
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", Color(TEXT, 0.45))
	th.set_color("caret_color", "LineEdit", GOLD)
	th.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	# sliders: a thin cream track, gold fill, gold frame on focus
	var track := _box(Color(TEXT, 0.18), Color(0, 0, 0, 0), 0, 3, 0, 3)
	var fill := _box(Color(ACCENT, 0.9), Color(0, 0, 0, 0), 0, 3, 0, 3)
	var fill_hi := _box(GOLD, Color(0, 0, 0, 0), 0, 3, 0, 3)
	var sfocus := _box(Color(0, 0, 0, 0), Color(ACCENT, 0.8), 1, 5, 4, 4)
	for ty in ["HSlider"]:
		th.set_stylebox("slider", ty, track)
		th.set_stylebox("grabber_area", ty, fill)
		th.set_stylebox("grabber_area_highlight", ty, fill_hi)
		th.set_stylebox("focus", ty, sfocus)
	# popups (OptionButton lists)
	th.set_stylebox("panel", "PopupMenu", _box(Color(INK, 0.95), Color(ACCENT, 0.4), 1, 8, 6, 6))
	th.set_stylebox("hover", "PopupMenu", _box(Color(0.3, 0.2, 0.12, 0.9), Color(0, 0, 0, 0), 0, 4, 10, 4))
	th.set_font("font", "PopupMenu", body)
	th.set_font_size("font_size", "PopupMenu", 17)
	th.set_color("font_color", "PopupMenu", TEXT)
	th.set_color("font_hover_color", "PopupMenu", GOLD)
	th.set_color("font_accelerator_color", "PopupMenu", Color(TEXT, 0.5))
	th.set_constant("v_separation", "PopupMenu", 8)
	th.set_stylebox("panel", "TooltipPanel", _box(Color(INK, 0.95), Color(ACCENT, 0.4), 1, 6, 10, 6))
	th.set_font("font", "TooltipLabel", body)
	th.set_color("font_color", "TooltipLabel", TEXT)
	return th

func _label(text: String, variation := "SmallCaps") -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text.to_upper() if variation == "SmallCaps" else text
	return l

func _button(text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text.replace(" ", "")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(f)
	return b

# A thin gold rule that fades out to the right.
func _rule(w := 300.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _gradient(Vector2(1, 0), [[0.0, Color(ACCENT, 0.85)], [0.6, Color(ACCENT, 0.45)], [1.0, Color(ACCENT, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(w, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r

static func _gradient(to: Vector2, stops: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2.ZERO
	tex.fill_to = to
	tex.width = 256
	tex.height = 256
	return tex

# Left-side reading scrim: ~72% warm brown at the left edge, clear by 45% of the width, so the menu column
# reads over any vista (white water, sky, snow) while the drifting view stays open on the right.
func _scrim() -> TextureRect:
	var r := TextureRect.new()
	r.name = "Scrim"
	r.texture = _gradient(Vector2(1, 0), [[0.0, Color(INK, 0.72)], [0.24, Color(INK, 0.6)], [0.36, Color(INK, 0.3)], [0.45, Color(INK, 0.0)], [1.0, Color(INK, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	return r

func _version() -> Label:
	var ver: String = ProjectSettings.get_setting("application/config/version", "")  # built-in setting: "" when unset, never the fallback
	var l := _label("Version %s" % (ver if ver else "2"))
	l.name = "Version"
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(TEXT, 0.6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT  # a fixed right-aligned strip: sized before the theme applies, a
	l.anchor_left = 1.0                                    # grown-from-preset label cut the number off
	l.anchor_right = 1.0
	l.anchor_top = 1.0
	l.anchor_bottom = 1.0
	l.offset_left = -360
	l.offset_right = -32
	l.offset_top = -44
	l.offset_bottom = -22
	return l

# Code first, then the material: in 4.7.2, setting .code on a Shader already on a material never takes
# effect (the ColorRect then draws plain white over the whole screen).
static func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func _vignette() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = _shader("shader_type canvas_item;\nvoid fragment() { float d = distance(UV, vec2(0.5)); COLOR = vec4(0.05, 0.03, 0.02, smoothstep(0.4, 0.9, d) * 0.7); }")
	return r

# --- title --------------------------------------------------------------------------------------

func show_title():
	get_tree().paused = false
	if title_ui:
		title_ui.queue_free()
	title_ui = Control.new()
	title_ui.name = "Title"
	title_ui.theme = make_theme()
	title_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_ui.add_child(_scrim())
	title_ui.add_child(_vignette())
	# the menu column: stacked display title, small-caps tagline, a fading gold rule, then the six items
	var box := VBoxContainer.new()
	box.name = "Menu"
	box.anchor_top = 0.12
	box.offset_left = 88
	box.custom_minimum_size.x = 400
	box.add_theme_constant_override("separation", 8)
	box.add_child(_label("Swamp Rabbit\nSurfers", "TitleLabel"))
	var tag := _label("Greenville, South Carolina")
	tag.name = "Tagline"
	box.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	box.add_child(gap)
	box.add_child(_rule(280))
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 12
	box.add_child(gap2)
	var has_save := FileAccess.file_exists(main.SAVE)
	var cont := _button("Continue", func(): main.begin(false))
	cont.disabled = not has_save
	box.add_child(cont)
	box.add_child(_button("New Game", func(): main.begin(true)))
	var ward := _outfits()
	ward.visible = false
	box.add_child(_button("Wardrobe", func(): ward.visible = not ward.visible))
	box.add_child(ward)
	# Settings opens beside the column (its season / quality / six volume rows would push the column off
	# the bottom of the screen), scrolling if the window is short.
	var sets := PanelContainer.new()
	sets.name = "SettingsPanel"
	sets.visible = false
	sets.anchor_top = 0.12
	sets.anchor_bottom = 1.0
	sets.offset_left = 88 + 400 + 32
	sets.offset_right = sets.offset_left + 380
	sets.offset_bottom = -56
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", 6)
	sv.add_child(_label("Settings", "Heading"))
	sv.add_child(_settings(false))
	sc.add_child(sv)
	sets.add_child(sc)
	box.add_child(_button("Settings", func():
		sets.visible = not sets.visible
		var st := title_ui.find_child("CoopStatus", true, false)
		if sets.visible and st: st.get_parent().visible = false))
	# net.gd folds its Co-op panel (host / join fields) in under the button; lift it out beside the column
	# like Settings, so opening it never pushes the menu off the bottom of the screen
	box.child_entered_tree.connect(func(n): if n is VBoxContainer: _side_coop.call_deferred(n, sets))
	box.add_child(_button("Quit", func(): main.save_time(); get_tree().quit()))
	title_ui.add_child(box)
	title_ui.add_child(sets)
	title_ui.add_child(_version())
	add_child(title_ui)
	(cont if has_save else box.get_node("NewGame")).grab_focus()
	if title_cam == null and main.has_node("World"):
		cam_base = vista_pose(main.get_node("World").landmarks.liberty_bridge.global_transform)
		if DisplayServer.get_name() != "headless":
			title_cam = Camera3D.new()
			title_cam.far = 4000
			title_cam.fov = vista.get("camera", {}).get("vertical_fov_degrees", 38.0)
			main.add_child(title_cam)
			title_cam.global_transform = cam_base
			title_cam.make_current()
		if main.env:  # Codex's vista: +0.35 EV at 18:30 fall
			_base_exposure = main.env.world_env.environment.tonemap_exposure
			main.env.world_env.environment.tonemap_exposure = _base_exposure * pow(2.0, float(vista.get("exposure_ev", 0.35)))

func _side_coop(coop: VBoxContainer, sets: Control):
	if not is_instance_valid(coop) or title_ui == null or not title_ui.is_ancestor_of(coop):
		return
	coop.reparent(title_ui, false)
	coop.anchor_top = 0.12
	coop.offset_left = sets.offset_left + 24
	coop.offset_right = sets.offset_right - 24
	coop.offset_top = 20
	coop.add_theme_constant_override("separation", 8)
	var sb: StyleBox = title_ui.get_theme_stylebox("panel", "PanelContainer")
	coop.draw.connect(func(): coop.draw_style_box(sb, Rect2(Vector2(-24, -20), coop.size + Vector2(48, 40))))
	coop.visibility_changed.connect(func(): if coop.visible: sets.visible = false)

func hide_title():
	if title_ui:
		title_ui.queue_free()
		title_ui = null
	if main.env and _base_exposure > 0.0:
		main.env.world_env.environment.tonemap_exposure = _base_exposure
		_base_exposure = 0.0
	if title_cam:
		title_cam.queue_free()
		title_cam = null

func _outfits() -> OptionButton:
	var o := OptionButton.new()
	for w in main.PLAYER.OUTFITS:
		o.add_item("Outfit: " + w.capitalize())
	o.selected = maxi(0, main.PLAYER.OUTFITS.find(main.save.get("outfit", "casual")))
	o.item_selected.connect(func(i): main.set_outfit(main.PLAYER.OUTFITS[i]))
	return o

func _settings(with_time: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if with_time:
		v.add_child(_label("Time of day"))
		slider = HSlider.new()
		slider.min_value = 0
		slider.max_value = 24
		slider.step = 0.25
		slider.custom_minimum_size.x = 320
		slider.value = main.env.hour
		slider.value_changed.connect(func(h): main.env.set_hour(h))
		v.add_child(slider)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		for p in TIME_PRESETS:
			var b := _button(p, func(): set_preset(p))
			b.theme_type_variation = "ChipButton"
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
		v.add_child(row)
		freeze = CheckButton.new()
		freeze.text = "Freeze the clock"
		freeze.button_pressed = main.env.frozen
		freeze.toggled.connect(func(on): main.env.frozen = on)
		v.add_child(freeze)
	v.add_child(_label("Season"))
	season_pick = OptionButton.new()
	for s in main.ENV.SEASONS:
		season_pick.add_item(s.capitalize())
	season_pick.selected = main.ENV.SEASONS.find(main.env.season if main.env else "fall")
	season_pick.item_selected.connect(func(i): main.set_season(main.ENV.SEASONS[i]))
	v.add_child(season_pick)
	v.add_child(_label("Quality"))
	var q := OptionButton.new()
	for l in main.ENV.LEVELS:
		q.add_item(l)
	q.selected = main.ENV.LEVELS.find(main.ENV.load_quality())
	q.item_selected.connect(func(i): main.ENV.save_quality(main.ENV.LEVELS[i]); if main.env: main.env.apply(main.ENV.LEVELS[i]))
	v.add_child(q)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		v.add_child(_label("Volume"))
		v.add_child(audio.sliders())  # six volume sliders (Audio autoload)
	return v

func set_preset(p: String):
	var e: Node3D = main.env
	var h: float = {"Noon": e.NOON[e.season], "Midnight": 0.0}.get(p, -1.0)
	if h < 0.0:  # sunrise / sunset: where the sun crosses the horizon
		for i in 2400:
			var x := i * 0.01
			if (e.solar(x).x > 0.0) != (e.solar(x + 0.01).x > 0.0) and ((x < 12.0) == (p == "Sunrise")):
				h = x
	e.set_hour(h)
	if slider:
		slider.set_value_no_signal(e.hour)

# --- pause ---------------------------------------------------------------------------------------

func toggle_pause():
	if title_ui:
		return
	if pause_ui:
		close_pause()
	else:
		open_pause()

func open_pause():
	get_tree().paused = true
	pause_ui = Control.new()
	pause_ui.name = "Pause"
	pause_ui.theme = make_theme()
	pause_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_ui.add_child(_scrim())
	pause_ui.add_child(_vignette())
	# a left column like the title's, the full window height, scrolling when the settings run long
	var panel := PanelContainer.new()
	panel.anchor_bottom = 1.0
	panel.offset_left = 72
	panel.offset_right = 72 + 460
	panel.offset_top = 36
	panel.offset_bottom = -36
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	v.add_child(_label("Paused", "Heading"))  # weather.gd slots its forecast line in at index 1
	v.add_child(_rule(260))
	v.add_child(_button("Resume", close_pause))
	v.add_child(_settings(true))
	v.add_child(_label("Wardrobe"))
	v.add_child(_outfits())
	var ctl := _label(CONTROLS, "")
	ctl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctl.add_theme_font_size_override("font_size", 12)
	ctl.visible = false
	v.add_child(_button("Controls", func(): ctl.visible = not ctl.visible))
	v.add_child(ctl)
	v.add_child(_button("Quit to title", func(): close_pause(); main.to_title()))
	sc.add_child(v)
	panel.add_child(sc)
	pause_ui.add_child(panel)
	add_child(pause_ui)
	v.get_node("Resume").grab_focus()
	main.save_time()

func close_pause():
	if pause_ui:
		pause_ui.queue_free()
		pause_ui = null
	get_tree().paused = false
	main.save_time()

# --- loading ---------------------------------------------------------------------------------------

# A bundled still (ui/loading/, rendered with tools/render_stills.gd) in a warm photo tone and vignette,
# a dark scrim along the bottom so the tip always reads, plus a tip. No live viewport grab: on first launch
# the viewport is blank, and from the title it would catch the menu.
const STILLS := ["unity_reedy_spring", "trail_tunnel_summer", "falls_park_lawn"]
func show_loading() -> Control:
	var c := Control.new()
	c.name = "Loading"
	c.theme = make_theme()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.075, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	var still := "res://ui/loading/%s.png" % STILLS.pick_random()
	if ResourceLoader.exists(still):
		var tr := TextureRect.new()
		tr.texture = load(still)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.material = _shader("shader_type canvas_item;\nvoid fragment() { vec3 c = texture(TEXTURE, UV).rgb; float l = dot(c, vec3(0.3, 0.59, 0.11)); COLOR = vec4(mix(c, vec3(l) * vec3(1.08, 0.97, 0.82), 0.35) * 0.92 + 0.03, 1.0); }")  # photo-style: warm tone, soft contrast
		c.add_child(tr)
	var scrim := TextureRect.new()  # bottom 45%: clear -> near-black warm brown
	scrim.texture = GradientTexture2D.new()
	scrim.texture.fill_from = Vector2(0, 0)
	scrim.texture.fill_to = Vector2(0, 1)
	scrim.texture.gradient = Gradient.new()
	scrim.texture.gradient.set_color(0, Color(0.05, 0.035, 0.025, 0.0))
	scrim.texture.gradient.set_color(1, Color(0.05, 0.035, 0.025, 0.88))
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.anchor_top = 0.55
	c.add_child(scrim)
	c.add_child(_vignette())
	var tip := Label.new()
	tip.name = "Tip"
	tip.text = "Loading Greenville...\n\n" + main.loading_tip()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tip.custom_minimum_size = Vector2(760, 120)
	tip.position += Vector2(-380, -170)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.theme_type_variation = "Tip"
	c.add_child(tip)
	add_child(c)
	# main.gd shows this for two frames and then builds the world with the main thread blocked (~30 s). On a
	# fullscreen launch the window is still resizing in those frames and every resize clears the back buffer,
	# so the screen stayed black for the whole build. Present a frame at the current size on every
	# process_frame while this is up: connected before main.gd awaits, it runs just before the build starts.
	if DisplayServer.get_name() != "headless":
		var present := func(): if is_instance_valid(c) and c.is_inside_tree(): RenderingServer.force_draw(true)
		get_tree().process_frame.connect(present)
		c.tree_exiting.connect(func(): get_tree().process_frame.disconnect(present))
	return c

func _process(dt):
	t += dt
	if title_cam:  # slow drift around the vista pose: +-2.5 deg yaw, a little sway
		title_cam.global_transform = cam_base.rotated_local(Vector3.UP, sin(t * 0.05) * 0.045).translated_local(Vector3(sin(t * 0.031) * 0.4, sin(t * 0.043) * 0.08, 0))
	if slider and main.env and not slider.has_focus():
		slider.set_value_no_signal(main.env.hour)
