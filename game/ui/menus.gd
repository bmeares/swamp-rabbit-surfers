# Title screen (live world from the Liberty Bridge deck toward the falls, drifting), loading screen
# (a bundled vignetted still of Greenville, ui/loading/, + a tips.json tip), pause menu (Esc). One warm, restrained theme:
# serif title, small-caps labels, dark translucent panels. Works headless (no title camera there).
extends CanvasLayer

const ACCENT := Color(0.86, 0.64, 0.4)
const TEXT := Color(0.96, 0.91, 0.82)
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

static func make_theme() -> Theme:
	var th := Theme.new()
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Noto Serif", "DejaVu Serif", "Liberation Serif", "serif"])
	var sans := SystemFont.new()
	sans.font_names = PackedStringArray(["Inter", "Noto Sans", "DejaVu Sans", "sans-serif"])
	var caps := FontVariation.new()
	caps.base_font = sans
	caps.spacing_glyph = 3
	th.default_font = sans
	th.default_font_size = 18
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.1, 0.075, 0.06, 0.82)
	panel.set_corner_radius_all(10)
	panel.set_border_width_all(1)
	panel.border_color = Color(ACCENT, 0.45)
	panel.set_content_margin_all(26)
	th.set_stylebox("panel", "PanelContainer", panel)
	for st in [["normal", Color(0.2, 0.15, 0.11, 0.55)], ["hover", Color(0.42, 0.28, 0.17, 0.85)], ["pressed", Color(0.55, 0.36, 0.2, 0.9)],
			["focus", Color(0, 0, 0, 0)], ["disabled", Color(0.15, 0.12, 0.1, 0.35)]]:
		var b := StyleBoxFlat.new()
		b.bg_color = st[1]
		b.set_corner_radius_all(6)
		b.set_content_margin_all(10)
		if st[0] == "focus":
			b.set_border_width_all(1)
			b.border_color = ACCENT
		for ty in ["Button", "OptionButton", "CheckButton"]:
			th.set_stylebox(st[0], ty, b)
	for ty in ["Button", "OptionButton", "CheckButton", "Label"]:
		th.set_color("font_color", ty, TEXT)
	for ty in ["Button", "OptionButton", "CheckButton"]:
		th.set_color("font_hover_color", ty, Color(1.0, 0.86, 0.62))
		th.set_color("font_disabled_color", ty, Color(TEXT, 0.35))
	th.set_type_variation("TitleLabel", "Label")
	th.set_font("font", "TitleLabel", serif)
	th.set_font_size("font_size", "TitleLabel", 58)
	th.set_type_variation("SmallCaps", "Label")
	th.set_font("font", "SmallCaps", caps)
	th.set_font_size("font_size", "SmallCaps", 13)
	th.set_color("font_color", "SmallCaps", ACCENT)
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
	r.material = _shader("shader_type canvas_item;\nvoid fragment() { float d = distance(UV, vec2(0.5)); COLOR = vec4(0.05, 0.03, 0.02, smoothstep(0.35, 0.85, d) * 0.85); }")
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
	title_ui.add_child(_vignette())
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.position += Vector2(72, -420)
	box.add_theme_constant_override("separation", 10)
	box.add_child(_label("Swamp Rabbit Surfers", "TitleLabel"))
	box.add_child(_label("Greenville, South Carolina"))
	box.add_child(Control.new())
	var has_save := FileAccess.file_exists(main.SAVE)
	var cont := _button("Continue", func(): main.begin(false))
	cont.disabled = not has_save
	box.add_child(cont)
	box.add_child(_button("New Game", func(): main.begin(true)))
	var ward := _outfits()
	ward.visible = false
	box.add_child(_button("Wardrobe", func(): ward.visible = not ward.visible))
	box.add_child(ward)
	var sets := _settings(false)
	sets.visible = false
	box.add_child(_button("Settings", func(): sets.visible = not sets.visible))
	box.add_child(sets)
	box.add_child(_button("Quit", func(): main.save_time(); get_tree().quit()))
	title_ui.add_child(box)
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
		for p in TIME_PRESETS:
			row.add_child(_button(p, func(): set_preset(p)))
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
	pause_ui.add_child(_vignette())
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position -= Vector2(210, 300)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(_label("Paused", "TitleLabel"))
	v.add_child(_button("Resume", close_pause))
	v.add_child(_settings(true))
	v.add_child(_label("Wardrobe"))
	v.add_child(_outfits())
	var ctl := _label(CONTROLS, "")
	ctl.visible = false
	v.add_child(_button("Controls", func(): ctl.visible = not ctl.visible))
	v.add_child(ctl)
	v.add_child(_button("Quit to title", func(): close_pause(); main.to_title()))
	panel.add_child(v)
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
	tip.custom_minimum_size = Vector2(720, 120)
	tip.position += Vector2(-360, -170)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	c.add_child(tip)
	add_child(c)
	return c

func _process(dt):
	t += dt
	if title_cam:  # slow drift around the vista pose: +-2.5 deg yaw, a little sway
		title_cam.global_transform = cam_base.rotated_local(Vector3.UP, sin(t * 0.05) * 0.045).translated_local(Vector3(sin(t * 0.031) * 0.4, sin(t * 0.043) * 0.08, 0))
	if slider and main.env and not slider.has_focus():
		slider.set_value_no_signal(main.env.hour)
