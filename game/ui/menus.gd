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
const CONTROLS := "Move W A S D / left stick     Sprint Shift / L3 (on wheels too)     Jump Space / A (in the water: climb out)\nUse F / X: talk, eat, bus, BCycle, hammock, elevator, planes\nMap M / Back     Quests J / D-pad up     Photo P / R3, Enter saves a postcard     Sit F on any seat, then wait     Journal and Postcards in this menu\nSwitch wheels Tab / Y     Bell B, or X / F on wheels with nothing to use     Paraglider G (falling)     Three Parks Loop R\nHammock H / R1 beside two trees (again to pack up)     Jetpack: hold Space (power) to climb, W to fly level and forward, release and gravity takes over, hold Shift (or Ctrl) to descend\nBike Taxi C / D-pad down     Co-op chat T, quick phrases 1-5\nPause Esc / Start"

var main: Node
var title_ui: Control
var pause_ui: Control
var title_cam: Camera3D
var cam_base := Transform3D()
var t := 0.0
var vista := {}
var _base_exposure := 0.0
const VISTA = "res://assets/v2/vista/menu_vista.json"
const DISPLAY = preload("res://ui/display_prefs.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const WARDROBE = preload("res://ui/wardrobe.gd")
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")

# Codex menu_vista.json: camera position / look-at in the Liberty Bridge + Falls Park frame (fallback:
# the deck looking over the cascade).
func vista_pose(frame: Transform3D) -> Transform3D:
	if vista.is_empty() and FileAccess.file_exists(VISTA):
		vista = JSON.parse_string(FileAccess.get_file_as_string(VISTA))
	var c: Dictionary = vista.get("camera", {"position_m": [0, 1.7, 0], "look_at_m": [0, -0.2, 1]})
	var at: Vector3 = frame * Vector3(c.position_m[0], c.position_m[1], c.position_m[2])
	var look: Vector3 = frame * Vector3(c.look_at_m[0], c.look_at_m[1], c.look_at_m[2])
	return Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
signal pause_opened(column: VBoxContainer)  # explore / photo mode hook the pause column here instead of polling
var slider: HSlider
var freeze: CheckButton
var season_pick: OptionButton

func _init():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	# CanvasLayer remains live while the world is paused. Esc therefore needs to
	# close the menu here, even though main.gd's normal input polling is paused.
	if pause_ui and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if main:
			main._pause_escape_frame = Engine.get_process_frames()
		close_pause()
		get_viewport().set_input_as_handled()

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
	box.add_child(_button("New Game", show_mode_choice))
	box.add_child(_button("Wardrobe", open_wardrobe))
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
	box.add_child(_button("Quit", func(): main.quit_now() if main.has_method("quit_now") else get_tree().quit()))  # saves, exits at once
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

func show_mode_choice():
	if not title_ui or title_ui.has_node("ModeChoice"):
		return
	var shade := Control.new()
	shade.name = "ModeChoice"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(_scrim())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 430
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(_label("Your Greenville", "Heading"))
	for choice in [["Story", false, "Explore, meet your neighbors and earn new rides."],
		["Free play", true, "Every ride unlocked. Unlimited sprint and jetpack."]]:
		var free: bool = choice[1]
		column.add_child(_button(choice[0], func():
			main.set_free_play(free)
			main.begin(true)))
		column.add_child(_label(choice[2], ""))
	column.add_child(_button("Back", func():
		shade.queue_free()
		title_ui.get_node("Menu/NewGame").grab_focus()))
	title_ui.add_child(shade)
	column.get_node("Story").grab_focus()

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

# --- wardrobe (ui/wardrobe.gd; docs/CHECKPOINT-wardrobe.md) ---------------------------------------------------

var wardrobe_ui: Control

func open_wardrobe():
	if wardrobe_ui and is_instance_valid(wardrobe_ui):
		return
	var fo := get_viewport().gui_get_focus_owner()
	var back: WeakRef = weakref(fo) if fo else null  # focus returns to the Wardrobe button (a weak ref: the menu may be gone)
	wardrobe_ui = WARDROBE.new(self, main.PLAYER.saved_look(main.save))
	var under: Array = [title_ui, pause_ui].filter(func(c): return c != null and c.visible)  # the screen replaces its menu
	for c in under: c.visible = false
	wardrobe_ui.done.connect(func(a):
		for c in under: if is_instance_valid(c): c.visible = true
		commit_look(a)
		var b: Control = back.get_ref() if back else null
		if b and b.is_inside_tree(): b.grab_focus.call_deferred())
	add_child(wardrobe_ui)

# The look everywhere it lives: save["appearance"] (+ the legacy "outfit" for main.gd / the Cafe), the settings
# mirror (a New Game keeps it), the local rider (its Sync shows co-op peers) and the host's copy of our save.
func commit_look(a: Dictionary):
	var look: Dictionary = main.PLAYER.normalize(a)
	main.save.appearance = look
	main.save.outfit = look.outfit
	FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))
	var st = JSON.parse_string(FileAccess.get_file_as_string(main.PLAYER.SETTINGS)) if FileAccess.file_exists(main.PLAYER.SETTINGS) else {}
	if not st is Dictionary:
		st = {}
	st.appearance = look
	FileAccess.open(main.PLAYER.SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(st))
	if main.me():
		main.me().appearance = look
	var net := get_node_or_null("/root/Net")
	if net and net.has_method("send_appearance") and main.me():
		net.send_appearance(look)

func _settings(with_time: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if with_time:
		v.add_child(_label("Time of day"))
		slider = HSlider.new()
		slider.scrollable = false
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
	v.add_child(_label("Touch look sensitivity"))
	var touch_sensitivity := HSlider.new()
	touch_sensitivity.name = "TouchLookSensitivity"
	touch_sensitivity.min_value = 0.25
	touch_sensitivity.max_value = 2.0
	touch_sensitivity.step = 0.05
	touch_sensitivity.scrollable = false
	touch_sensitivity.custom_minimum_size.x = 280
	touch_sensitivity.value = TOUCH.look_sensitivity()
	touch_sensitivity.value_changed.connect(func(value): TOUCH.set_look_sensitivity(value))
	v.add_child(touch_sensitivity)
	v.add_child(_button("Reset touch sensitivity", func():
		touch_sensitivity.value = TOUCH.LOOK_DEFAULT
		TOUCH.set_look_sensitivity(TOUCH.LOOK_DEFAULT)))
	var unote: String = main.ENV.ultra_note()  # pack round: Ultra needs 12 GB of RAM (env.gd ULTRA_MIN_GB)
	if unote != "":
		q.set_item_disabled(main.ENV.LEVELS.find("Ultra"), true)
		var ul := _label(unote, "")
		ul.name = "UltraNote"
		ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ul.modulate.a = 0.75
		v.add_child(ul)
	# play: free play / creative mode (main.set_free_play: settings.json + the save), world-content round
	v.add_child(_label("Play"))
	var fp := CheckButton.new()
	fp.name = "FreePlay"
	fp.text = "Free play (every vehicle and look)"
	fp.button_pressed = main.free_play() if main and main.has_method("free_play") else false
	fp.toggled.connect(func(on): if main and main.has_method("set_free_play"): main.set_free_play(on))
	v.add_child(fp)
	# display: borderless fullscreen (desktop; F11 anywhere) and the frame-rate pill (ui/display_prefs.gd)
	v.add_child(_label("Display"))
	v.add_child(_label("Render resolution"))
	var resolution := OptionButton.new()
	resolution.name = "RenderResolution"
	for choice in main.ENV.RENDER_RESOLUTIONS:
		resolution.add_item(choice)
	resolution.selected = main.ENV.RENDER_RESOLUTIONS.find(main.ENV.load_render_resolution())
	resolution.item_selected.connect(func(i):
		if main.env: main.env.set_render_resolution(main.ENV.RENDER_RESOLUTIONS[i])
		else: main.ENV.save_render_resolution(main.ENV.RENDER_RESOLUTIONS[i]))
	v.add_child(resolution)
	if DISPLAY.desktop():
		var fs := CheckButton.new()
		fs.name = "Fullscreen"
		fs.text = "Fullscreen (F11)"
		fs.button_pressed = DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		fs.toggled.connect(func(on): DISPLAY.set_fullscreen(on))
		v.add_child(fs)
	var fps := CheckButton.new()
	fps.name = "FrameRate"
	fps.text = "Frame rate"
	fps.button_pressed = DISPLAY.show_fps()
	fps.toggled.connect(func(on):
		DISPLAY.write("show_fps", on)
		if has_node("DisplayPrefs"): get_node("DisplayPrefs").set_fps(on))
	v.add_child(fps)
	for pref in [["minimap", "Minimap", not OS.has_feature("mobile") and not ("--touch" in OS.get_cmdline_user_args())], ["minimap_rotate", "Rotate minimap with player", false]]:
		var toggle := CheckButton.new()
		var key: String = pref[0]
		toggle.name = key
		toggle.text = pref[1]
		toggle.button_pressed = bool(DISPLAY.read().get(key, pref[2]))
		toggle.toggled.connect(func(on):
			DISPLAY.write(key, on)
			if main and main.has_node("HUD"): main.get_node("HUD").refresh_preferences())
		v.add_child(toggle)
	if with_time:
		var events := get_node_or_null("/root/Events")
		if main.free_play() and events and events.has_method("event_options"):
			v.add_child(_label("Events"))
			var festivals := OptionButton.new()
			festivals.name = "FestivalChoice"
			festivals.add_item("Auto · follow the calendar")
			var options: Array = events.event_options()
			for event in options:
				festivals.add_item(event.name)
				if event.selected: festivals.selected = festivals.item_count - 1
			festivals.item_selected.connect(func(i): events.set_festival_override("" if i == 0 else options[i - 1].id))
			v.add_child(festivals)
		var weather := get_node_or_null("/root/Weather")
		if weather:
			v.add_child(_label("Weather"))
			var pick := OptionButton.new()
			pick.name = "WeatherChoice"
			pick.add_item("Auto")
			for state in weather.STATES:
				pick.add_item(weather.LABEL[state])
			pick.selected = weather.STATES.find(weather.forced) + 1 if weather.forced != null else 0
			pick.disabled = weather.remote
			pick.tooltip_text = "The host chooses the weather." if weather.remote else "Choose weather or follow the calendar."
			pick.item_selected.connect(func(i): weather.force(null if i == 0 else weather.STATES[i - 1]))
			v.add_child(pick)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		v.add_child(_label("Volume"))
		var volumes: Control = audio.sliders()
		for volume in volumes.find_children("*", "Slider", true, false):
			volume.scrollable = false
		v.add_child(volumes)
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
	if TOUCH.wanted():
		_open_pause_touch()
		return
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
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	var resume := _button("Resume", close_pause)
	resume.name = "Resume"
	# Keep the primary touch action in a fixed header while the longer settings
	# list scrolls beneath it. This makes Resume reachable at every scroll offset.
	resume.custom_minimum_size.y = 58
	layout.add_child(resume)
	# explore.gd decorates the Resume row's parent, now this fixed header.
	layout.child_entered_tree.connect(func(n): if n.name == "ExploreLinks": n.queue_free())
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	v.add_child(_label("Paused", "Heading"))  # weather.gd slots its forecast line in at index 1
	v.add_child(_rule(260))
	v.add_child(_button("Get unstuck", func():
		close_pause()
		if main and main.has_method("recover_stuck"):
			main.recover_stuck()))
	# the exploration pages (interact/explore.gd): real themed buttons in the column; explore's own link row is dropped
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and ex.has_method("open_page"):
		for k in ["Journal", "Postcards"]:
			var b := _button(k, func(): ex.open_page(k))
			b.name = k + "Button"
			if ex.has_method("_count") and ex.main != null:
				b.text = "%s   %s" % [k, ex._count(k)]
			v.add_child(b)
		v.child_entered_tree.connect(func(n): if n.name == "ExploreLinks": n.queue_free())
	v.add_child(_settings(true))
	v.add_child(_button("Wardrobe", open_wardrobe))
	var ctl := _label(CONTROLS, "")
	ctl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctl.add_theme_font_size_override("font_size", 12)
	ctl.visible = false
	v.add_child(_button("Controls", func(): ctl.visible = not ctl.visible))
	v.add_child(ctl)
	v.add_child(_button("Quit to title", func(): close_pause(); main.to_title()))
	sc.add_child(v)
	layout.add_child(sc)
	panel.add_child(layout)
	pause_ui.add_child(panel)
	pause_opened.emit(v)
	add_child(pause_ui)
	resume.grab_focus()
	main.save_time()

# --- pause, phone layout ---------------------------------------------------------------------------
# Full-screen panel inside the safe area: a fixed header (Resume + tab chips that wrap in portrait) over ONE drag-scrolling
# page (ui/touch_scroll.gd: inertia, no scrollbar, a drag never presses a button). Every control is >= 48 dp tall and the
# fonts follow dp, so it reads on a 6 inch phone in portrait and landscape. Settings are split across tabs instead of one
# long list: Game, World (time, season, weather), Display, Sound, Controls.
const TOUCH_TABS := ["Game", "World", "Display", "Sound", "Controls"]
const SETTING_GROUP := {"TIME OF DAY": "World", "SEASON": "World", "EVENTS": "World", "WEATHER": "World", "QUALITY": "Display",
	"RENDER RESOLUTION": "Display", "DISPLAY": "Display", "PLAY": "Game", "TOUCH LOOK SENSITIVITY": "Controls", "VOLUME": "Sound"}

func touch_theme(dp: float) -> Theme:
	var th := make_theme()
	var body := int(round(15.0 * dp))
	th.default_font_size = body
	for ty in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		th.set_font_size("font_size", ty, int(round(17.0 * dp)))
	th.set_font_size("font_size", "ChipButton", int(round(16.0 * dp)))
	th.set_font_size("font_size", "Label", body)
	th.set_font_size("font_size", "SmallCaps", int(round(13.0 * dp)))
	th.set_font_size("font_size", "Heading", int(round(26.0 * dp)))
	th.set_font_size("font_size", "PopupMenu", int(round(17.0 * dp)))
	th.set_constant("v_separation", "PopupMenu", int(round(12.0 * dp)))
	th.set_constant("h_separation", "CheckButton", int(round(8.0 * dp)))
	# toggles: pill switches ~44x26 dp (accent + knob right = on, dim + knob left = off)
	var sw := Vector2i(int(round(44.0 * dp)), int(round(26.0 * dp)))
	for st in ["checked", "checked_mirrored"]:
		th.set_icon(st, "CheckButton", _switch_icon(sw, true))
	for st in ["unchecked", "unchecked_mirrored"]:
		th.set_icon(st, "CheckButton", _switch_icon(sw, false))
	th.set_icon("checked_disabled", "CheckButton", _switch_icon(sw, true, 0.4))
	th.set_icon("unchecked_disabled", "CheckButton", _switch_icon(sw, false, 0.4))
	# dropdowns: a ~18 dp chevron beside the current value
	var cv := int(round(18.0 * dp))
	th.set_icon("arrow", "OptionButton", _chevron_icon(cv))
	th.set_constant("arrow_margin", "OptionButton", int(round(12.0 * dp)))
	# sliders: thick track, >= 28 dp knob
	var track := int(round(8.0 * dp))
	var knob := int(round(30.0 * dp))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(TEXT, 0.22)
	bg.set_corner_radius_all(track)
	bg.content_margin_top = track * 0.5
	bg.content_margin_bottom = track * 0.5
	var fill := bg.duplicate()
	fill.bg_color = ACCENT
	th.set_stylebox("slider", "HSlider", bg)
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	th.set_icon("grabber", "HSlider", _knob_icon(knob, Color(TEXT)))
	th.set_icon("grabber_highlight", "HSlider", _knob_icon(knob, GOLD))
	th.set_icon("grabber_disabled", "HSlider", _knob_icon(knob, Color(TEXT, 0.4)))
	return th

# Procedural icons for the phone theme (design-px sized; anti-aliased by distance to the shape edge).
static func _icon_image(w: int, h: int, f: Callable) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, f.call(Vector2(x + 0.5, y + 0.5)))
	return ImageTexture.create_from_image(img)

static func _cov(d: float) -> float:  # signed distance (px, negative inside) -> coverage
	return clampf(0.5 - d, 0.0, 1.0)

static func _switch_icon(sz: Vector2i, on: bool, fade := 1.0) -> ImageTexture:
	var r := sz.y * 0.5
	var knob_c := Vector2(sz.x - r if on else r, r)
	var track_col := Color(ACCENT, 0.95 * fade) if on else Color(TEXT, 0.22 * fade)
	var knob_col := Color(1.0, 0.96, 0.88, fade) if on else Color(TEXT, 0.78 * fade)
	return _icon_image(sz.x, sz.y, func(p: Vector2) -> Color:
		var q := Vector2(clampf(p.x, r, sz.x - r), r)
		var td := p.distance_to(q) - r
		var c := Color(track_col, track_col.a * _cov(td))
		var kd := p.distance_to(knob_c) - (r - 3.0)
		var k := _cov(kd)
		return Color(c.r * (1.0 - k) + knob_col.r * k, c.g * (1.0 - k) + knob_col.g * k, c.b * (1.0 - k) + knob_col.b * k, maxf(c.a, k * knob_col.a)))

static func _chevron_icon(sz: int) -> ImageTexture:
	var c := Vector2(sz * 0.5, sz * 0.42)
	var half := sz * 0.32
	var wd := maxf(2.0, sz * 0.12)
	return _icon_image(sz, sz, func(p: Vector2) -> Color:
		var a := Vector2(c.x - half, c.y - half * 0.5)
		var m := Vector2(c.x, c.y + half * 0.5)
		var b := Vector2(c.x + half, c.y - half * 0.5)
		var d := minf(_seg(p, a, m), _seg(p, m, b)) - wd * 0.5
		return Color(TEXT, 0.9 * _cov(d)))

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _knob_icon(sz: int, col: Color) -> ImageTexture:
	var c := Vector2(sz * 0.5, sz * 0.5)
	var r := sz * 0.5 - 1.0
	return _icon_image(sz, sz, func(p: Vector2) -> Color:
		var d := p.distance_to(c) - r
		var ring := _cov(d)
		var inner := _cov(d + 3.0)
		var base := Color(INK, 0.9)
		var rim := ring - inner
		return Color(col.r * inner + base.r * rim, col.g * inner + base.g * rim, col.b * inner + base.b * rim, ring))

func _touch_sized(n: Node, min_h: float) -> void:
	for c in n.get_children():
		if c is BaseButton or c is HSlider:
			c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, min_h)
			if c is HSlider:
				c.custom_minimum_size.x = 0
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			elif c is CheckButton or c is OptionButton or c.get_parent() is VBoxContainer:
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if c is Label:
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_touch_sized(c, min_h)

func _open_pause_touch() -> void:
	var vp := get_viewport()
	var dp: float = TOUCH_SCROLL.dp(vp)
	var min_h: float = ceilf(52.0 * dp)  # >= 48 dp
	pause_ui = Control.new()
	pause_ui.name = "Pause"
	pause_ui.theme = touch_theme(dp)
	pause_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_ui.add_child(_scrim())
	pause_ui.add_child(_vignette())
	var margin := MarginContainer.new()
	margin.name = "SafeArea"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ins: Array = load("res://ui/hud.gd").safe_insets(vp)
	for k in 4:
		margin.add_theme_constant_override(["margin_left", "margin_top", "margin_right", "margin_bottom"][k], int(ins[k] + 8.0 * dp))
	pause_ui.add_child(margin)
	var panel := PanelContainer.new()
	margin.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", int(8.0 * dp))
	panel.add_child(layout)
	var head := GridContainer.new()  # Resume + 5 tabs: 6 across in landscape, a clean 3 x 2 grid in portrait
	head.name = "Header"
	head.columns = 6 if vp.get_visible_rect().size.x > vp.get_visible_rect().size.y else 3
	vp.size_changed.connect(func(): head.columns = 6 if vp.get_visible_rect().size.x > vp.get_visible_rect().size.y else 3)
	head.add_theme_constant_override("h_separation", int(6.0 * dp))
	head.add_theme_constant_override("v_separation", int(6.0 * dp))
	var resume := _button("Resume", close_pause)
	resume.name = "Resume"
	resume.alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume.custom_minimum_size = Vector2(0, min_h)
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(resume)
	layout.add_child(head)
	head.child_entered_tree.connect(func(n): if n.name == "ExploreLinks": n.queue_free())  # explore.gd decorates Resume's parent
	var sc: ScrollContainer = TOUCH_SCROLL.new()
	sc.name = "TouchScroll"
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pages := {}
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	for k in TOUCH_TABS:
		var pv := VBoxContainer.new()
		pv.name = k + "Page"
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_theme_constant_override("separation", int(8.0 * dp))
		content.add_child(pv)
		pages[k] = pv
	# Game page (the column pause_opened hooks: heading at 0, rule at 1 for weather's forecast line)
	var v: VBoxContainer = pages["Game"]
	v.add_child(_label("Paused", "Heading"))
	v.add_child(_rule(260))
	v.add_child(_button("Get unstuck", func():
		close_pause()
		if main and main.has_method("recover_stuck"):
			main.recover_stuck()))
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and ex.has_method("open_page"):
		for k in ["Journal", "Postcards"]:
			var b := _button(k, func(): ex.open_page(k))
			b.name = k + "Button"
			if ex.has_method("_count") and ex.main != null:
				b.text = "%s   %s" % [k, ex._count(k)]
			v.add_child(b)
		v.child_entered_tree.connect(func(n): if n.name == "ExploreLinks": n.queue_free())
	# settings, dealt onto the tabs by their section labels
	var all := _settings(true)
	var group := "World"
	for c in all.get_children():
		if c is Label:
			group = SETTING_GROUP.get(String(c.text).to_upper(), group)
		elif c.name == "UltraNote":
			group = "Display"
		all.remove_child(c)
		pages[group].add_child(c)
	all.free()
	v.add_child(_button("Wardrobe", open_wardrobe))
	v.add_child(_button("Quit to title", func(): close_pause(); main.to_title()))
	var ctl := _label(CONTROLS.replace("     ", "\n"), "")
	ctl.name = "ControlsText"
	pages["Controls"].add_child(ctl)
	for k in TOUCH_TABS:
		if pages[k].get_child_count() == 0:
			pages[k].add_child(_label("Nothing here yet", ""))
		_touch_sized(pages[k], min_h)
	# tab chips
	var tabs := {}
	var show_tab := func(name: String):
		for k in TOUCH_TABS:
			pages[k].visible = k == name
			tabs[k].set_pressed_no_signal(k == name)
		sc.scroll_vertical = 0
	var group_btn := ButtonGroup.new()
	for k in TOUCH_TABS:
		var t := Button.new()
		t.name = k + "Tab"
		t.text = k
		t.toggle_mode = true
		t.button_group = group_btn
		t.theme_type_variation = "ChipButton"
		t.custom_minimum_size = Vector2(0, min_h)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.pressed.connect(func(): show_tab.call(k))
		head.add_child(t)
		tabs[k] = t
	show_tab.call("Game")
	layout.add_child(sc)
	pause_opened.emit(v)
	add_child(pause_ui)
	main.save_time()

func close_pause():
	if pause_ui:
		pause_ui.queue_free()
		pause_ui = null
	get_tree().paused = false
	main.save_time()

# --- loading ---------------------------------------------------------------------------------------

# A bundled still (ui/loading/, rendered with tools/render_stills.gd) in a warm photo tone and vignette,
# a dark scrim along the bottom, a one-line "Loading Greenville" with a slow ellipsis, and under it ONE fact
# (main.loading_tip(), never wrapped: shrunk to fit, or skipped for a shorter one) that cross-fades to the
# next every FACT_S seconds. No live viewport grab: on first launch the viewport is blank, and from the title
# it would catch the menu.
# The world build blocks the main thread (~30 s) with no frames in between, so nothing here may depend on
# _process or on a CanvasItem redraw: every fact and dot is a Label laid out and drawn before the build, and
# the animation only changes their modulate (applied straight to the RenderingServer). _loading_tick runs
# from process_frame and, during the build, from SceneTree.node_added (every node the builder adds), at most
# 30 times a second, and presents a frame with RenderingServer.force_draw.
const STILLS := ["unity_reedy_spring", "trail_tunnel_summer", "falls_park_lawn"]
const FACT_S := 5.0      # seconds per fact
const FADE_S := 0.8      # cross-fade
const FACT_W := 1100.0   # one line in the 1280 design canvas
const FACTS := 6
var _load: Control
var _load_t0 := 0
var _load_last := 0
var _facts: Array[Label] = []
var _dots: Array[Label] = []
var _fact_i := -1
var load_draws := 0      # frames presented during the loading screen (checks, render stills)
var _loop_ms := 0        # the last process frame while the loading screen is up (a live main loop draws itself)
var _draw_ms := 0        # the last force_draw's cost: the throttle never lets drawing take over the loading
const BAR_W := 240.0     # loading progress bar, design px
var _bar: ColorRect
var load_frac := 0.0     # the bar's value (checks): main's World load_progress, never going back
var progress_src := Callable()  # when set (main.begin), the bar reads it instead of the world build
var load_changes := 0    # fact changes shown

func show_loading() -> Control:
	if not has_node("DisplayPrefs"):
		add_child(DISPLAY.new())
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
	scrim.texture = _gradient(Vector2(0, 1), [[0.0, Color(0.05, 0.035, 0.025, 0.0)], [1.0, Color(0.05, 0.035, 0.025, 0.9)]])
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.anchor_top = 0.55
	c.add_child(scrim)
	c.add_child(_vignette())
	# status: small caps + three dots that breathe in turn
	var status := HBoxContainer.new()
	status.name = "Status"
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	status.offset_left = -300
	status.offset_right = 300
	status.offset_top = -150
	status.offset_bottom = -124
	status.add_theme_constant_override("separation", 1)
	var st := _label("Loading Greenville")
	st.name = "Text"
	st.add_theme_font_size_override("font_size", 17)
	status.add_child(st)
	_dots.clear()
	for i in 3:
		var d := _label(".")
		d.add_theme_font_size_override("font_size", 17)
		d.modulate.a = 0.25
		status.add_child(d)
		_dots.append(d)
	c.add_child(status)
	var rule := _rule(180)
	rule.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	rule.offset_left = -90
	rule.offset_right = 90
	rule.offset_top = -118
	rule.offset_bottom = -117
	rule.texture = _gradient(Vector2(1, 0), [[0.0, Color(ACCENT, 0.0)], [0.5, Color(ACCENT, 0.8)], [1.0, Color(ACCENT, 0.0)]])
	c.add_child(rule)
	# the real build progress (world_builder.load_progress, 0..1): a thin accent bar over a faint track above the rule
	var track := ColorRect.new()
	track.name = "Progress"
	track.color = Color(ACCENT, 0.18)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	track.offset_left = -BAR_W / 2
	track.offset_right = BAR_W / 2
	track.offset_top = -123
	track.offset_bottom = -121
	_bar = ColorRect.new()
	_bar.name = "Fill"
	_bar.color = Color(ACCENT, 0.9)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.size = Vector2(0, 2)
	track.add_child(_bar)
	c.add_child(track)
	load_frac = 0.0
	# the facts: one line each, stacked in the same place; only their alpha animates
	_facts.clear()
	var font: Font = c.theme.get_font("font", "Label")
	var seen := {}
	for n in 40:
		if _facts.size() >= FACTS:
			break
		var f: String = main.loading_tip().strip_edges().get_slice("\n", 0).strip_edges()  # the first line only: never a fragment
		if f == "" or seen.has(f):
			continue
		seen[f] = true
		var sz := 19
		while sz > 14 and font.get_string_size(f, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > FACT_W:
			sz -= 1
		if font.get_string_size(f, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > FACT_W:
			continue  # too long for one line even at 14 px: pick another
		var l := Label.new()
		l.name = "Tip" if _facts.is_empty() else "Fact%d" % _facts.size()
		l.theme_type_variation = "Tip"
		l.text = f
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = false
		l.add_theme_font_size_override("font_size", sz)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		l.offset_left = -FACT_W / 2 - 40
		l.offset_right = FACT_W / 2 + 40
		l.offset_top = -108
		l.offset_bottom = -76
		l.modulate.a = 0.0
		c.add_child(l)
		_facts.append(l)
	add_child(c)
	_load = c
	add_to_group("loading_tick")
	_load_t0 = Time.get_ticks_msec()
	_load_last = 0
	_fact_i = -1
	load_draws = 0
	load_changes = 0
	_loading_tick(true)
	# main.gd shows this for two frames and then builds the world with the main thread blocked (~30 s). On a
	# fullscreen launch the window is still resizing in those frames and every resize clears the back buffer,
	# so the screen stayed black for the whole build: present a frame on every process_frame and, during the
	# build, from node_added (throttled in _loading_tick).
	# Pack round (Ultra on 8 GB): only while the main loop is blocked. On Continue the loop runs and streaming adds
	# thousands of nodes a frame; each node_added force_draw was a full 3D frame (0.6 s on Forward+ Ultra on the M1),
	# so one process frame took up to 110 s and Continue 350 s. _loop_ms marks the last live process frame.
	_loop_ms = 0
	var tick := func(): _loop_ms = Time.get_ticks_msec(); _loading_tick(false)
	var tick_node := func(_n): _loading_tick(false)
	get_tree().process_frame.connect(tick)
	if DisplayServer.get_name() != "headless":
		get_tree().node_added.connect(tick_node)
	c.tree_exiting.connect(func():
		get_tree().process_frame.disconnect(tick)
		if get_tree().node_added.is_connected(tick_node): get_tree().node_added.disconnect(tick_node)
		_load = null)
	return c

# For long build steps that add no nodes (the world builder's terrain / foliage passes): any code may call
# get_tree().call_group("loading_tick", "loading_tick") inside its loops; throttled to 30 draws a second.
func loading_tick():
	_loading_tick(false)

# Elapsed-time animation of the loading screen: fact cross-fade, ellipsis; presents a frame when drawing.
func _loading_tick(first: bool):
	if _load == null or not is_instance_valid(_load) or not _load.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if not first and now - _load_last < maxi(33, _draw_ms):  # at most every 33 ms, and never more than half the time drawing
		return
	_load_last = now
	var t := (now - _load_t0) / 1000.0
	if not _facts.is_empty():
		var i := int(t / FACT_S) % _facts.size()
		var u := fmod(t, FACT_S)
		for k in _facts.size():
			var a := 0.0
			if k == i:
				a = 1.0 if t < FACT_S else clampf(u / FADE_S, 0.0, 1.0)  # the first fact is up from frame one
			elif k == (i - 1 + _facts.size()) % _facts.size() and t >= FACT_S:
				a = clampf(1.0 - u / FADE_S, 0.0, 1.0)
			if _facts[k].modulate.a != a:
				_facts[k].modulate.a = a
		if i != _fact_i:
			if _fact_i >= 0:
				load_changes += 1
			_fact_i = i
	var w: Node = main.get_node_or_null("World") if main else null
	if progress_src.is_valid():  # Continue / New game: the place round the rider streaming in (main.begin)
		load_frac = maxf(load_frac, float(progress_src.call()))
	elif w and "load_progress" in w:
		load_frac = maxf(load_frac, float(w.load_progress))
	if _bar and is_instance_valid(_bar):
		_bar.size = Vector2(BAR_W * load_frac, 2)
	for k in _dots.size():  # a slow wave across the three dots
		_dots[k].modulate.a = 0.25 + 0.75 * clampf(sin(t * 3.2 - k * 0.9) * 0.5 + 0.5, 0.0, 1.0)
	# present a frame ourselves only in the first 0.5 s (the fullscreen resize clears the back buffer) or while the main
	# loop is blocked (the world build: no process frame for 150 ms); a live loop draws its own frames
	var blocked := now - _loop_ms > 150 or now - _load_t0 < 500
	if DisplayServer.get_name() != "headless" and not first and blocked:
		RenderingServer.force_draw(true)
		load_draws += 1
		_draw_ms = Time.get_ticks_msec() - now
		_load_last = Time.get_ticks_msec()

func _process(dt):
	t += dt
	if title_cam:  # slow drift around the vista pose: +-2.5 deg yaw, a little sway
		title_cam.global_transform = cam_base.rotated_local(Vector3.UP, sin(t * 0.05) * 0.045).translated_local(Vector3(sin(t * 0.031) * 0.4, sin(t * 0.043) * 0.08, 0))
	if slider and main.env and not slider.has_focus():
		slider.set_value_no_signal(main.env.hour)
