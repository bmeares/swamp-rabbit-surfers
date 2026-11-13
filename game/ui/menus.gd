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
const CONTROLS_PAD := "Move: left stick     Sprint: LT or RT, including while riding     Jump: A     Dive: B\nUse: X     Map: LB     Postcard camera: RB     Save postcard: RT     Actions: D-pad right     Switch ride: Y     View: D-pad left     Pause: Start\nQuest log: D-pad up     Bike Taxi: D-pad down     Hammock: L3 click\nRiding: release stick to coast; pull back to brake. Toys / items: B.\nTricks: hold R3 for a wheelie / board manual; tap R3 in the air for a trick. Skates: tap R3 to twirl.\nPhoto camera: left stick orbit/tilt     LT + stick dolly     LB/RB zoom     D-pad grade/frame     Y grid     A hide player\nMenus: D-pad / left stick to move, A select, B back, LB / RB switch tabs, right stick scrolls.     Info card: View "
const CONTROLS_TOUCH := "Move: on-screen stick     Sprint: Sprint button     Jump: Jump button     Use: Use button\nMap, postcard camera, actions, and pause: top-right controls     Save a postcard: Save button\nRiding: release stick to coast; pull back to brake.\nSwitch ride: Wheels button     Bike Taxi: Bike Taxi button     Actions: Actions button\nPhoto camera: drag to orbit/tilt     Use the on-screen buttons to change the grade, hide the player, save, or leave."
const CONTROLS_KEYBOARD := "Move: W A S D     Sprint: Shift (on foot and while riding)     Jump: Space     Dive: Ctrl\nUse: F     Map: M     Postcard camera: P     Save postcard: Enter     Actions: B     Switch ride: Tab     View: V\nQuest log: J     Bike Taxi: C     Hammock: H     Pause: Esc\nRiding: release W to coast; S to brake. Toys / items: G.\nTricks: hold K for a wheelie / board manual; tap K in the air for a trick. Skates: tap K to twirl.\nPhoto camera: A/D orbit, W/S tilt, Shift + W/S dolly, Z/X zoom, V grade, N frame, H grid, O hide player."

func controls_text() -> String:
	var text := CONTROLS_TOUCH if OS.has_feature("mobile") else CONTROLS_PAD if preload("res://ui/input_prompts.gd").pad() else CONTROLS_KEYBOARD
	return text + "\nJump: tap for a short hop; hold for more height. Press again in the air to use an ear hop."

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
const UISIZE = preload("res://ui/ui_size.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const WARDROBE = preload("res://ui/wardrobe.gd")
const A11Y = preload("res://ui/a11y_prefs.gd")
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")
const ICONS = preload("res://ui/icons.gd")
const UI_FONTS = preload("res://ui/ui_fonts.gd")
# b93: the symbol fallback chain is on the shared FontFiles before any theme / HUD label uses them (this script is
# preloaded by main, hud and touch_controls, so its static init runs first).
static var _fonts_ready: bool = UI_FONTS.install()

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
static var _desk_switch: Array[Texture2D] = []
static func make_theme() -> Theme:
	var th := Theme.new()
	UI_FONTS.install()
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
	# b33: 2 px frame, 4 px spine and a faint warm wash so the focused row reads on a 7" Deck at arm's length
	var focus := _box(Color(ACCENT, 0.12), Color(GOLD, 0.9), 2)
	focus.border_width_left = 4
	focus.expand_margin_left = 1
	focus.expand_margin_right = 1
	focus.expand_margin_top = 1
	focus.expand_margin_bottom = 1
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
		th.set_color("font_disabled_color", ty, Color(TEXT, 0.52))
		th.set_color("font_outline_color", ty, shadow)
		th.set_constant("outline_size", ty, 0)
		th.set_constant("h_separation", ty, 12)
	# b93: the same pill switches the phone theme draws (Godot's stock toggle was a near-invisible grey dot on these
	# dark panels, e.g. Title > Settings > Color-blind-safe lane colors). Built once, shared by every theme.
	if _desk_switch.is_empty():
		var sw := Vector2i(40, 24)
		_desk_switch = [_switch_icon(sw, true), _switch_icon(sw, false), _switch_icon(sw, true, 0.4), _switch_icon(sw, false, 0.4)]
	for st in ["checked", "checked_mirrored"]: th.set_icon(st, "CheckButton", _desk_switch[0])
	for st in ["unchecked", "unchecked_mirrored"]: th.set_icon(st, "CheckButton", _desk_switch[1])
	th.set_icon("checked_disabled", "CheckButton", _desk_switch[2])
	th.set_icon("unchecked_disabled", "CheckButton", _desk_switch[3])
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
	th.set_color("font_placeholder_color", "LineEdit", Color(TEXT, 0.64))
	th.set_color("caret_color", "LineEdit", GOLD)
	th.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	# sliders: a thin cream track, gold fill, gold frame on focus
	var track := _box(Color(TEXT, 0.18), Color(0, 0, 0, 0), 0, 3, 0, 3)
	var fill := _box(Color(ACCENT, 0.9), Color(0, 0, 0, 0), 0, 3, 0, 3)
	var fill_hi := _box(GOLD, Color(0, 0, 0, 0), 0, 3, 0, 3)
	var sfocus := _box(Color(ACCENT, 0.08), Color(GOLD, 0.95), 2, 5, 4, 4)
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
	l.add_theme_font_size_override("font_size", 15)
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

func open_updates():
	var dp: float = TOUCH_SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.0
	var gu := _updater()
	if gu: gu.open_menu(touch_theme(dp) if TOUCH.wanted() else make_theme(), dp)

# b36: the GameUpdate autoload by path, not by its global name: a check run with `-s` compiles this file (preloaded by
# touch_controls / hud) before autoload globals exist, and the bare name failed every such check.
func _updater() -> Node:
	return get_node_or_null("/root/GameUpdate") if is_inside_tree() else null

func show_title():
	if not has_node("DisplayPrefs"):
		add_child(DISPLAY.new())
	get_tree().paused = false
	if title_ui:
		title_ui.queue_free()
	title_ui = Control.new()
	title_ui.name = "Title"
	title_ui.theme = make_theme()
	title_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Keep the prerender behind the menu throughout world preparation.
	var background := TextureRect.new()
	background.name = "TitleBackground"
	background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	background.texture = load("res://ui/loading/b40_falls.png")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_ui.add_child(background)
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
	var cont := _button("Continue", _continue_game)
	cont.disabled = not has_save
	box.add_child(cont)
	box.add_child(_button("New Game", func(): show_slots(true)))
	box.add_child(_button("Game Slots", func(): show_slots(false)))
	# b39: no title Wardrobe: each slot keeps its own look (a new game opens the Wardrobe; Pause → Wardrobe changes it)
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
	sv.add_child(_button("Game updates", open_updates))
	sv.add_child(_settings(false))
	if TOUCH.wanted(): _touch_sized(sv, 48.0)  # b93: the title's dropdowns were 41 px tall on a phone (pause uses 52 dp)
	sc.add_child(sv)
	sets.add_child(sc)
	# b51 (Bennett: the Deck cut the menu off; the co-op panel was confusing): one "Play with Friends" screen
	# (Join a friend online / Play on this screen). Inviting friends happens in a loaded game: Pause > Friends.
	var friends_b := _button("Play with Friends", show_friends)
	friends_b.name = "Friends"
	box.add_child(friends_b)
	box.add_child(_button("Settings", func(): sets.visible = not sets.visible))
	box.add_child(_button("Quit", func(): main.quit_now() if main.has_method("quit_now") else get_tree().quit()))  # saves, exits at once
	title_ui.add_child(box)
	title_ui.add_child(sets)
	title_ui.add_child(_version())
	add_child(title_ui)
	title_ui.resized.connect(_fit_title)
	_fit_title()
	_fit_title.call_deferred()
	(cont if has_save else box.get_node("NewGame")).grab_focus()
	refresh_title_vista()
	if _updater(): _updater().title_ready()

func refresh_title_vista():
	pass  # Stable prerendered title imagery replaces a partially streamed live view.

func _continue_game():
	main.slots()
	var id := 1
	if main.SAVE.begins_with("user://slot_"): id = int(main.SAVE.trim_prefix("user://slot_").trim_suffix(".json"))
	main.select_slot(id)

# b51: the title column always fits the screen (Deck 1280 x 800 at Large / Larger UI size, phones, short windows):
# the display title steps down in size and the column moves up before anything would leave the screen. Settings
# opens beside it at the same height.
const TITLE_SIZES := [64, 54, 46, 40, 34]
func _fit_title():
	if title_ui == null or not is_instance_valid(title_ui) or not title_ui.is_inside_tree(): return
	var box: Control = title_ui.get_node_or_null("Menu")
	var sets: Control = title_ui.get_node_or_null("SettingsPanel")
	if box == null: return
	var vis: Vector2 = title_ui.get_viewport().get_visible_rect().size
	var title: Label = box.get_child(0) as Label
	var bottom := 52.0   # the version strip
	var top := 0.0
	for fs in TITLE_SIZES:
		if title: title.add_theme_font_size_override("font_size", fs)
		var h: float = box.get_combined_minimum_size().y
		top = clampf(vis.y * 0.12, 20.0, maxf(20.0, vis.y - bottom - h))
		if top + h <= vis.y - bottom: break
	box.anchor_top = 0.0
	box.anchor_bottom = 0.0
	box.offset_top = top
	box.offset_bottom = top + box.get_combined_minimum_size().y
	box.offset_left = clampf(vis.x * 0.068, 20.0, 88.0)
	box.offset_right = box.offset_left + 400.0
	if sets:
		var settings_width := maxf(380.0, sets.get_combined_minimum_size().x)
		sets.anchor_top = 0.0
		sets.offset_top = top
		sets.offset_left = minf(box.offset_right + 32.0, maxf(16.0, vis.x - settings_width - 16.0))
		sets.offset_right = sets.offset_left + settings_width
		sets.offset_bottom = -maxf(24.0, minf(56.0, vis.y * 0.07))

func _focus_title(button := "NewGame"):
	if title_ui == null: return
	var b: Control = title_ui.get_node_or_null("Menu/" + button)
	if b == null or (b is BaseButton and b.disabled): b = title_ui.get_node_or_null("Menu/NewGame")
	if b: b.grab_focus.call_deferred()

# --- b51 Play with Friends (title) ---------------------------------------------------------------------------
# Two plain choices. Hosting never happens on the title: a friend loads their own game and invites from Pause > Friends.
func show_friends():
	if title_ui == null or title_ui.has_node("ModeChoice"): return
	if get_tree().has_meta("party_pending"): get_tree().remove_meta("party_pending")
	var ui := _slot_dialog("Play with Friends", 640.0)
	var shade: Control = ui[0]
	var body: VBoxContainer = ui[1]
	var dp: float = ui[3]
	shade.set_meta("screen", "friends")
	var join_b := _choice_button("Join a friend online", "Your friend invites you from their game and tells you the room code.", dp, func():
		_close_slots(shade, false)
		show_join_friend())
	join_b.name = "JoinFriend"
	body.add_child(join_b)
	var here := _choice_button("Play on this screen", "Up to twelve players, one controller each. Friends press Start on their controller to join before loading or while you play.", dp, func():
		_close_slots(shade, false)
		show_play_here())
	here.name = "PlayHere"
	body.add_child(here)
	var compete := _choice_button("Party Mode", "Party Games, city racing in the Greenville Cup, or Practice. Pick your name, outfit and ride, then friends press Start to join.", dp, func():
		_close_slots(shade, false)
		main.begin_party())
	compete.name = "Competitive"
	body.add_child(compete)
	var hint := _label("Want friends in your game? Load it, then Pause > Friends > Invite online friends.", "")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color(TEXT, 0.72))
	body.add_child(hint)
	_footer(ui[2], dp, func():
		_close_slots(shade, false)
		_focus_title("Friends"))
	ControllerUI.focus_screen(shade)
	join_b.grab_focus.call_deferred()

func show_play_here():
	if title_ui == null or title_ui.has_node("ModeChoice"): return
	var ui := _slot_dialog("Play on this screen", 620.0)
	var shade: Control = ui[0]
	var body: VBoxContainer = ui[1]
	var dp: float = ui[3]
	shade.set_meta("screen", "play_here")
	var staging: Control=load("res://coop/mini_lobby.gd").new()
	body.add_child(staging)
	staging.setup(self)
	var first: Button = null
	if FileAccess.file_exists(main.SAVE):
		first = _choice_button("Continue", "Load your last game.", dp, _continue_game)
		first.name = "Continue"
		body.add_child(first)
	var pick := _choice_button("Choose a game", "Your game slots.", dp, func():
		_close_slots(shade, false)
		show_slots(false))
	pick.name = "ChooseGame"
	body.add_child(pick)
	var fresh := _choice_button("New game", "", dp, func():
		_close_slots(shade, false)
		show_slots(true))
	fresh.name = "NewGame"
	body.add_child(fresh)
	_footer(ui[2], dp, func():
		_close_slots(shade, false)
		show_friends())
	ControllerUI.focus_screen(shade)
	staging.find_child("HostWardrobe",true,false).grab_focus.call_deferred()

func open_coop_host_wardrobe():
	if is_instance_valid(wardrobe_ui):return
	var look: Dictionary=get_tree().get_meta("coop_host_look",main.PLAYER.saved_look(main.save))
	wardrobe_ui=WARDROBE.new(self,look)
	wardrobe_ui.done.connect(func(chosen):get_tree().set_meta("coop_host_look",main.PLAYER.story_look(chosen)))
	add_child(wardrobe_ui)

const CODE_KEYS := "ABCDEFGHJKMNPQRSTVWXYZ0123456789"  # a room code's characters (net.gd ABC), letters first
func show_join_friend():
	if title_ui == null or title_ui.has_node("ModeChoice"): return
	var net := get_node_or_null("/root/Net")
	var ui := _slot_dialog("Join a friend", 620.0)
	var shade: Control = ui[0]
	var body: VBoxContainer = ui[1]
	var dp: float = ui[3]
	shade.set_meta("screen", "join_friend")
	var how := _label("Enter the room code your friend sees in their game (Pause > Friends).", "")
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(how)
	var code := LineEdit.new()
	code.name = "JoinCode"
	code.max_length = 16 # accept pasted codes containing spaces or a hyphen before cleaning
	code.placeholder_text = "_ _ _ _ _"
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.add_theme_font_size_override("font_size", int(40 * dp))
	code.custom_minimum_size = Vector2(minf(300 * dp, get_viewport().get_visible_rect().size.x - 96 * dp), 64 * dp)
	code.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	code.text_changed.connect(func(t: String):
		var up := t.to_upper().replace("-", "").replace(" ", "").left(5)
		if up != t:
			code.text = up
			code.caret_column = up.length())
	body.add_child(code)
	var grid := GridContainer.new()
	grid.name = "Keys"
	grid.columns = 8
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", int(6 * dp))
	grid.add_theme_constant_override("v_separation", int(6 * dp))
	for ch in CODE_KEYS:
		var k := Button.new()
		k.name = "Key" + ch
		k.text = ch
		k.alignment = HORIZONTAL_ALIGNMENT_CENTER
		k.custom_minimum_size = Vector2(52 * dp, 44 * dp)
		k.add_theme_font_size_override("font_size", int(22 * dp))
		k.pressed.connect(func():
			if code.text.length() < 5:
				code.text += ch
				code.caret_column = code.text.length())
		grid.add_child(k)
	body.add_child(grid)
	var st := Label.new()
	st.name = "CoopStatus"
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if net and net.notice == "" and not net.get("_busy"): net.status = ""
	st.text = net.status if net else ""
	st.visible = not st.text.is_empty()
	var go := func():
		if net == null or net.get("_busy") or net.get("_joining_build") or net.online(): return
		if net.room_code(code.text) == "":
			net.status = "A room code has 5 characters. Check it with your friend."
			return
		net.join(code.text)
	code.text_submitted.connect(func(_t): go.call())
	var row := HBoxContainer.new()
	row.name = "Actions"
	row.add_theme_constant_override("separation", int(10 * dp))
	var del := _button("Delete", func(): code.text = code.text.left(maxi(0, code.text.length() - 1)))
	del.alignment = HORIZONTAL_ALIGNMENT_CENTER
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(del)
	var join := _button("Join", go)
	join.name = "Join"
	join.alignment = HORIZONTAL_ALIGNMENT_CENTER
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	# Pairing feedback stays beside Back, visible even when the keypad scrolls on short screens.
	(ui[2] as VBoxContainer).add_child(st)
	if net: net._status_label = st
	# Tucked away: a game on the same Wi-Fi shows a network code (or an IP address)
	var lan_box := VBoxContainer.new()
	lan_box.name = "Network"
	lan_box.visible = false
	var lan := LineEdit.new()
	lan.name = "LanCode"
	lan.set_meta("controller_keyboard_title","Network code or IP address")
	lan.placeholder_text = "Network code or IP address"
	lan.max_length = 21
	lan_box.add_child(lan)
	var lan_go := _button("Join on this network", func(): if net: net.join(lan.text))
	lan_go.name = "JoinLan"
	lan_box.add_child(lan_go)
	lan.text_submitted.connect(func(_t): if net: net.join(lan.text))
	var lan_b := _button("Join on local network", func():
		lan_box.visible = not lan_box.visible
		if lan_box.visible: lan.grab_focus.call_deferred()
		ControllerUI.focus_screen.call_deferred(shade))
	lan_b.name = "LanToggle"
	lan_b.add_theme_font_size_override("font_size", int(16 * dp))
	lan_b.add_theme_color_override("font_color", Color(TEXT, 0.7))
	body.add_child(lan_b)
	body.add_child(lan_box)
	var fit_keys := func():
		if not is_instance_valid(grid): return
		var view := get_viewport().get_visible_rect().size
		grid.columns = 4 if view.x < 560 * dp else 8
		code.custom_minimum_size.x = maxf(0.0, minf(300 * dp, view.x - 96 * dp))
	shade.resized.connect(fit_keys)
	fit_keys.call()
	var status_tick := Timer.new()
	var pairing_state := {"busy": false, "back": null}
	status_tick.wait_time = 0.1
	status_tick.autostart = true
	status_tick.timeout.connect(func():
		if not is_instance_valid(join): return
		var busy: bool = net != null and (net.get("_busy") or net.get("_joining_build") or net.online())
		join.disabled = busy
		join.text = "Joining..." if busy else ("Retry" if net and net.status != "" else "Join")
		lan_go.disabled = busy
		lan_b.disabled = busy
		del.disabled = busy
		code.editable = not busy
		lan.editable = not busy
		for key: Button in grid.get_children(): key.disabled = busy
		if busy and not pairing_state.busy and is_instance_valid(pairing_state.back): pairing_state.back.grab_focus()
		elif not busy and pairing_state.busy and get_viewport().gui_get_focus_owner() == pairing_state.back: join.grab_focus()
		pairing_state.busy = busy
		if net: st.text = net.status
		st.visible = not st.text.is_empty())
	shade.add_child(status_tick)
	pairing_state.back = _footer(ui[2], dp, func():
		if net and net.has_method("cancel_join"): net.cancel_join()
		_close_slots(shade, false)
		show_friends())
	# Primary pairing action is always visible with its status and cancellation control.
	join.custom_minimum_size.y = ceilf(48 * dp) if TOUCH.wanted() else 0.0
	(pairing_state.back.get_parent() as HBoxContainer).add_child(join)
	ControllerUI.focus_screen(shade)
	(grid.get_child(0) as Control).grab_focus.call_deferred()

func _slot_dialog(title: String, wide := 560.0) -> Array:
	var shade := Control.new()
	shade.name = "ModeChoice"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new();veil.color=Color(INK,.82);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.add_child(veil)
	var center := CenterContainer.new();center.name="Center";center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.add_child(center)
	var panel := PanelContainer.new();panel.name="Panel";center.add_child(panel)
	var dp:float=TOUCH_SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.0
	shade.theme=touch_theme(dp)
	var view:=get_viewport().get_visible_rect().size
	panel.custom_minimum_size=Vector2(minf(view.x-32*dp,wide*dp),0)  # b39: as tall as its content (the list scrolls past the screen)
	var column:=VBoxContainer.new();column.name="Column";column.add_theme_constant_override("separation",int(10*dp));panel.add_child(column)
	column.add_child(_label(title,"Heading"))
	column.add_child(_rule(260))
	var sc:ScrollContainer=TOUCH_SCROLL.new();sc.size_flags_vertical=Control.SIZE_EXPAND_FILL;sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;sc.follow_focus=true;column.add_child(sc)
	var body:=VBoxContainer.new();body.name="Body";body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;body.add_theme_constant_override("separation",int(8*dp));sc.add_child(body)
	title_ui.add_child(shade)
	var fit:=func():
		if not is_instance_valid(body):return
		var current_view := get_viewport().get_visible_rect().size
		panel.custom_minimum_size.x = maxf(0.0, minf(current_view.x - 32 * dp, wide * dp))
		var room:float=current_view.y-32*dp-(column.get_combined_minimum_size().y-sc.custom_minimum_size.y)-48*dp
		sc.custom_minimum_size.y=clampf(body.get_combined_minimum_size().y,0.0,maxf(120*dp,room))
	body.minimum_size_changed.connect(fit)
	column.minimum_size_changed.connect(fit.call_deferred)
	shade.resized.connect(fit)
	fit.call_deferred()
	return [shade,body,column,dp]

# b39: Back / B on a title sub-screen goes one step back (controller_ui.back calls the "on_back" meta).
func _footer(column: VBoxContainer, dp: float, back: Callable, ok_text := "", ok := Callable()) -> Button:
	var row := HBoxContainer.new()
	row.name = "Footer"
	row.add_theme_constant_override("separation", int(10 * dp))
	column.add_child(row)
	var b := _button("Back", back)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = ceilf(48 * dp) if TOUCH.wanted() else 0.0
	row.add_child(b)
	column.get_parent().get_parent().get_parent().set_meta("on_back", back)  # Panel > Center > shade
	if ok_text != "":
		var o := _button(ok_text, ok)
		o.name = "Ok"
		o.alignment = HORIZONTAL_ALIGNMENT_CENTER
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.custom_minimum_size.y = b.custom_minimum_size.y
		row.add_child(o)
		return o
	return b

func _close_slots(shade:Control, focus := true):
	shade.name="Closing";shade.hide();shade.queue_free()
	var cont=title_ui.get_node_or_null("Menu/Continue")
	if cont:cont.disabled=not FileAccess.file_exists(main.SAVE)
	if focus:title_ui.get_node("Menu/NewGame").grab_focus()

# b39 (Bennett: screenshots and more info per slot): each row is one big button with the slot's picture (or a drawn
# dusk placeholder), its mode and difficulty, the current mission and step, the in-game day / season / time and play
# time, Rabbit Bucks and ears, and when it was last saved. Empty slots start a new game. New Game focuses the first
# empty slot.
func show_slots(for_new := false):
	if title_ui == null or title_ui.has_node("ModeChoice"):return
	var ui:=_slot_dialog("New Game" if for_new else "Game Slots", 820.0);var shade:Control=ui[0];var body:VBoxContainer=ui[1];var dp:float=ui[3]
	var panel_w:float=minf(get_viewport().get_visible_rect().size.x-32*dp,820*dp)
	var compact:=panel_w<620*dp
	var first_empty:Control=null
	var first:Control=null
	var all: Array = main.slots()
	if for_new and not all.any(func(sl): return not sl.exists):
		var full:=_label("All six slots are in use. Delete one (Game Slots) to start fresh, or pick a slot to keep playing.","")
		full.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(full)
	for slot in all:
		var id:int=slot.id;var occupied:bool=slot.exists
		var row:=HBoxContainer.new();row.name="Slot%d"%id;row.add_theme_constant_override("separation",int(8*dp));body.add_child(row)
		var choose:=_slot_button(slot,dp,compact)
		choose.pressed.connect(func():
			if occupied:main.select_slot(id)
			else:_close_slots(shade,false);show_mode_choice(id))
		row.add_child(choose)
		if first==null:first=choose
		if not occupied and first_empty==null:first_empty=choose
		if occupied:
			var del:=_button("Delete",func():_close_slots(shade,false);_confirm_delete_slot(id,slot.data))
			del.name="Delete";del.alignment=HORIZONTAL_ALIGNMENT_CENTER
			del.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			del.add_theme_font_size_override("font_size",int(16*dp))
			row.add_child(del)
	_footer(ui[2],dp,func():_close_slots(shade))
	ControllerUI.focus_screen(shade)
	var f:Control=first_empty if for_new and first_empty else first
	if f:f.grab_focus.call_deferred()

func _slot_button(slot: Dictionary, dp: float, compact: bool) -> Button:
	var SI = preload("res://ui/slot_info.gd")
	var b := Button.new()
	b.name = "Choose"
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tw := (128.0 if compact else 176.0) * dp
	var th := tw * 9.0 / 16.0
	var h := maxf(th + 16 * dp, (92.0 if compact else 134.0) * dp)  # five lines of text fit
	b.custom_minimum_size.y = h
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["margin_left", "margin_top", "margin_bottom"]: m.add_theme_constant_override(k, int(8 * dp))
	m.add_theme_constant_override("margin_right", int(12 * dp))
	b.add_child(m)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", int(14 * dp))
	m.add_child(hb)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _box(Color(INK, 0.9), Color(ACCENT, 0.55), 1, int(6 * dp), 2, 2))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(frame)
	var pic := TextureRect.new()
	pic.name = "Thumb"
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size = Vector2(tw, th)
	var path := "user://slot_%d.json" % slot.id
	var tex: Texture2D = SI.load_thumb(path) if slot.exists else null
	pic.texture = tex if tex else SI.placeholder()
	pic.set_meta("placeholder", tex == null)
	frame.add_child(pic)
	var v := VBoxContainer.new()
	v.name = "Info"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	hb.add_child(v)
	var line := func(text: String, size: int, col: Color, variation := "") -> Label:
		var l := Label.new()
		if variation != "": l.theme_type_variation = variation
		l.text = text
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.add_theme_font_size_override("font_size", int(size * dp))
		l.add_theme_color_override("font_color", col)
		v.add_child(l)
		return l
	if slot.exists:
		var d: Dictionary = SI.describe(slot)
		line.call(d.headline.to_upper(), 15, ACCENT, "SmallCaps").name = "Headline"
		var mi: Label = line.call(d.mission + (("  ·  " + d.step) if d.step != "" else ""), 19, TEXT)
		mi.name = "Mission"
		mi.add_theme_font_override("font", _face(SOURCE_SANS, {"wght": 600}))
		line.call(d.world, 15, Color(TEXT, 0.78)).name = "World"
		if not compact: line.call(d.stats, 15, Color(TEXT, 0.78)).name = "Stats"
		if d.saved != "": line.call(d.saved, 15, Color(TEXT, 0.55)).name = "Saved"
	else:
		line.call(("Slot %d" % slot.id).to_upper(), 15, ACCENT, "SmallCaps").name = "Headline"
		line.call("Empty  ·  start a new game", 19, TEXT).name = "Mission"
	return b

func _confirm_delete_slot(id:int,data:Dictionary):
	var ui:=_slot_dialog("Delete Slot %d?"%id);var shade:Control=ui[0];var body:VBoxContainer=ui[1]
	var detail:=_label("This permanently removes this %s slot, including its mission progress, rides, home and friendships. Other slots are kept. This cannot be undone."%("Free Play" if data.get("free_play",false) else "Story"),"")
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(detail)
	var back:=func():_close_slots(shade,false);show_slots()
	var del:=_footer(ui[2],ui[3],back,"Delete Slot %d"%id,func():
		if main.delete_slot(id):
			preload("res://ui/slot_info.gd").delete_thumb("user://slot_%d.json"%id)
			_close_slots(shade,false);show_slots()
		else:detail.text="The slot could not be deleted. Your other slots are unchanged. Return to the title screen and try again.")
	ControllerUI.focus_screen(shade)
	ui[2].get_node("Footer").get_child(0).grab_focus.call_deferred()  # Back is the safe default
	del.add_theme_color_override("font_color",Color(1.0,0.72,0.6))

# Story or Free play for an empty slot. Story continues to the difficulty picker, both to the Wardrobe.
func show_mode_choice(slot_id := 1):
	if not title_ui or title_ui.has_node("ModeChoice"):
		return
	var ui:=_slot_dialog("Your Greenville");var shade:Control=ui[0];var body:VBoxContainer=ui[1];var dp:float=ui[3]
	var first:Button=null
	for choice in [["Story", false, "Meet Main St Mike for your first pizza shift. Follow your mission compass, make friends, and earn new rides."],
		["Free play", true, "Every ride unlocked. Unlimited sprint and jetpack. No missions."]]:
		var free: bool = choice[1]
		var b:=_choice_button(choice[0], choice[2], dp, func():
			_close_slots(shade,false)
			if free:_new_game_wardrobe(slot_id,"free",0)
			else:show_difficulty(slot_id))
		body.add_child(b)
		if first==null:first=b
	_footer(ui[2],dp,func():_close_slots(shade,false);show_slots(true))
	ControllerUI.focus_screen(shade)
	first.grab_focus.call_deferred()

# A tall choice row: a name in the button font over a one-line description (wraps on phones).
func _choice_button(text: String, blurb: String, dp: float, f: Callable) -> Button:
	var b := Button.new()
	b.name = text.replace(" ", "")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(f)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["margin_left", "margin_right"]: m.add_theme_constant_override(k, int(18 * dp))
	for k in ["margin_top", "margin_bottom"]: m.add_theme_constant_override(k, int(8 * dp))
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(2 * dp))
	m.add_child(v)
	var t := Label.new()
	t.name = "Name"
	t.text = text
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_font_override("font", _face(SOURCE_SANS, {"wght": 620}, 1))
	t.add_theme_font_size_override("font_size", int(22 * dp))
	v.add_child(t)
	var d := Label.new()
	d.name = "Blurb"
	d.text = blurb
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", int(16 * dp))
	d.add_theme_color_override("font_color", Color(TEXT, 0.78))
	v.add_child(d)
	d.visible = blurb != ""
	# the button grows with its text: one line on a desktop, two or three on a phone
	b.custom_minimum_size.y = 76 * dp
	d.resized.connect(func(): b.custom_minimum_size.y = maxf(76 * dp, m.get_combined_minimum_size().y))
	b.focus_entered.connect(func(): t.add_theme_color_override("font_color", GOLD))
	b.focus_exited.connect(func(): t.remove_theme_color_override("font_color"))
	b.mouse_entered.connect(func(): t.add_theme_color_override("font_color", GOLD))
	b.mouse_exited.connect(func(): if not b.has_focus(): t.remove_theme_color_override("font_color"))
	return b

# b39: Easy / Medium / Hard for a new story slot (content/difficulty.gd). Easy is the default and the first focus.
const DIFF_PATH := "res://content/difficulty.gd"
const DIFF_FALLBACK := ["Easy", "Medium", "Hard"]
static func diff_name(l: int) -> String:
	var d = load(DIFF_PATH) if ResourceLoader.exists(DIFF_PATH) else null
	return d.name(l) if d else DIFF_FALLBACK[clampi(l, 0, 2)]
static func diff_blurb(l: int) -> String:
	var d = load(DIFF_PATH) if ResourceLoader.exists(DIFF_PATH) else null
	if d and d.has_method("blurb"): return d.blurb(l)
	return ""

func show_difficulty(slot_id: int):
	if not title_ui or title_ui.has_node("ModeChoice"): return
	var ui:=_slot_dialog("Choose your pace");var shade:Control=ui[0];var body:VBoxContainer=ui[1];var dp:float=ui[3]
	shade.name = "ModeChoice"
	shade.set_meta("difficulty_picker", true)
	var note:=_label("You can change this any time in Pause → Game.","")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;note.add_theme_color_override("font_color",Color(TEXT,0.7))
	var first:Button=null
	for l in 3:
		var b:=_choice_button(diff_name(l), diff_blurb(l), dp, func():
			_close_slots(shade,false)
			_new_game_wardrobe(slot_id,"story",l))
		b.name = DIFF_FALLBACK[l]
		body.add_child(b)
		if first==null:first=b
	body.add_child(note)
	_footer(ui[2],dp,func():_close_slots(shade,false);show_mode_choice(slot_id))
	ControllerUI.focus_screen(shade)
	first.grab_focus.call_deferred()

# b39: a new slot opens the Wardrobe (body type and clothes) before the game; Start game creates the slot with that
# look and difficulty and loads it (the opening scene follows). Back returns to the previous step.
var new_game := {}   # checks: {slot, mode, difficulty} while the new-game wardrobe is open
func _new_game_wardrobe(slot_id: int, mode: String, level: int):
	if wardrobe_ui and is_instance_valid(wardrobe_ui): return
	new_game = {"slot": slot_id, "mode": mode, "difficulty": level}
	wardrobe_ui = WARDROBE.new(self, get_tree().get_meta("coop_host_look",main.PLAYER.normalize({})), {"new_game": true})
	_title_chrome(false)  # keep the Greenville still behind the wardrobe; hide only the menu column
	wardrobe_ui.done.connect(func(a): start_new_game(slot_id, mode, level, a))
	wardrobe_ui.cancelled.connect(func():
		new_game = {}
		if title_ui:
			_title_chrome(true)
			if mode == "story": show_difficulty(slot_id)
			else: show_mode_choice(slot_id))
	add_child(wardrobe_ui)

func _title_chrome(on: bool):
	if title_ui == null: return
	for n in ["Menu", "SettingsPanel", "Version"]:
		var c := title_ui.get_node_or_null(n)
		if c and (on == false or n != "SettingsPanel"): c.visible = on

func start_new_game(slot_id: int, mode: String, level: int, look: Dictionary):
	if get_tree().has_meta("coop_host_look"):get_tree().remove_meta("coop_host_look")
	var a: Dictionary = main.PLAYER.normalize(look)
	var path := "user://slot_%d.json" % slot_id
	preload("res://ui/slot_info.gd").delete_thumb(path)
	var ok: bool = main.create_slot(slot_id, mode, level) if main.has_method("create_slot") else false
	if not ok and not FileAccess.file_exists(path): return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		d["appearance"] = a
		d["outfit"] = a.outfit
		if mode == "story" and level > 0: d["difficulty"] = level
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(d))
	new_game = {}
	main.select_slot(slot_id)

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

# b40 UX: the Scrapbook page over the pause screen (ui/scrapbook.gd). It is explore.page while open, so B / Esc and the
# pad focus treat it like the Journal page it replaces.
func open_scrapbook(tab := "") -> Control:
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if pause_ui == null or not (ex is Node): return null
	if ex.page and is_instance_valid(ex.page): ex.page.queue_free()
	var page: Control = preload("res://ui/scrapbook.gd").new(ex, tab)
	page.theme = pause_ui.theme if pause_ui.theme else make_theme()
	pause_ui.add_child(page)
	ex.page = page
	return page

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

# The look where it lives: this slot's save["appearance"] (+ the legacy "outfit" the crowd riders, main.gd and the Cafe
# read), the host's econ copy, the local rider (its Sync shows co-op peers). b39 (Bennett): each slot keeps its own look,
# so the global settings mirror is no longer written; it stays only as the fallback for saves older than per-slot looks.
func commit_look(a: Dictionary):
	var look: Dictionary = main.PLAYER.normalize(a)
	main.save.appearance = look
	main.save.outfit = look.outfit
	var uid: int = multiplayer.get_unique_id() if is_inside_tree() else 1
	if main.get("econ") is Dictionary and main.econ.has(uid):
		main.econ[uid].appearance = look
		main.econ[uid].outfit = look.outfit
	if not bool(main.get("party_session")) and (main.me() or FileAccess.file_exists(main.SAVE)):  # never creates a slot file from the title screen
		FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))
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
	var quality_note := _label("Saved quality is used on next launch; world detail rebuilds when the game starts.", "Small")
	quality_note.name = "QualityRestartNote"
	quality_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(quality_note)
	if OS.has_feature("mobile"):
		v.add_child(_label("World detail changes take effect next launch.", "Small"))
	v.add_child(_controller_sensitivity())
	if TOUCH.wanted(): v.add_child(_touch_sensitivity())
	var unote: String = main.ENV.ultra_note()  # pack round: Ultra needs 12 GB of RAM (env.gd ULTRA_MIN_GB)
	if main.ENV.steam_deck() and unote == "":
		var deck_note := _label("Deck Ultra uses detailed assets, FSR with Auto resolution, sky lighting and shorter shadows.", "")
		deck_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(deck_note)
	if unote != "":
		var ul := _label(unote, "")
		ul.name = "UltraNote"
		ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ul.modulate.a = 0.75
		v.add_child(ul)
	# display: borderless fullscreen (desktop; F11 anywhere) and the frame-rate pill (ui/display_prefs.gd)
	v.add_child(_label("Display"))
	v.add_child(_label("Render resolution"))
	var resolution := OptionButton.new()
	resolution.name = "RenderResolution"
	var output := get_window().size
	var choices: Array = main.ENV.resolution_options(output)
	var selected: String = main.ENV.load_render_resolution()
	for choice in choices:
		resolution.add_item(choice[1]); resolution.set_item_metadata(resolution.item_count - 1, choice[0])
		if choice[0] == selected: resolution.selected = resolution.item_count - 1
	# Resolve saved height presets (and a changed monitor aspect ratio) to the
	# actual dimensions of the current render buffer.
	if selected != "Auto" and selected != "Native":
		var scale: float = main.ENV.render_resolution_scale(selected, "High", "mobile", float(output.y), true)
		var actual := Vector2i(roundi(output.x * scale), roundi(output.y * scale))
		var exact := "%dx%d" % [actual.x, actual.y]
		if actual == output:
			resolution.selected = 0
		else:
			var index := -1
			for i in resolution.item_count:
				if resolution.get_item_metadata(i) == exact: index = i
			if index < 0:
				resolution.add_item("%d × %d" % [actual.x,actual.y]); index = resolution.item_count - 1
				resolution.set_item_metadata(index,exact)
			resolution.selected = index
	resolution.item_selected.connect(func(i):
		var choice: String = resolution.get_item_metadata(i)
		if main.env: main.env.set_render_resolution(choice)
		else: main.ENV.save_render_resolution(choice))
	v.add_child(resolution)
	# b33: one size for all text and menus (ui/ui_size.gd). "Large" is the Steam Deck default.
	v.add_child(_label("Text & menu size"))
	var ui_size := OptionButton.new()
	ui_size.name = "UiSize"
	for k in UISIZE.ORDER:
		ui_size.add_item(k + ("  · Deck default" if k == "Large" else ""))
	ui_size.selected = UISIZE.ORDER.find(UISIZE.current())
	ui_size.item_selected.connect(func(i): UISIZE.choose(get_tree().root, UISIZE.ORDER[i]))
	v.add_child(ui_size)
	if DISPLAY.desktop():
		var fs := CheckButton.new()
		fs.name = "Fullscreen"
		fs.text = "Fullscreen (F11)"
		fs.button_pressed = DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		fs.toggled.connect(func(on): DISPLAY.set_fullscreen(on))
		v.add_child(fs)
	if DISPLAY.desktop():
		var monitor := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		v.add_child(_label("Monitor: %d × %d · %d Hz" % [monitor.x, monitor.y, roundi(DisplayServer.screen_get_refresh_rate())]))
		var limit := OptionButton.new(); limit.name = "FrameLimit"
		for rate in DISPLAY.FRAME_LIMITS: limit.add_item("%d FPS" % rate)
		limit.select(DISPLAY.FRAME_LIMITS.find(DISPLAY.frame_limit()))
		limit.item_selected.connect(func(i): DISPLAY.set_frame_limit(DISPLAY.FRAME_LIMITS[i]))
		v.add_child(limit)
		var vsync := CheckButton.new(); vsync.name = "VSync"; vsync.text = "VSync"
		vsync.button_pressed = DISPLAY.vsync()
		vsync.toggled.connect(func(on): DISPLAY.set_vsync(on))
		v.add_child(vsync)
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
	var coop_cam := CheckButton.new()  # b48 LOCAL CO-OP: one framing camera instead of split screen
	coop_cam.name = "CoopSharedCamera"
	coop_cam.text = "Local co-op: shared camera (off: split screen)"
	coop_cam.button_pressed = load("res://coop/coop.gd").shared_pref()
	coop_cam.toggled.connect(func(on):
		if main and main.get("coop"): main.coop.set_shared(on)
		else: load("res://coop/coop.gd").set_shared_pref(on))
	v.add_child(coop_cam)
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
	_accessibility(v)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		v.add_child(_label("Volume"))
		var volume_hint := _label("← / → adjust volume · ↑ / ↓ choose a control")
		volume_hint.name = "VolumeHint"
		volume_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		volume_hint.add_theme_font_size_override("font_size", 15)
		volume_hint.add_theme_color_override("font_color", Color(TEXT, 0.76))
		v.add_child(volume_hint)
		var volumes: Control = audio.sliders()
		for volume in volumes.find_children("*", "Slider", true, false):
			volume.scrollable = false
		v.add_child(volumes)
	return v

# Explicit page metadata keeps these controls in Controls when labels change.
func _controller_sensitivity() -> VBoxContainer:
	var feel: Script=load("res://player/feel_prefs.gd")
	var panel:=VBoxContainer.new()
	panel.name="ControllerSensitivity"
	panel.set_meta("settings_group","Controls")
	panel.add_theme_constant_override("separation",6)
	panel.add_child(_label("Controller sensitivity","Heading"))
	var note:=_label("Applies to all local controllers. Changes are saved automatically.","Small")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)
	var separate:=CheckButton.new()
	separate.name="SeparateCamera"
	separate.text="Separate camera from movement"
	separate.tooltip_text="On: left stick moves your rider; right stick looks independently. Off: the camera turns with your rider and returns behind you."
	separate.button_pressed=feel.separate_camera()
	separate.toggled.connect(feel.set_separate_camera)
	panel.add_child(separate)
	var camera_note:=_label("On by default: move with the left stick and look with the right stick. Turn off to unite the camera with movement.","Small")
	camera_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(camera_note)
	for spec in [
		{"name":"LeftStickSensitivity","title":"Steering sensitivity (left stick)","min":feel.TURN_SENS_MIN,"max":feel.TURN_SENS_MAX,"value":feel.turn_sensitivity(),"default":feel.TURN_SENS_DEFAULT,"write":feel.set_turn_sensitivity,"help":"Lower for gentler turns and a calmer following camera."},
		{"name":"CameraSensitivity","title":"Camera look sensitivity (right stick / mouse)","min":feel.CAM_SENS_MIN,"max":feel.CAM_SENS_MAX,"value":feel.camera_sensitivity(),"default":feel.CAM_SENS_DEFAULT,"write":feel.set_camera_sensitivity,"help":"Lower for slower right-stick camera movement and right-drag mouse look."}
	]:
		panel.add_child(_label(spec.title))
		var slider:=HSlider.new()
		slider.name=spec.name
		slider.min_value=spec.min;slider.max_value=spec.max;slider.step=.05
		slider.scrollable=false;slider.custom_minimum_size.x=280
		slider.value=spec.value;slider.tooltip_text=spec.help
		var value_label:=_label("%d%% · %s"%[roundi(slider.value*100),spec.help],"Small")
		value_label.name=spec.name+"Value";value_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		slider.value_changed.connect(func(value):
			spec.write.call(value)
			value_label.text="%d%% · %s"%[roundi(value*100),spec.help])
		panel.add_child(slider);panel.add_child(value_label)
		var reset:=_button("Reset steering sensitivity" if spec.name=="LeftStickSensitivity" else "Reset camera sensitivity",func():slider.value=spec.default)
		reset.name=spec.name+"Reset";panel.add_child(reset)
	return panel

func _touch_sensitivity() -> VBoxContainer:
	var panel:=VBoxContainer.new();panel.name="TouchSensitivity"
	panel.set_meta("settings_group","Controls")
	panel.add_child(_label("Touch look sensitivity"))
	var slider:=HSlider.new();slider.name="TouchLookSensitivity"
	slider.min_value=.25;slider.max_value=2.0;slider.step=.05
	slider.scrollable=false;slider.custom_minimum_size.x=280
	slider.value=TOUCH.look_sensitivity()
	slider.value_changed.connect(func(value):TOUCH.set_look_sensitivity(value))
	panel.add_child(slider)
	panel.add_child(_button("Reset touch sensitivity",func():slider.value=TOUCH.LOOK_DEFAULT))
	return panel

# b40 UX: Settings -> Controls -> Accessibility. Sprint hold / toggle and Reduce motion are FEEL's (player/feel_prefs.gd,
# live); colour-blind-safe lane colours and caption size are ui/a11y_prefs.gd; the rebind list opens in the pause menu.
func _accessibility(v: VBoxContainer):
	v.add_child(_label("Accessibility"))
	var FEEL = load("res://player/feel_prefs.gd") if ResourceLoader.exists("res://player/feel_prefs.gd") else null
	var add_toggle := func(nm: String, text: String, on: bool, f: Callable):
		var t := CheckButton.new()
		t.name = nm
		t.text = text
		t.button_pressed = on
		t.toggled.connect(f)
		v.add_child(t)
	if FEEL:
		add_toggle.call("FirstPerson", "First-person camera", FEEL.first_person(), func(on): FEEL.set_first_person(on))
		add_toggle.call("SprintToggle", "Sprint: press to toggle (off: hold)", FEEL.sprint_toggle(), func(on): FEEL.set_sprint_toggle(on))
		add_toggle.call("ReduceMotion", "Reduce motion (no camera roll, speed lines or FOV kick)", FEEL.reduce_motion(), func(on): FEEL.set_reduce_motion(on))
	add_toggle.call("ColorBlind", "Color-blind-safe lane colors", A11Y.colorblind(), func(on): A11Y.set_colorblind(on))
	v.add_child(_label("Caption size"))
	var cap := OptionButton.new()
	cap.name = "CaptionSize"
	for k in A11Y.CAPTION_ORDER: cap.add_item(k)
	cap.selected = A11Y.CAPTION_ORDER.find(A11Y.caption_size())
	cap.item_selected.connect(func(i): A11Y.set_caption_size(A11Y.CAPTION_ORDER[i]))
	v.add_child(cap)
	if pause_ui:
		var rb := _button("Rebind keys and buttons", open_rebind)
		rb.name = "Rebind"
		v.add_child(rb)

func open_rebind() -> Control:
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if pause_ui == null: return null
	if ex is Node and ex.page and is_instance_valid(ex.page): ex.page.queue_free()
	var page: Control = preload("res://ui/rebind_panel.gd").new(ex if ex is Node else null)
	page.theme = pause_ui.theme if pause_ui.theme else make_theme()
	pause_ui.add_child(page)
	if ex is Node: ex.page = page
	return page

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

var _pausing := false
func open_pause():
	if _pausing or pause_ui: return
	# A retry streams collision while its fade covers the world. Pausing the
	# stream here leaves an always-running fade over a paused world and menu.
	if main.content and main.content.get("_mission_resetting") == true: return
	get_tree().paused = true
	var SI = preload("res://ui/slot_info.gd")
	if SI.can_capture(main):  # b39: the slot's picture, drawn for one frame without any 2D layer (HUD, cards, prompts)
		_pausing = true
		var hidden: Array = SI.hide_2d(get_tree())
		await RenderingServer.frame_post_draw
		SI.capture(main)
		SI.show_2d(get_tree(), hidden)
		_pausing = false
		if not get_tree().paused or pause_ui: return  # resumed / reopened during that frame
	else:
		SI.write_meta(main)
	_open_pause_touch()

# An in-tree confirm panel, not a ConfirmationDialog: Godot's embedded dialog windows never see the pad's
# D-pad or B, so "Save and return" was unreachable on a Steam Deck. ControllerUI treats "Confirm" as a screen.
func confirm_title():
	var detail := "Leave this Party session?" if bool(main.get("party_session")) else "Your progress will be saved in this game slot."
	var action := "Return to title" if bool(main.get("party_session")) else "Save and return"
	confirm(pause_ui, "Return to title?", detail, action, "Keep playing", func(): close_pause(); main.to_title())

func confirm(host: Control, title: String, text: String, ok_text: String, cancel_text: String, on_ok: Callable) -> Control:
	if host == null: return null
	var old := host.get_node_or_null("Confirm")
	if old: old.free()
	var shade := Control.new()
	shade.name = "Confirm"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.process_mode = Node.PROCESS_MODE_ALWAYS
	var veil := ColorRect.new()
	veil.color = Color(INK, 0.6)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 440
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(_label(title, "Heading"))
	col.add_child(_rule(240))
	var body := _label(text, "")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var close := func():
		if is_instance_valid(shade):
			shade.name = "Closing"
			shade.queue_free()
		var resume: Control = host.find_child("Resume", true, false) if is_instance_valid(host) else null
		if resume: resume.grab_focus()
	var cancel := _button(cancel_text, close)
	cancel.name = "Cancel"
	var ok := _button(ok_text, func():
		close.call()
		on_ok.call())
	ok.name = "Ok"
	for b in [cancel, ok]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	host.add_child(shade)
	cancel.grab_focus()
	return shade

# --- pause, phone layout ---------------------------------------------------------------------------
# Full-screen panel inside the safe area: a fixed header (Resume + tab chips that wrap in portrait) over ONE drag-scrolling
# page (ui/touch_scroll.gd: inertia, no scrollbar, a drag never presses a button). Every control is >= 48 dp tall and the
# fonts follow dp, so it reads on a 6 inch phone in portrait and landscape. Settings are split across tabs instead of one
# long list: Game, World (time, season, weather), Display, Sound, Controls.
const TOUCH_TABS := ["Game", "World", "Display", "Sound", "Controls"]
const TAB_ICONS := {"Game": "gamepad", "World": "sun", "Display": "monitor", "Sound": "sound", "Controls": "keyboard"}
const SETTING_GROUP := {"ACCESSIBILITY": "Controls", "CAPTION SIZE": "Controls", "TIME OF DAY": "World", "SEASON": "World", "EVENTS": "World", "WEATHER": "World", "QUALITY": "Display",
	"RENDER RESOLUTION": "Display", "DISPLAY": "Display", "PLAY": "Game", "TOUCH LOOK SENSITIVITY": "Controls", "CAMERA SENSITIVITY": "Controls", "VOLUME": "Sound"}

func touch_theme(dp: float) -> Theme:
	var th := make_theme()
	var body := int(round(15.0 * dp))
	th.default_font_size = body
	for ty in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		th.set_font_size("font_size", ty, int(round(17.0 * dp)))
	th.set_font_size("font_size", "ChipButton", int(round(16.0 * dp)))
	th.set_font_size("font_size", "Label", body)
	th.set_font_size("font_size", "SmallCaps", int(round(maxf(15.0, 13.0 * dp))))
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
		if c is Label and not c.has_meta("nowrap"):
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_touch_sized(c, min_h)

func _open_pause_touch() -> void:
	var competition: Node=main.get_node_or_null("Party")
	var competing: bool=bool(main.get("party_session")) or (competition!=null and competition.engaged())
	var vp := get_viewport()
	var dp: float = TOUCH_SCROLL.dp(vp) if TOUCH.wanted() else 1.0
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
	head.set_meta("pad_tabs", true)  # LB / RB switch the Game / World / Display / ... tabs on a pad
	head.columns = 6 if vp.get_visible_rect().size.x > vp.get_visible_rect().size.y else 3
	var resize_head := func(): head.columns = 6 if vp.get_visible_rect().size.x > vp.get_visible_rect().size.y else 3
	vp.size_changed.connect(resize_head)
	head.tree_exiting.connect(func(): vp.size_changed.disconnect(resize_head))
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
	# b93: weather.gd drops its forecast line into the first VBox it finds (this outer column), where it floated between
	# the tabs and every page; it belongs on the Game page under the "Paused" heading and rule.
	layout.child_entered_tree.connect(func(n):
		if n.name == "WeatherLine" and n is Label:
			(func():
				var game_page: Node = layout.find_child("GamePage", true, false)
				if is_instance_valid(n) and game_page and n.get_parent() == layout:
					n.reparent(game_page, false)
					game_page.move_child(n, mini(2, game_page.get_child_count() - 1))
					n.add_theme_color_override("font_color", Color(TEXT, 0.78))).call_deferred())
	var sc: ScrollContainer = TOUCH_SCROLL.new()
	sc.follow_focus = true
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
	if not competing:
		var shop_shortcut := _button("Reedy Rides · Shop", func(): close_pause(); open_store())
		shop_shortcut.name = "ReedyRidesButton"
		shop_shortcut.custom_minimum_size.y = min_h
		v.add_child(shop_shortcut)
		var mission := _label(main.content.mission_text() if main.content else "Explore Greenville", "")
		mission.name = "CurrentMission"
		mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(mission)
	# b37: the Game tab is grouped into labelled sections (Story, Explore, Rides & style, Game), each button with a small
	# vector icon (ui/icons.gd) and a grid that wraps to the width: 4 columns on a Deck / desktop, 2 on a tablet, 1 on a phone.
	var icon_px := int(round(24.0 * dp))
	var wdp: float = vp.get_visible_rect().size.x / dp  # width in dp, so a phone in portrait is 1 column however many pixels it has
	var cols := 4 if wdp >= 1000 else 3 if wdp >= 800 else 2 if wdp >= 500 else 1
	var section := func(title: String, icon: String) -> GridContainer:
		var head_row := HBoxContainer.new()
		head_row.add_theme_constant_override("separation", int(8.0 * dp))
		var ic := TextureRect.new()
		ic.texture = ICONS.texture(icon, icon_px, ACCENT, TEXT)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		head_row.add_child(ic)
		var tl := _label(title)
		tl.add_theme_color_override("font_color", ACCENT)
		tl.set_meta("nowrap", true)
		head_row.add_child(tl)
		var line := _rule(2000)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.custom_minimum_size.x = 0
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(line)
		head_row.name = title.replace(" ", "") + "Section"
		v.add_child(head_row)
		var g := GridContainer.new()
		g.columns = cols
		g.add_theme_constant_override("h_separation", int(10.0 * dp))
		g.add_theme_constant_override("v_separation", int(6.0 * dp))
		v.add_child(g)
		g.child_entered_tree.connect(func(n): if n is Control: n.size_flags_horizontal = Control.SIZE_EXPAND_FILL)
		return g
	var ibutton := func(g: GridContainer, text: String, icon: String, f: Callable, tip := "") -> Button:
		var b := _button(text, f)
		b.icon = ICONS.texture(icon, icon_px, ACCENT, TEXT)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", icon_px)
		b.add_theme_constant_override("h_separation", int(10.0 * dp))
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if tip != "": b.tooltip_text = tip
		g.add_child(b)
		return b
	if not competing:
		var story: GridContainer = section.call("Story & missions", "mission")
		ibutton.call(story, "Mission help", "mission", func(): close_pause(); main.world_missions.open_help(), "Current mission · Help")
		# b40 UX: "Show mission card" left the pause menu: J / D-pad up re-peeks the card in play (mission_guide.on_quest_log)
		var map_b: Button = ibutton.call(story, "Mission map", "map", func(): close_pause(); main.map.visible = true)
		if main.has_method("map_block_reason") and main.map_block_reason() != "":  # b36: greyed while a story beat blocks the map
			map_b.disabled = true
			map_b.tooltip_text = main.map_block_reason()
		ibutton.call(story, "World Missions", "world", func(): close_pause(); main.world_missions.open_board())
		# b40 UX: one Scrapbook (Journal, Postcards, Photo requests, Info cards, Collection) instead of four buttons
		var explore_g: GridContainer = section.call("Explore & collect", "journal")
		var ix := get_node_or_null("/root/Interact")
		var ex = ix.get("explore") if ix else null
		if ex is Node and ex.has_method("open_page"):
			var sb_b: Button = ibutton.call(explore_g, "Scrapbook", "journal", func(): open_scrapbook(), "Journal · Postcards · Photo requests · Info cards · Collection")
			sb_b.name = "ScrapbookButton"
			v.child_entered_tree.connect(func(n): if n.name == "ExploreLinks": n.queue_free())
		else:
			ibutton.call(explore_g, "Collection", "collection", func(): close_pause(); main.lifestyle.open_collection(), "Gear, perks & keepsakes")
		var style_g: GridContainer = section.call("Rides, style & actions", "bike")
		# b35 (Bennett): opens the Reedy Rides store where you stand; no trip to the shop (map fast travel is unchanged)
		ibutton.call(style_g, "Wardrobe", "shirt", open_wardrobe)
		ibutton.call(style_g, "Actions", "actions", func(): close_pause(); main.lifestyle.open_actions())
	else:
		var match_g: GridContainer=section.call("Party Mode", "gamepad")
		var lobby_button: Button=ibutton.call(match_g,"Party lobby","gamepad",func():close_pause();competition.open_menu())
		lobby_button.name="PartyLobby"
	var game_g: GridContainer = section.call("Game", "gamepad")
	# b51: one Friends page (players on this screen, invite online friends, leave) instead of Add player / Leave co-op
	var fr_b: Button = ibutton.call(game_g, "Friends", "gamepad", open_friends, "Co-op · Party Mode · Invite friends")
	fr_b.name = "Friends"
	var camera_party := main.get_node_or_null("Party")
	if camera_party and camera_party.engaged():
		var camera_row := VBoxContainer.new()
		camera_row.name = "PartyCameraRow"
		camera_row.add_child(_label("Party camera", ""))
		var camera_choice := OptionButton.new()
		camera_choice.name = "PartyCamera"
		camera_choice.tooltip_text = "Frames human players only. Solo follows you closely. Widely separated humans use split screen so riders stay readable."
		camera_choice.add_item("Single shared view")
		camera_choice.add_item("Split screen")
		if camera_party.state.get("kind","")=="greenville_race":
			camera_choice.set_item_disabled(0,true)
			camera_choice.tooltip_text="City racing uses a separate follow view for each rider."
		camera_choice.selected = 1 if camera_party.camera_view() == "split" else 0
		camera_choice.custom_minimum_size.y = min_h
		camera_choice.item_selected.connect(func(index): camera_party.set_camera_view("split" if index == 1 else "shared"))
		camera_row.add_child(camera_choice)
		v.add_child(camera_row)

	ibutton.call(game_g, "Get unstuck", "unstuck", func():
		close_pause()
		if main and main.has_method("recover_stuck"):
			main.recover_stuck())
	var tools_b: Button = ibutton.call(game_g, "Game tools", "gamepad", func(): main.get_node("GameTools").open())
	tools_b.name="GameToolsButton"
	ibutton.call(game_g, "Game updates", "updates", open_updates)
	ibutton.call(game_g, "Quit to title", "quit", confirm_title)
	if not main.free_play(): v.add_child(_difficulty_row(dp, min_h))  # b39: Easy / Medium / Hard, any time
	# settings, dealt onto the tabs by their section labels
	var all := _settings(true)
	var group := "World"
	for c in all.get_children():
		if c is Label:
			group = SETTING_GROUP.get(String(c.text).to_upper(), group)
		elif c.name == "UltraNote":
			group = "Display"
		var destination:=str(c.get_meta("settings_group",group))
		all.remove_child(c)
		pages[destination].add_child(c)
	all.free()
	var ctl := _label(_party_controls_text(competition) if competing else controls_text().replace("     ", "\n"), "")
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
		t.icon = ICONS.texture(TAB_ICONS[k], int(round(20.0 * dp)), ACCENT, TEXT)
		t.add_theme_constant_override("h_separation", int(6.0 * dp))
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
	resume.grab_focus()
	main.save_time()

func _party_controls_text(competition: Node) -> String:
	var prompts=preload("res://ui/input_prompts.gd")
	var text: String="Move: "+prompts.key("move")
	text+="\n%s: jump / hop\n%s: pause" % [prompts.key("jump"),prompts.key("pause")]
	var kind: String=str(competition.state.get("kind","")) if competition else ""
	# Per-kind lines come from the game's descriptor (party/kinds/<kind>.gd): the same hint words the HUD and the touch
	# buttons use (the module's live hints when it has them, e.g. Duck Derby's toss / race), then its "help" paragraph.
	var kinds: Script=load("res://party/game_kinds.gd")
	if kinds.has(kind):
		var copy: Dictionary=kinds.of(kind)
		var hints: Array=copy.hud
		var module: Variant=competition._game_module() if competition.has_method("_game_module") else null
		if module and module.has_method("hud_entries"):hints=module.hud_entries(main.me() if main and main.has_method("me") else null)
		for entry in hints:
			var label: String=str(entry[1]).replace("●","").replace("○","").strip_edges()
			text+="\n%s: %s" % [prompts.key(str(entry[0])),label]
		var help: String=str(copy.help) if str(copy.help)!="" else str(copy.stage_goal)
		if help!="":text+="\n"+help
	return text+"\n\nMenus: D-pad / left stick, A select, B back. Start joins another controller."

# b39: three chips (Easy / Medium / Hard) and the chosen level's one-line description; applies at once and saves.
func _difficulty_row(dp: float, min_h: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Difficulty"
	box.add_theme_constant_override("separation", int(6.0 * dp))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(8.0 * dp))
	var tl := _label("Difficulty")
	tl.set_meta("nowrap", true)
	head.add_child(tl)
	var line := _rule(2000)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.custom_minimum_size.x = 0
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(line)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.name = "Levels"
	row.add_theme_constant_override("separation", int(8.0 * dp))
	box.add_child(row)
	var blurb := _label("", "")
	blurb.name = "Blurb"
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.add_theme_color_override("font_color", Color(TEXT, 0.78))
	var D = load(DIFF_PATH) if ResourceLoader.exists(DIFF_PATH) else null
	var cur: int = D.level(main) if D else int(main.save.get("difficulty", 0))
	var group := ButtonGroup.new()
	for l in 3:
		var b := Button.new()
		b.name = DIFF_FALLBACK[l]
		b.text = diff_name(l)
		b.theme_type_variation = "ChipButton"
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = min_h if TOUCH.wanted() else 0.0
		b.set_pressed_no_signal(l == cur)
		b.pressed.connect(func():
			if D: D.set_level(main, l)
			else: main.save["difficulty"] = l
			blurb.text = diff_blurb(l))
		row.add_child(b)
	blurb.text = diff_blurb(cur)
	blurb.visible = blurb.text != ""
	box.add_child(blurb)
	var note := _label("Changes apply to your next objective; a mission pays at the lowest level you played it on.", "")
	note.name = "Note"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 15)
	note.add_theme_color_override("font_color", Color(TEXT, 0.6))
	box.add_child(note)
	return box

func close_pause():
	if pause_ui:
		pause_ui.queue_free()
		pause_ui = null
	get_tree().paused = false
	main.save_time()

# b35: the pause menu's "Visit Reedy Rides" opens the store panel in place (no teleport). Not mid mini-game / arena.
func open_store():
	if main == null or main.lifestyle == null or main.me() == null: return
	var busy: bool = main.has_method("busy") and main.busy(multiplayer.get_unique_id()) and not main.free_play()
	if busy or (main.world_missions and main.world_missions.arena and main.world_missions.arena.active()):
		main.msg = "Finish or leave the mini-game before visiting Reedy Rides."
		return
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and ex.get("photo") and ex.photo.has_method("exit"): ex.photo.exit(true)
	main.lifestyle.shop()

# --- loading---------------------------------------------------------------------------------------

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
const STILLS := ["b40_falls", "b40_unity", "b40_liberty", "b40_main"]  # b40 HERO: re-rendered from the b40 world (b40_main: POLISH2, Main St at dusk)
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
var _still_i := -1
var _still_textures := {}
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
	var still := "res://ui/loading/b40_unity.png"
	if ResourceLoader.exists(still):
		var tr := TextureRect.new()
		tr.name = "LoadingStill"
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		tr.texture = load(still)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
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

# b47: present the loading screen (and the opening's backdrop + card over it) now, not on the next node_added: main.begin
# calls this once both are set up, before the work that follows blocks the main thread.
func present_loading():
	_loading_tick(false, true)
	_loading_tick(false, true)  # twice: on the M1 the first frame after the New Game scene reload still read back the title

# Elapsed-time animation of the loading screen: fact cross-fade, ellipsis; presents a frame when drawing.
func _loading_tick(first: bool, force := false):
	if _load == null or not is_instance_valid(_load) or not _load.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if not first and not force and now - _load_last < maxi(33, _draw_ms):  # at most every 33 ms, and never more than half the time drawing
		return
	_load_last = now
	var t := (now - _load_t0) / 1000.0
	var status: Label = _load.get_node_or_null("Status/Text")
	if status and main: status.text = main.loading_stage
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
		# World construction is only the first part of startup; leave room for
		# local collision, scenery and graphics preparation.
		load_frac = maxf(load_frac, 0.7 * float(w.load_progress))
	if _bar and is_instance_valid(_bar):
		_bar.size = Vector2(BAR_W * load_frac, 2)
	for k in _dots.size():  # a slow wave across the three dots
		_dots[k].modulate.a = 0.25 + 0.75 * clampf(sin(t * 3.2 - k * 0.9) * 0.5 + 0.5, 0.0, 1.0)
	# present a frame ourselves only in the first 0.5 s (the fullscreen resize clears the back buffer) or while the main
	# loop is blocked (the world build: no process frame for 150 ms); a live loop draws its own frames
	var blocked := now - _loop_ms > 150 or now - _load_t0 < 500
	if DisplayServer.get_name() != "headless" and not first and (blocked or force):
		RenderingServer.force_draw(true)
		load_draws += 1
		_draw_ms = Time.get_ticks_msec() - now
		_load_last = Time.get_ticks_msec()

func _process(dt):
	if is_instance_valid(title_ui):
		var settings_button := title_ui.get_node_or_null("Menu/Settings")
		if settings_button:
			settings_button.text = "Settings · Update ready" if _updater() and _updater().ready_to_restart else "Settings · Update available" if _updater() and not _updater().manifest.is_empty() else "Settings"
	t += dt
	var still_index := int(t/12.0)%STILLS.size()
	if still_index != _still_i:
		_still_i = still_index
		var path: String = "res://ui/loading/%s.png" % STILLS[still_index]
		if not _still_textures.has(path): _still_textures[path] = load(path)
		for ui in [title_ui,_load]:
			if not is_instance_valid(ui): continue
			var image: TextureRect = ui.get_node_or_null("TitleBackground") if ui == title_ui else ui.get_node_or_null("LoadingStill")
			if image: image.texture = _still_textures[path]
	if title_cam:  # slow drift around the vista pose: +-2.5 deg yaw, a little sway
		title_cam.global_transform = cam_base.rotated_local(Vector3.UP, sin(t * 0.05) * 0.045).translated_local(Vector3(sin(t * 0.031) * 0.4, sin(t * 0.043) * 0.08, 0))
	if slider and main.env and not slider.has_focus():
		slider.set_value_no_signal(main.env.hour)

var _travel_cover: ColorRect
func travel_cover(on: bool):
	if _travel_cover == null:
		_travel_cover = ColorRect.new()
		_travel_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_travel_cover.color = Color(INK, 0.0)
		_travel_cover.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_travel_cover)
		var text := Label.new()
		text.text = "Traveling…"
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_travel_cover.add_child(text)
	_travel_cover.visible = true
	var fade := create_tween()
	fade.tween_property(_travel_cover, "color:a", 1.0 if on else 0.0, .25)
	fade.parallel().tween_property(_travel_cover.get_child(0), "modulate:a", 1.0 if on else 0.0, .25)
	await fade.finished
	if not on: _travel_cover.visible = false

# --- b51 Pause > Friends ------------------------------------------------------------------------------------
# Everyone in this game: player 1, players on this screen (each with Remove), online friends by name. Add a player on
# this screen (or any extra controller presses A during play), Invite online friends (opens a room for this game and
# shows its code big), Stop inviting, Leave (an online guest), and the split screen / shared camera choice. Local
# players and online friends don't mix: online play has one player per device (coop.gd ends local co-op when online).
var friends_ui: Control
var _friends_sig := ""
var _inviting := false
var _invite_error := ""

func open_friends() -> Control:
	if pause_ui == null: return null
	close_friends(false)
	var shade := Control.new()
	shade.name = "FriendsPage"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.process_mode = Node.PROCESS_MODE_ALWAYS
	shade.set_meta("on_back", close_friends)
	var veil := ColorRect.new()
	veil.color = Color(INK, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	var vis := get_viewport().get_visible_rect().size
	panel.custom_minimum_size.x = minf(vis.x - 32.0, 620.0)
	center.add_child(panel)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	panel.add_child(sc)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	sc.add_child(col)
	var fit := func():
		if not is_instance_valid(sc): return
		var view := get_viewport().get_visible_rect().size
		panel.custom_minimum_size.x = maxf(0.0, minf(view.x - 32.0, 620.0))
		var style := panel.get_theme_stylebox("panel")
		sc.custom_minimum_size.y = maxf(0.0, minf(col.get_combined_minimum_size().y, view.y - 32.0 - style.get_minimum_size().y))
		var seats: GridContainer = col.get_node_or_null("Seats")
		if seats: seats.columns = 3 if panel.custom_minimum_size.x < 480.0 else 6
		var focused := get_viewport().gui_get_focus_owner()
		if focused and sc.is_ancestor_of(focused): sc.ensure_control_visible.call_deferred(focused)
	col.minimum_size_changed.connect(fit)
	shade.resized.connect(fit)
	var tick := Timer.new()
	tick.wait_time = 0.5
	tick.autostart = true
	tick.process_callback = Timer.TIMER_PROCESS_IDLE
	tick.timeout.connect(func(): if _friends_signature() != _friends_sig: refresh_friends())
	shade.add_child(tick)
	pause_ui.add_child(shade)
	friends_ui = shade
	refresh_friends()
	return shade

func close_friends(focus := true):
	if is_instance_valid(friends_ui):
		var p := friends_ui.get_parent()
		if p: p.remove_child(friends_ui)
		friends_ui.queue_free()
	friends_ui = null
	if focus and pause_ui:
		var b: Control = pause_ui.find_child("Friends", true, false)
		if b and b.is_visible_in_tree(): b.grab_focus.call_deferred()

func _net() -> Node:
	return get_node_or_null("/root/Net")

func _friends_signature() -> String:
	var net := _net()
	var coop: Node = main.coop if main else null
	var parts := [str(net.online()) if net else "-", net.room if net else "", net.code if net else "", str(net.names) if net else "{}", str(_inviting),
		str(main.players.get_child_count()) if main and main.players else "0"]
	if coop: parts.append(str(coop.members.map(func(m): return [m.index, m.slot])) + str(coop._choosers.size()))
	return "|".join(parts)

# Rebuilt from its own buttons' pressed signals: old rows are detached and queue_free'd (never free() mid-signal).
func refresh_friends():
	if not is_instance_valid(friends_ui): return
	_friends_sig = _friends_signature()
	var col: VBoxContainer = friends_ui.get_node("Center/Panel/Scroll/Column") if friends_ui.has_node("Center/Panel/Scroll/Column") else friends_ui.find_child("Column", true, false)
	if col == null: return
	var had: Control = get_viewport().gui_get_focus_owner()
	var focus_name := String(had.name) if had and friends_ui.is_ancestor_of(had) else ""
	for c in col.get_children():
		col.remove_child(c)
		c.queue_free()
	var net := _net()
	var coop: Node = main.local_coop() if main and main.has_method("local_coop") else null
	var online: bool = net != null and net.online()
	var host_side: bool = online and multiplayer.is_server()
	col.add_child(_label("Friends", "Heading"))
	col.add_child(_rule(240))
	var compete := _button("Party Mode", func():
		close_friends(false)
		main.competitive_party().open_menu(pause_ui))
	compete.name = "Competitive"
	compete.disabled = _inviting
	col.add_child(compete)
	var play_hint := _label("Party Games: five events with Blue and Gold teams, closing on a double-points Duck Derby. Greenville Cup: three city races with your chosen wheels, pickups and hops. Practice: play one event, including Foam Tag, Bounce Bump and Downtown Chase. Seasons change automatically.", "")
	play_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_hint.add_theme_font_size_override("font_size", 16)
	col.add_child(play_hint)
	# the party
	var colors: Array = coop.COLORS if coop else [ACCENT, ACCENT, ACCENT, ACCENT]
	var row_of := func(text: String, color: Color) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.color = color
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var l := Label.new()
		l.text = text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(l)
		col.add_child(row)
		return row
	row_of.call("Player 1 · You" if not online else "%s · You" % (net.my_name if net else "You"), colors[0])
	if online:
		for id in net.names:
			if int(id) == multiplayer.get_unique_id(): continue
			row_of.call("%s%s" % [net.names[id], " · invited you" if int(id) == 1 else ""], Color("#5FB3E0"))
	elif coop:
		for m in coop.members:
			var r: HBoxContainer = row_of.call("Player %d · %s" % [m.index, "Guest" if m.slot == 0 else "Game slot %d" % m.slot], colors[m.index - 1])
			var idx: int = m.index
			var rm := _button("Remove", func():
				coop.leave.call_deferred(idx)
				refresh_friends.call_deferred())
			rm.name = "Remove%d" % idx
			r.add_child(rm)
	var note := func(text: String, name := "") -> Label:
		var l := _label(text, "")
		if name != "": l.name = name
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", Color(TEXT, 0.75))
		col.add_child(l)
		return l
	var story_coop:=main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.shared():
		note.call(story_coop.shared_text(), "SharedStoryObjective")
		var regroup:=_button("Regroup with the host", func():
			story_coop.request_regroup()
			refresh_friends.call_deferred())
		regroup.name="StoryRegroup"
		col.add_child(regroup)
	var first: Control = null
	if not online and coop:
		var seats := GridContainer.new()
		seats.name = "Seats"
		seats.columns = 3 if get_viewport().get_visible_rect().size.x < 512.0 else 6
		seats.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		seats.add_theme_constant_override("h_separation", 6)
		var row: GridContainer = coop.pad_row()
		for glyph in row.get_children():
			row.remove_child(glyph)
			seats.add_child(glyph)
		row.free()
		col.add_child(seats)
	if not online:
		var add := _button("Add a local player", func():
			close_friends(false)
			main.local_coop().open_join(pause_ui))
		add.name = "AddPlayer"
		var why: String = coop.why_not() if coop else ""
		add.disabled = why != "" or _inviting
		col.add_child(add)
		note.call("Opening your room. Wait for the code before inviting friends." if _inviting else (why if why != "" else "Or press Start on any extra controller while riding. Up to twelve players."))
		var recover:=_button("Regroup local players",func():main.local_coop().regroup_local_players())
		recover.name="RegroupLocalPlayers"
		var competition: Node=main.get_node_or_null("Party")
		recover.disabled=not coop or not coop.active() or (competition!=null and competition.engaged())
		col.add_child(recover)
		first = add if not add.disabled else null
		var cam := CheckButton.new()
		cam.name = "SharedCamera"
		cam.text = "Shared camera"
		var camera_party := main.get_node_or_null("Party")
		var party_views: bool = camera_party != null and camera_party.engaged()
		cam.button_pressed = camera_party.camera_view() == "shared" if party_views else (coop.shared if coop else false)
		cam.toggled.connect(func(on):
			if party_views: camera_party.set_camera_view("shared" if on else "split")
			elif coop: coop.set_shared(on))
		col.add_child(cam)
		var stack := CheckButton.new()
		stack.name = "Stacked"
		stack.text = "Split top and bottom"
		stack.button_pressed = coop.stacked_pref() if coop else false
		stack.toggled.connect(func(on): if coop: coop.set_stacked_pref(on))
		col.add_child(stack)
		note.call("Turn off Shared camera for split screen. Turn off Split top and bottom for side-by-side views. Party camera choices apply to every game. A solo human always has a close follow view.")
		var sizes := VBoxContainer.new()
		sizes.name = "HudSize"
		sizes.add_theme_constant_override("separation", 6)
		var cap := _label("Co-op HUD size", "")
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sizes.add_child(cap)
		var size_buttons := HBoxContainer.new()
		size_buttons.add_theme_constant_override("separation", 6)
		sizes.add_child(size_buttons)
		for sz in ["Small", "Medium", "Normal"]:
			var b := Button.new()
			b.name = "Hud" + sz
			b.text = sz
			b.theme_type_variation = "ChipButton"
			b.toggle_mode = true
			b.button_pressed = coop != null and coop.hud_size() == sz
			b.pressed.connect(func():
				if coop: coop.set_hud_size(sz)
				refresh_friends.call_deferred())
			size_buttons.add_child(b)
		col.add_child(sizes)
		col.add_child(_rule(240))
		var inv := _button("Opening a room..." if _inviting else "Invite online friends", invite_online)
		inv.name = "Invite"
		inv.disabled = _inviting or (coop != null and coop.active())
		col.add_child(inv)
		if coop and coop.active():
			note.call("Remove the players on this screen first: online play has one player per device.")
		elif _invite_error != "" and not _inviting:
			note.call(_invite_error, "InviteStatus")
		var lan := _button("Invite on local network", invite_lan)
		lan.name = "InviteLan"
		lan.disabled = _inviting or (coop != null and coop.active())
		lan.add_theme_font_size_override("font_size", 16)
		col.add_child(lan)
		note.call("Local network invitations work on the same Wi-Fi.")
		if first == null and not inv.disabled: first = inv
	elif host_side:
		var cap := _label("Room code" if net.room != "" else "Network code", "SmallCaps")
		col.add_child(cap)
		var code := Label.new()
		code.name = "RoomCode"
		code.text = net.room if net.room != "" else net.code
		code.add_theme_font_size_override("font_size", 56)
		code.add_theme_color_override("font_color", GOLD)
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(code)
		var copied := _label("", "")
		copied.name = "CopyStatus"
		copied.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var copy := _button("Copy code", func():
			DisplayServer.clipboard_set(code.text)
			copied.text = "Code copied. Send it to your friend.")
		copy.name = "CopyCode"
		col.add_child(copy)
		col.add_child(copied)
		note.call("Friends: Play with Friends > Join a friend online > enter this code." if net.room != "" else "Friends on the same Wi-Fi: Play with Friends > Join a friend online > Join on local network > enter this code.", "HowToJoin")
		note.call("%d of %d riders" % [main.players.get_child_count(), net.MAX_PLAYERS])
		var stop := _button("Stop inviting", stop_inviting)
		stop.name = "StopInviting"
		col.add_child(stop)
		first = stop
	else:
		note.call("You're riding in your friend's game%s." % ((" (room %s)" % net.room) if net.room != "" else ""))
		var leave := _button("Leave", func():
			confirm(pause_ui, "Leave your friend's game?", "You will return to the title. Your progress is saved.", "Leave", "Keep playing", func():
				close_friends(false)
				close_pause()
				main.to_title()))
		leave.name = "LeaveCoop"
		col.add_child(leave)
		first = leave
	var back := _button("Back", close_friends)
	back.name = "Back"
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(back)
	ControllerUI.focus_screen.call_deferred(friends_ui)
	var again: Control = col.find_child(focus_name, true, false) if focus_name != "" else null
	if again and again.focus_mode != Control.FOCUS_NONE and not (again is BaseButton and again.disabled): again.grab_focus.call_deferred()
	else: (first if first else back).grab_focus.call_deferred()

func _keep_position():
	var p: Node3D = main.me() if main else null
	if p:
		main.save.position = [p.global_position.x, p.global_position.y, p.global_position.z]

func _after_host(mode: String, yaw: float):
	var p: Node3D = main.me()
	if p:
		if mode in p.allowed: p.mode = mode
		p.rotation.y = yaw

func invite_online():
	var net := _net()
	if net == null or _inviting or net.online(): return
	_inviting = true
	refresh_friends.call_deferred()
	var p: Node3D = main.me()
	var mode: String = p.mode if p else "walk"
	var yaw: float = p.rotation.y if p else 0.0
	_keep_position()
	await get_tree().process_frame  # out of the button's pressed signal before the rider is replaced
	var err: int = await net.host_online()
	_inviting = false
	_invite_error = "" if err == OK else net.status
	if err == OK: _after_host(mode, yaw)
	print("FRIENDS invite room=%s err=%d" % [net.room, err])
	refresh_friends()

func invite_lan():
	var net := _net()
	if net == null or _inviting or net.online(): return
	_inviting = true
	refresh_friends.call_deferred()
	var p: Node3D = main.me()
	var mode: String = p.mode if p else "walk"
	var yaw: float = p.rotation.y if p else 0.0
	_keep_position()
	await get_tree().process_frame
	var err: int = await net.host()
	_inviting = false
	_invite_error = "" if err == OK else net.status
	if err == OK: _after_host(mode, yaw)
	refresh_friends()

func stop_inviting():
	await get_tree().process_frame  # out of the button's pressed signal
	if main.leave_online():
		var net := _net()
		if net:
			net.status = ""
			net.notice = ""
		main.msg = "You stopped inviting. Riding solo."
	refresh_friends()
