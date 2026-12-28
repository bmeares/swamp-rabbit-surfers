# A single trail palette for the title, settings, gear, pause and slot screens.
extends CanvasLayer

const PALETTE = preload("res://ui/palette.gd")
const ACCENT := PALETTE.HONEY
const GOLD := PALETTE.GOLD
const TEXT := PALETTE.PAPER
const INK := PALETTE.INK
const PINE := PALETTE.WALNUT
const JADE := PALETTE.MOSS
const CORAL := PALETTE.PERSIMMON
const FRAUNCES := "res://ui/fonts/fraunces/Fraunces.ttf"          # OFL, variable: opsz wght SOFT WONK
const SOURCE_SANS := "res://ui/fonts/sourcesans3/SourceSans3.ttf"  # OFL, variable: wght
const TIME_PRESETS := ["Sunrise", "Noon", "Sunset", "Midnight"]
const CONTROLS_PAD := "Move: left stick     Sprint: RT     Brake: LT     Jump: A     Dive: B\nUse: X     Map: LB     Postcard camera: RB     Save postcard: RT     Actions: D-pad right     On or off your ride: tap Y     Choose a ride: hold Y     View: D-pad left     Pause: Start\nMission card: D-pad up     Bike Taxi: D-pad down\nRiding: release stick to coast; pull back to brake. Toys / items: B.\nTricks: hold R3 for a wheelie / board manual; tap R3 in the air for a trick. Skates: tap R3 to twirl. On foot: R3 brings the view behind you.\nPhoto camera: left stick orbit/tilt     LT + stick dolly     LB/RB zoom     D-pad filter/frame     Y grid     A hide player\nMenus: D-pad / left stick to move, A select, B back, LB / RB switch tabs, right stick scrolls.     Info card: View"
const CONTROLS_TOUCH := "Move: on-screen stick     Sprint: Sprint button     Jump: Jump button     Use: Use button\nMap, postcard camera, actions, and pause: top-right controls     Save a postcard: Save button\nRiding: release stick to coast; pull back to brake.\nOn or off your ride: tap Wheels     Choose a ride: hold Wheels     Bike Taxi: Bike Taxi button     Actions: Actions button\nPhoto camera: drag to orbit/tilt     Use the on-screen buttons to change the grade, hide the player, save, or leave."
const CONTROLS_KEYBOARD := "Move: W A S D     Sprint: Shift (on foot and while riding)     Jump: Space     Dive: Ctrl\nUse: F     Map: M     Postcard camera: P     Save postcard: Enter     Actions: B     On or off your ride: tap Tab     Choose a ride: hold Tab     View: V\nMission card: J     Bike Taxi: C     Hammock: H     Pause: Esc\nRiding: release W to coast; S to brake. Toys / items: G.\nTricks: hold K for a wheelie / board manual; tap K in the air for a trick. Skates: tap K to twirl. On foot: K brings the view behind you.\nPhoto camera: A/D orbit, W/S tilt, Shift + W/S dolly, Z/X zoom, V filter, N frame, H grid, O hide player."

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
const COMFORT = preload("res://ui/comfort_prefs.gd")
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
const SEASON_PICKER = preload("res://ui/season_picker.gd")

func _init():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

# Two bundled OFL families (docs/ATTRIBUTION.md): Fraunces, a soft "wonky" display serif, for the title and
# headings; Source Sans 3, a humanist sans, for buttons and body. Both are variable fonts: each role is a
# FontVariation with explicit axes (the files default to Fraunces Black and Source Sans ExtraLight).
static func _face(path: String, axes: Dictionary, glyph_spacing := 0, features := {}) -> FontVariation:
	return UI_FONTS.face(path, axes, glyph_spacing, features)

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
	var display := UI_FONTS.title()
	var heading := UI_FONTS.heading()
	var body := UI_FONTS.body()
	var button := UI_FONTS.bold()
	var caps := UI_FONTS.caps()
	th.default_font = body
	th.default_font_size = 17
	var shadow := Color(INK, 0.7)
	# panels: settings / pause column, popups
	var panel := _box(Color(PINE,.985), PALETTE.EDGE, 1, 24, 24, 20)
	panel.shadow_color = Color(INK,.3)
	panel.shadow_offset = Vector2(0,6)
	panel.shadow_size = 14
	th.set_stylebox("panel", "PanelContainer", panel)
	var normal := _box(PALETTE.LEATHER,PALETTE.EDGE,1,13)
	var hover := _box(Color("6a4932"),PALETTE.OAT,1,13)
	var pressed := _box(Color("785034"),ACCENT,1,13)
	var disabled := _box(PINE,PALETTE.LEATHER,1,13)
	var focus := _box(Color("ffee9a13"),ACCENT,3,13)
	focus.set_expand_margin_all(1)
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
	th.set_constant("shadow_outline_size", "Label", 0)
	th.set_type_variation("TitleLabel", "Label")
	th.set_font("font", "TitleLabel", display)
	th.set_font_size("font_size", "TitleLabel", 64)
	th.set_constant("line_spacing", "TitleLabel", -15)
	th.set_color("font_shadow_color", "TitleLabel", Color(INK, 0.6))
	th.set_constant("shadow_offset_y", "TitleLabel", 3)
	th.set_constant("shadow_outline_size", "TitleLabel", 12)  # a wide, low-alpha shadow: soft halo over bright water
	th.set_type_variation("Heading", "Label")
	th.set_font("font", "Heading", heading)
	th.set_font_size("font_size", "Heading", 36)
	th.set_constant("shadow_offset_y", "Heading", 2)
	th.set_constant("shadow_outline_size", "Heading", 0)
	th.set_type_variation("SmallCaps", "Label")
	th.set_font("font", "SmallCaps", caps)
	th.set_font_size("font_size", "SmallCaps", 15)
	th.set_color("font_color", "SmallCaps", ACCENT)
	th.set_type_variation("Tip", "Label")  # loading screen
	th.set_font("font", "Tip", body)
	th.set_font_size("font_size", "Tip", 20)
	th.set_constant("line_spacing", "Tip", 4)
	th.set_color("font_shadow_color","Tip",Color.TRANSPARENT)
	th.set_constant("shadow_outline_size", "Tip", 0)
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
	th.set_stylebox("hover", "PopupMenu", _box(JADE, Color(0, 0, 0, 0), 0, 4, 10, 4))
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
	l.add_theme_font_override("font", UI_FONTS.bold())
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", TEXT)
	l.add_theme_color_override("font_outline_color", Color(INK, .8))
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT  # a fixed right-aligned strip: sized before the theme applies, a
	l.anchor_left = 1.0                                    # grown-from-preset label cut the number off
	l.anchor_right = 1.0
	l.anchor_top = 1.0
	l.anchor_bottom = 1.0
	l.offset_left = -360
	l.offset_right = -32
	l.offset_top = -70      # above the frame rate, which sits in this corner when it is switched on (display_prefs.gd)
	l.offset_bottom = -48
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
	# A departing host can send us here in the middle of a purchase or menu.
	# Riding overlays draw above or steal pad focus from the title.
	if main and main.get("lifestyle") and is_instance_valid(main.lifestyle.get("panel")):
		main.lifestyle.panel.hide()
		main.lifestyle.close_panel()
	if is_instance_valid(wardrobe_ui):
		wardrobe_ui.visible = false
		wardrobe_ui.queue_free()
		wardrobe_ui = null
	if is_instance_valid(pause_ui):
		pause_ui.visible = false
		pause_ui.queue_free()
		pause_ui = null
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and is_instance_valid(ex.get("page")):
		ex.page.visible = false
		ex.page.queue_free()
		ex.page = null
	if ex is Node and ex.get("photo") and ex.photo.has_method("exit"):
		ex.photo.exit(true)
	if main and main.get("map"):
		main.map.visible = false
	if not has_node("DisplayPrefs"):
		add_child(DISPLAY.new())
	get_tree().paused = false
	if title_ui:
		title_ui.queue_free()
	title_ui = Control.new()
	title_ui.name = "Title"
	# Rasterize type at its final size, including the scaled portrait column.
	title_ui.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	title_ui.theme = make_theme()
	title_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Keep the prerender behind the menu throughout world preparation.
	var background := RIDE_PREVIEW.new()
	title_ui.add_child(background)
	var shade := _scrim()
	shade.texture = _gradient(Vector2.RIGHT,[[0.,Color(INK,.82)],[.28,Color(INK,.7)],[.53,Color(INK,.07)],[1.,Color(INK,0.)]])
	shade.set_meta("wide", shade.texture)
	shade.set_meta("tall", _gradient(Vector2.DOWN,[[0.,Color(INK,0.)],[.57,Color(INK,0.)],[.77,Color(INK,.62)],[1.,INK]]))
	title_ui.add_child(shade)
	var box := VBoxContainer.new()
	box.name = "Menu"
	box.custom_minimum_size.x = 416
	var title := _label("Swamp Rabbit\nSurfers", "TitleLabel")
	title.name = "Wordmark"
	box.add_child(title)
	var tag := _label("Greenville, South Carolina")
	tag.name = "Tagline"
	tag.add_theme_font_size_override("font_size",15)
	box.add_child(tag)
	var caption := _label("", "Label")
	caption.name = "RideCaption"
	# Two lines even when the current description is shorter. Moving
	# focus must never move the buttons under a cursor or a thumb.
	caption.custom_minimum_size = Vector2(404, 60)
	caption.add_theme_font_override("font", UI_FONTS.bold())
	caption.add_theme_font_size_override("font_size", 20)
	caption.add_theme_color_override("font_color", TEXT)
	caption.add_theme_constant_override("line_spacing", 1)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(caption)
	var gap := Control.new()
	gap.name = "BreathingRoom"
	gap.custom_minimum_size.y = 18
	box.add_child(gap)
	var has_save := FileAccess.file_exists(main.SAVE)
	var cont := _button("Continue", _continue_game)
	cont.disabled = not has_save
	box.add_child(cont)
	box.add_child(_button("Play", func(): _title_page(true)))
	var story := _button("Story Mode", func(): show_slots(true,"story"))
	story.name = "NewGame"
	box.add_child(story)
	box.add_child(_button("Free Play", func(): show_slots(true,"free")))
	box.add_child(_button("Party Mode", func(): main.begin_party()))
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		var sunday := _button("Sunday Rides", _sunday)
		sunday.name = "Sunday"
		box.add_child(sunday)
	var divider := _rule(416)
	divider.name = "PlayRule"
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(divider)
	box.add_child(_button("Game Slots", func(): show_slots(false)))
	var sets := preload("res://ui/ride_settings.gd").new(self,box)
	# b51 (Bennett: the Deck cut the menu off; the co-op panel was confusing): one "Play with Friends" screen
	# (Join a friend online / Play on this screen). Inviting friends happens in a loaded game: Pause > Friends.
	var friends_b := _button("Play with Friends", show_friends)
	friends_b.name = "Friends"
	box.add_child(friends_b)
	box.add_child(_button("Back", func(): _title_page(false,"Play")))
	box.add_child(_button("Settings",sets.show))
	box.add_child(_button("Quit", func(): main.quit_now() if main.has_method("quit_now") else get_tree().quit()))  # saves, exits at once
	var glyphs := {"Continue":"play","Play":"bike","NewGame":"journal","FreePlay":"map","PartyMode":"gamepad",
		"Sunday":"bike","GameSlots":"card","Friends":"postcard","Settings":"gear","Quit":"quit","Back":"back"}
	for item in box.get_children():
		if item is Button:
			var utility := str(item.name) in UTILITIES
			if RIDE_PREVIEW.PHOTOS.has(str(item.name)):
				item.focus_entered.connect(_preview_ride.bind(str(item.name)))
				item.mouse_entered.connect(_hover_ride.bind(item))
			item.icon = ICONS.texture(glyphs[str(item.name)],21 if utility else 26,Color.WHITE,INK if item.name=="PartyMode" else Color.WHITE)
			item.add_theme_constant_override("h_separation",18)
			item.add_theme_font_size_override("font_size",21 if utility else 24)
			item.custom_minimum_size.y = 56
			item.add_theme_color_override("icon_normal_color",ACCENT)
			var inset := 4 if utility else 6
			var radius := 18 if utility else 22
			var idle := _box(Color(PINE,.72 if utility else .95),Color(ACCENT,.27 if utility else .52),1,radius,22,inset)
			idle.shadow_color = Color(INK,.25)
			idle.shadow_offset = Vector2(0,3)
			idle.shadow_size = 3
			item.add_theme_stylebox_override("normal",idle)
			item.add_theme_stylebox_override("disabled",idle)
			for state in ["focus","hover","pressed"]:
				item.add_theme_color_override("icon_"+state+"_color",PINE)
				item.add_theme_color_override("font_"+state+"_color",PINE)
				item.add_theme_stylebox_override(state,_box(ACCENT if state!="pressed" else GOLD,TEXT,2,radius,22,inset))
	title_ui.add_child(box)
	title_ui.add_child(sets)
	title_ui.add_child(_version())
	add_child(title_ui)
	title_ui.resized.connect(_fit_title, CONNECT_DEFERRED)
	_title_page(false,"Continue" if has_save else "Play")
	refresh_title_vista()
	if _updater(): _updater().title_ready()

const RIDE_PREVIEW = preload("res://ui/ride_preview.gd")
const FALLS_ART := RIDE_PREVIEW.FALLS
const UTILITIES := ["GameSlots", "Friends", "Back"]
const HOME := ["Continue","Play","Settings","Quit"]
var choosing_ride := false
var _falls: Texture2D

func _hover_ride(button: Button):
	if choosing_ride and button.is_visible_in_tree() and button.get_viewport().gui_get_hovered_control() == button:
		button.grab_focus()

func _preview_ride(choice: String):
	if not choosing_ride or not title_ui: return
	title_ui.get_node("Menu/RideCaption").text = RIDE_PREVIEW.CAPTIONS[choice]
	title_ui.get_node("TitleBackground").show_photo(choice)

func _title_page(play: bool, focus := ""):
	title_ui.get_node("SettingsPanel").hide()
	choosing_ride = play
	var box := title_ui.get_node("Menu")
	box.get_node("Wordmark").text = "Choose a ride" if play else "Swamp Rabbit\nSurfers"
	box.get_node("Tagline").visible = not play
	box.get_node("RideCaption").visible = play
	box.get_node("PlayRule").visible = play
	box.get_node("BreathingRoom").visible = not play
	if play: _preview_ride(focus if RIDE_PREVIEW.PHOTOS.has(focus) else "NewGame")
	else: title_ui.get_node("TitleBackground").show_photo("")
	for b in box.get_children():
		if b is Button:
			b.visible = (str(b.name) in HOME) != play and not b.disabled
			b.custom_minimum_size.y = (42 if str(b.name) in UTILITIES and not TOUCH.wanted() else 54) if play else 59
	if play: title_ui.set_meta("on_back",_title_page.bind(false,"Play"))
	elif title_ui.has_meta("on_back"): title_ui.remove_meta("on_back")
	_fit_title()
	_fit_title.call_deferred()
	_focus_title(focus if focus!="" else ("NewGame" if play else "Play"))

func _sunday():
	if title_ui and not title_ui.has_node("Sunday"):
		title_ui.add_child(load("res://sunday/screen.gd").new())

func refresh_title_vista():
	pass  # Stable prerendered title imagery replaces a partially streamed live view.

func _continue_game():
	if main.get("_choose_slot"):
		# Continue can also come from the local lobby. Close that dialog
		# first so the slot picker can take focus without losing the guests.
		var lobby := title_ui.get_node_or_null("ModeChoice")
		if lobby and lobby.get_meta("screen", "") == "play_here":
			_close_slots(lobby, false)
		show_slots(false)
		return
	main.slots()
	var id := 1
	if main.SAVE.begins_with("user://slot_"): id = int(main.SAVE.trim_prefix("user://slot_").trim_suffix(".json"))
	main.select_slot(id)

# Keep the title beside the rider on a wide screen. On a phone in portrait
# use the space below the photo for a single, thumb-sized column.
const TITLE_SIZES := [68, 60, 52, 46, 38, 32]
func _fit_title():
	if title_ui == null or not is_instance_valid(title_ui) or not title_ui.is_inside_tree(): return
	var box: Control = title_ui.get_node_or_null("Menu")
	if box == null: return
	var vis: Vector2 = title_ui.get_viewport().get_visible_rect().size
	var ins: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var room := vis - Vector2(ins[0] + ins[2], ins[1] + ins[3])
	var tall := room.y > room.x
	var title: Label = box.get_child(0) as Label
	# Other controls resolve minimum sizes on a later layout pass. Measure the
	# actual rows here, including Continue when a returning rider has a save.
	var short := room.y < 700
	var gap := 6 if short else (9 if choosing_ride else 12)
	box.add_theme_constant_override("separation",gap)
	var rows := 0.0
	for item in box.get_children():
		if item != title and item.visible:
			rows += item.get_combined_minimum_size().y + gap
	var height := rows
	var inset := 16.0 if short else 28.0
	for fs in TITLE_SIZES:
		if choosing_ride and fs > 52: continue
		title.add_theme_font_size_override("font_size", fs)
		height = rows + title.get_minimum_size().y
		if height <= room.y - inset * 2: break
	var width := maxf(416., title.get_minimum_size().x)
	var target := minf(1.18, room.x * .465 / width) if TOUCH.wanted() else 1.
	var fit := minf(target, (room.y - inset*2) / maxf(height, 1.))
	var top := (room.y - height*fit)*.5
	var left := clampf(room.x * .068, 20., 88.)
	var bg: TextureRect = title_ui.get_node("TitleBackground")
	var shade: TextureRect = title_ui.get_node("Scrim")
	var version: Label = title_ui.get_node("Version")
	if tall:
		fit = minf(room.x * .864 / width, room.y * .69 / maxf(height, 1.))
		left = (room.x - width*fit)*.5
		top = room.y - (height + 60.)*fit
		# Keep the cyclist, who is on the right of the photograph, in view.
		# The gradient reaches solid ink before the lower edge of the photo.
		var photo_h := minf(vis.y, ins[1] + top + 114.*fit)
		var photo_w := maxf(vis.x, photo_h * 16. / 9.)
		bg.offset_left = (vis.x - photo_w) * .83
		bg.offset_right = bg.offset_left + photo_w - vis.x
		bg.offset_bottom = photo_h - vis.y
		shade.texture = shade.get_meta("tall")
		shade.texture.fill_to = Vector2(0., photo_h / vis.y)
	else:
		bg.offset_left = 0.
		bg.offset_right = 0.
		bg.offset_bottom = 0.
		shade.texture = shade.get_meta("wide")
	var label_scale := maxf(1., fit)
	version.add_theme_font_size_override("font_size", roundi(15.*label_scale))
	version.offset_right = -ins[2] - (left if tall else 32.)
	version.offset_left = version.offset_right - 330.*label_scale
	version.offset_top = -ins[3] - (44.*label_scale if tall else 70.)
	version.offset_bottom = version.offset_top + 23.*label_scale
	box.anchor_top = 0.0
	box.anchor_bottom = 0.0
	TOUCH_SCROLL.scale_sheet(box,maxf(fit,.01))
	box.offset_top = ins[1] + top
	box.offset_bottom = box.offset_top + height
	box.offset_left = ins[0] + left
	box.offset_right = box.offset_left + width

func _focus_title(button := "NewGame"):
	if title_ui == null: return
	var b: Control = title_ui.get_node_or_null("Menu/" + button)
	if b == null or not b.visible or (b is BaseButton and b.disabled): b = title_ui.get_node_or_null("Menu/NewGame" if choosing_ride else "Menu/Play")
	if b: _focus_when_open.call_deferred(b)

func _focus_when_open(control: Control):
	# A quick Continue can already have detached the old scene by now.
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()

# --- b51 Play with Friends (title) ---------------------------------------------------------------------------
# Two plain choices. Hosting never happens on the title: a friend loads their own game and invites from Pause > Friends.
func show_friends():
	if title_ui == null or title_ui.has_node("ModeChoice"): return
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
	var compete := _choice_button("Party Mode", "Short games for everyone in the room, up to twelve players, one controller each. Press A in the lobby to join.", dp, func():
		_close_slots(shade, false)
		main.begin_party())
	compete.name = "PartyMode"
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
		if net == null or net.get("_busy") or net.get("_joining_build") or net.online() or bool(main.get("begin_pending")): return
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
	var sync_pairing := func():
		if not is_instance_valid(join): return
		var unwinding: bool = main != null and bool(main.get("begin_pending"))
		var busy: bool = unwinding or (net != null and (net.get("_busy") or net.get("_joining_build") or net.online()))
		join.disabled = busy
		join.text = "Please wait..." if unwinding and not (net and net.online()) else ("Joining..." if busy else ("Retry" if net and net.status != "" else "Join"))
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
		st.visible = not st.text.is_empty()
	status_tick.timeout.connect(sync_pairing)
	shade.add_child(status_tick)
	pairing_state.back = _footer(ui[2], dp, func():
		if net and net.has_method("cancel_join"): net.cancel_join()
		_close_slots(shade, false)
		show_friends())
	# Primary pairing action is always visible with its status and cancellation control.
	join.custom_minimum_size.y = ceilf(48 * dp) if TOUCH.wanted() else 0.0
	(pairing_state.back.get_parent() as HBoxContainer).add_child(join)
	sync_pairing.call()
	ControllerUI.focus_screen(shade)
	if not pairing_state.busy: (grid.get_child(0) as Control).grab_focus.call_deferred()

func _slot_dialog(title: String, wide := 560.0) -> Array:
	var shade := Control.new()
	shade.name = "ModeChoice"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new();veil.color=Color(INK,.81);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.add_child(veil)
	var center := CenterContainer.new();center.name="Center";center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.add_child(center)
	var panel := PanelContainer.new();panel.name="Panel";center.add_child(panel)
	var dp:float=TOUCH_SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.0
	shade.theme=touch_theme(dp)
	panel.add_theme_stylebox_override("panel",_box(Color(PINE,.98),PALETTE.EDGE,1,int(24*dp),int(24*dp),int(18*dp)))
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
	if cont:
		cont.disabled = not FileAccess.file_exists(main.SAVE)
		cont.visible = not cont.disabled and not choosing_ride
		_fit_title.call_deferred()
	if focus: _focus_title(str(shade.get_meta("return_button","NewGame")))

# b39 (Bennett: screenshots and more info per slot): each row is one big button with the slot's picture (or a drawn
# dusk placeholder), its mode and difficulty, the current mission and step, the in-game day / season / time and play
# time, Rabbit Bucks and ears, and when it was last saved. Empty slots start a new game. New Game focuses the first
# empty slot.
func show_slots(for_new := false, mode := ""):
	if title_ui == null or title_ui.has_node("ModeChoice"):return
	var ui:=_slot_dialog({"free":"Free Play","story":"Story Mode"}.get(mode,"New Game" if for_new else "Game Slots"), 820.0);var shade:Control=ui[0];var body:VBoxContainer=ui[1];var dp:float=ui[3]
	shade.set_meta("return_button",{"free":"FreePlay","story":"NewGame"}.get(mode,"GameSlots"))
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
		if mode!="" and not occupied and first_empty: continue
		if mode!="" and occupied and not slot.get("unreadable",false) and slot.data.get("free_play",false)!=(mode=="free"): continue
		var row:=HBoxContainer.new();row.name="Slot%d"%id;row.add_theme_constant_override("separation",int(8*dp));body.add_child(row)
		var choose:=_slot_button(slot,dp,compact,mode)
		var guest: int = main.coop.slot_player(id) if main.get("coop") else 0
		if guest > 0:
			choose.disabled = true
			row.add_child(choose)
			row.add_child(_label("Player %d" % guest, ""))
			continue
		choose.pressed.connect(func():
			if occupied:main.select_slot(id)
			else:
				_close_slots(shade,false)
				if mode=="story": show_difficulty(id,true)
				elif mode=="free": _new_game_wardrobe(id,"free",0,true)
				else: show_mode_choice(id))
		row.add_child(choose)
		if first==null:first=choose
		if not occupied and first_empty==null:first_empty=choose
		if occupied and mode=="":
			var del:=_button("Delete",func():_close_slots(shade,false);_confirm_delete_slot(id,slot.data))
			del.name="Delete";del.alignment=HORIZONTAL_ALIGNMENT_CENTER
			del.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			del.add_theme_font_size_override("font_size",int(16*dp))
			row.add_child(del)
	_footer(ui[2],dp,func():_close_slots(shade))
	ControllerUI.focus_screen(shade)
	var f:Control=first_empty if for_new and first_empty else first
	if f: _focus_when_open.call_deferred(f)

func _slot_button(slot: Dictionary, dp: float, compact: bool, mode := "") -> Button:
	var SI = preload("res://ui/slot_info.gd")
	var b := Button.new()
	b.name = "Choose"
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal",_box(PALETTE.LEATHER,PALETTE.EDGE,1,14,0,0))
	for state in ["hover","focus","pressed"]:
		b.add_theme_stylebox_override(state,_box(Color("765139"),ACCENT,2,14,0,0))
	var tw := ((128.0 if compact else 176.0) if slot.exists else 68.0) * dp
	var th := tw * 9.0 / 16.0
	var h := maxf(th + 16 * dp, (92.0 if compact else 134.0) * dp)  # five lines of text fit
	b.custom_minimum_size.y = h if slot.exists else ceilf(65*dp)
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
	if not slot.exists:
		frame.add_theme_stylebox_override("panel",_box(INK,Color.TRANSPARENT,0,10,2,2))
		pic.texture = ICONS.texture(["bike","leaf","map","sun","postcard","journal"][slot.id-1],int(32*dp))
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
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
	if slot.get("unreadable", false):
		line.call("SLOT %d" % slot.id, 15, ACCENT, "SmallCaps").name = "Headline"
		line.call("Can’t read this ride", 19, TEXT).name = "Mission"
		line.call("Save file kept", 15, Color(TEXT, .8)).name = "World"
	elif slot.exists:
		var d: Dictionary = SI.describe(slot)
		line.call(d.headline.to_upper(), 15, ACCENT, "SmallCaps").name = "Headline"
		var mi: Label = line.call(d.mission + (("  ·  " + d.step) if d.step != "" else ""), 19, TEXT)
		mi.name = "Mission"
		mi.add_theme_font_override("font", UI_FONTS.bold())
		line.call(d.world, 15, Color(TEXT, 0.78)).name = "World"
		if not compact: line.call(d.stats, 15, Color(TEXT, 0.78)).name = "Stats"
		if d.saved != "": line.call(d.saved, 15, Color(TEXT, 0.55)).name = "Saved"
	else:
		line.call(("Slot %d" % slot.id).to_upper(), 15, ACCENT, "SmallCaps").name = "Headline"
		line.call({"story":"Start a new story","free":"Start a new ride"}.get(mode,"Empty  ·  start a new game"), 19, TEXT).name = "Mission"
	return b

func _confirm_delete_slot(id:int,data:Dictionary):
	var ui:=_slot_dialog("Delete Slot %d?"%id);var shade:Control=ui[0];var body:VBoxContainer=ui[1]
	var detail:=_label("This permanently removes this %s slot, including its mission progress, rides, home and friendships. Other slots are kept. This cannot be undone."%("Free Play" if data.get("free_play",false) else "Story"),"")
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(detail)
	var back:=func():_close_slots(shade,false);show_slots()
	var del:=_footer(ui[2],ui[3],back,"Delete Slot %d"%id,func():
		if main.delete_slot(id):
			_close_slots(shade,false);show_slots()
		else:detail.text="The slot could not be deleted. Your other slots are unchanged. Return to the title screen and try again.")
	ControllerUI.focus_screen(shade)
	_focus_when_open.call_deferred(ui[2].get_node("Footer").get_child(0))  # Back is the safe default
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
	t.add_theme_font_override("font", UI_FONTS.bold())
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

func show_difficulty(slot_id: int, direct := false):
	if not title_ui or title_ui.has_node("ModeChoice"): return
	var ui:=_slot_dialog("Choose your pace");var shade:Control=ui[0];var body:VBoxContainer=ui[1];var dp:float=ui[3]
	shade.name = "ModeChoice"
	shade.set_meta("difficulty_picker", true)
	var note:=_label("You can change this any time in Settings → World.","")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;note.add_theme_color_override("font_color",Color(TEXT,0.7))
	var first:Button=null
	for l in 3:
		var b:=_choice_button(diff_name(l), diff_blurb(l), dp, func():
			_close_slots(shade,false)
			_new_game_wardrobe(slot_id,"story",l,direct))
		b.name = DIFF_FALLBACK[l]
		body.add_child(b)
		if first==null:first=b
	body.add_child(note)
	_footer(ui[2],dp,func():
		_close_slots(shade,false)
		if direct: show_slots(true,"story")
		else: show_mode_choice(slot_id))
	ControllerUI.focus_screen(shade)
	first.grab_focus.call_deferred()

# b39: a new slot opens the Wardrobe (body type and clothes) before the game; Start game creates the slot with that
# look and difficulty and loads it (the opening scene follows). Back returns to the previous step.
var new_game := {}   # checks: {slot, mode, difficulty} while the new-game wardrobe is open
func _new_game_wardrobe(slot_id: int, mode: String, level: int, direct := false):
	if wardrobe_ui and is_instance_valid(wardrobe_ui): return
	new_game = {"slot": slot_id, "mode": mode, "difficulty": level}
	wardrobe_ui = WARDROBE.new(self, get_tree().get_meta("coop_host_look",main.PLAYER.normalize({})), {"new_game": true})
	_title_chrome(false)  # keep the Greenville still behind the wardrobe; hide only the menu column
	wardrobe_ui.done.connect(func(a): start_new_game(slot_id, mode, level, a))
	wardrobe_ui.cancelled.connect(func():
		new_game = {}
		if title_ui:
			_title_chrome(true)
			if mode == "story": show_difficulty(slot_id,direct)
			elif direct: show_slots(true,"free")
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
	new_game = {}
	# One checked write, including the outfit. An occupied slot is never a
	# substitute for the new one, even if it appeared during the wardrobe.
	if not main.create_slot(slot_id, mode, level, a):
		var occupied := FileAccess.file_exists("user://slot_%d.json" % slot_id)
		slot_problem("Slot %d is already in use. Your saved ride hasn’t changed." % slot_id if occupied else "Couldn’t save your new ride. Check your free space and try again.")
		return
	main.select_slot(slot_id)

func slot_problem(detail: String):
	if not title_ui: return
	var old := title_ui.get_node_or_null("ModeChoice")
	if old: _close_slots(old, false)
	_title_chrome(true)
	var ui := _slot_dialog("Game slots")
	var shade: Control = ui[0]
	var reason := _label(detail, "Label")
	reason.name = "SlotProblem"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui[1].add_child(reason)
	var back := func():
		_close_slots(shade, false)
		_title_page(true, "GameSlots")
		show_slots()
	_footer(ui[2], ui[3], back).grab_focus.call_deferred()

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
	if main.me() or FileAccess.file_exists(main.SAVE):  # never creates a slot file from the title screen
		preload("res://save_file.gd").write(main.SAVE, main.save)
	if main.me():
		main.me().appearance = look
	var net := get_node_or_null("/root/Net")
	if net and net.has_method("send_appearance") and main.me():
		net.send_appearance(look)

# Tools can still obtain every option in one column. In the game, each
# control is built directly on its page, independently of its display text.
func _settings(with_time: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	var all := {}
	for k in TOUCH_TABS: all[k] = v
	_populate_settings(all, with_time)
	return v

func _populate_settings(pages: Dictionary, with_time: bool):
	var v: VBoxContainer = pages.World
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
		freeze.button_pressed = main.env.stopped
		freeze.toggled.connect(func(on): main.env.stopped = on)
		v.add_child(freeze)
	v.add_child(_label("Season for today" if with_time else "Starting season for new Free Play rides"))
	v.add_child(SEASON_PICKER.new(main,with_time))
	v = pages.Display
	v.add_child(_label("Text & menu size"))
	var ui_size := OptionButton.new()
	ui_size.name = "UiSize"
	for k in UISIZE.ORDER:
		ui_size.add_item(k + ("  · Deck default" if k == "Large" else ""))
	ui_size.selected = UISIZE.ORDER.find(UISIZE.current())
	ui_size.item_selected.connect(func(i): UISIZE.choose(get_tree().root, UISIZE.ORDER[i]))
	v.add_child(ui_size)
	v.add_child(_label("Quality"))
	var q := OptionButton.new()
	for l in main.ENV.LEVELS:
		q.add_item(l)
	q.selected = main.ENV.LEVELS.find(main.ENV.load_quality())
	q.item_selected.connect(func(i): main.ENV.save_quality(main.ENV.LEVELS[i]); if main.env: main.env.apply(main.ENV.LEVELS[i]))
	v.add_child(q)
	var quality_note := _label("Restart the game to load the new level of detail.", "Small")
	quality_note.name = "QualityRestartNote"
	quality_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(quality_note)
	pages.Controls.add_child(_controller_sensitivity())
	if TOUCH.wanted(): pages.Controls.add_child(_touch_sensitivity())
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
	if DISPLAY.desktop():
		var fs := CheckButton.new()
		fs.name = "Fullscreen"
		fs.text = "Fullscreen (F11)"
		fs.button_pressed = DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		fs.toggled.connect(func(on): DISPLAY.set_fullscreen(on))
		v.add_child(fs)
	if DISPLAY.desktop():
		var monitor := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
		var monitor_name := "%d × %d" % [monitor.x,monitor.y]
		if is_finite(hz) and hz > 0: monitor_name += " · %d Hz" % roundi(hz)
		v.add_child(_label("Frame limit  ·  " + monitor_name))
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
	v = pages.World
	v.add_child(_label("Navigation"))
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
	coop_cam.text = "Share a camera in local co-op"
	coop_cam.button_pressed = load("res://coop/coop.gd").shared_pref()
	coop_cam.toggled.connect(func(on):
		if main and main.get("coop"): main.coop.set_shared(on)
		else: load("res://coop/coop.gd").set_shared_pref(on))
	v.add_child(coop_cam)
	var updates := _button("Game updates",open_updates)
	updates.icon = ICONS.texture("updates",21,ACCENT)
	updates.add_theme_font_size_override("font_size",18)
	var build_row := HBoxContainer.new()
	var version := _label("Version " + str(ProjectSettings.get_setting("application/config/version")),"Small")
	version.name = "InstalledVersion"
	version.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.add_theme_color_override("font_color",PALETTE.OAT)
	build_row.add_child(updates)
	build_row.add_child(version)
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
	v.add_child(_rule(250))
	v.add_child(build_row)
	_accessibility(pages.Comfort)
	if pause_ui:
		var rebind := _button("Rebind keys and buttons", open_rebind)
		rebind.name = "Rebind"
		pages.Controls.add_child(rebind)
		pages.Controls.move_child(rebind,0)
	v = pages.Sound
	var audio := get_node_or_null("/root/Audio")
	if audio:
		var voices := CheckButton.new()
		voices.name = "TalkVoice"
		voices.text = "Voices while talking"
		voices.button_pressed = COMFORT.on("talk_voice")
		voices.toggled.connect(func(on): COMFORT.set_on("talk_voice", on))
		var volume_hint := _label("Drag a slider to change the volume." if TOUCH.wanted() else "Left and right change the volume. Up and down select a sound.","Small")
		volume_hint.name = "VolumeHint"
		volume_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		volume_hint.add_theme_font_size_override("font_size", 15)
		volume_hint.add_theme_color_override("font_color", Color(TEXT, 0.76))
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(_label("Volume"))
		words.add_child(volume_hint)
		var head := HBoxContainer.new()  # beside the heading: all sliders still fit on a small screen
		head.add_child(words)
		head.add_child(voices)
		v.add_child(head)
		var volumes: Control = audio.sliders()
		for volume in volumes.find_children("*", "Slider", true, false):
			volume.scrollable = false
		v.add_child(volumes)
		var mode := Button.new()
		mode.name = "Soundtrack"
		mode.text = "Music  ·  " + audio.SOUNDTRACKS[audio.soundtrack]
		mode.pressed.connect(func():
			audio.set_soundtrack((audio.soundtrack + 1) % audio.SOUNDTRACKS.size())
			mode.text = "Music  ·  " + audio.SOUNDTRACKS[audio.soundtrack])
		v.add_child(mode)

func _controller_sensitivity() -> VBoxContainer:
	var feel: Script=load("res://player/feel_prefs.gd")
	var panel:=VBoxContainer.new()
	panel.name="ControllerSensitivity"
	panel.add_theme_constant_override("separation",6)
	panel.add_child(_label("Controller sensitivity"))
	var note:=_label("These settings apply to all local controllers.","Small")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)
	var separate:=CheckButton.new()
	separate.name="SeparateCamera"
	separate.text="Separate camera from movement"
	separate.tooltip_text="On: left stick moves your rider; right stick looks independently. Off: the camera turns with your rider and returns behind you."
	separate.button_pressed=feel.separate_camera()
	separate.toggled.connect(feel.set_separate_camera)
	panel.add_child(separate)
	var camera_note:=_label("Use the left stick to steer and the right stick to look around. Switch off to turn and look together.","Small")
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
		add_toggle.call("WalkPoint", "Walk where I point", COMFORT.on("walk_point"), func(on): COMFORT.set_on("walk_point", on))
		add_toggle.call("TrailSteering", "Follow trail bends in solo Free Play", FEEL.trail_steering(), func(on): FEEL.set_trail_steering(on))
		add_toggle.call("SprintToggle", "Tap to sprint instead of holding", FEEL.sprint_toggle(), func(on): FEEL.set_sprint_toggle(on))
		add_toggle.call("ReduceMotion", "Reduce camera motion and speed effects", FEEL.reduce_motion(), func(on): FEEL.set_reduce_motion(on))
	add_toggle.call("Vibration", "Vibration", COMFORT.on("vibration"), func(on): COMFORT.set_on("vibration", on))
	add_toggle.call("ColorBlind", "Color-blind-safe lane colors", A11Y.colorblind(), func(on): A11Y.set_colorblind(on))
	v.add_child(_label("Caption size"))
	var cap := OptionButton.new()
	cap.name = "CaptionSize"
	for k in A11Y.CAPTION_ORDER: cap.add_item(k)
	cap.selected = A11Y.CAPTION_ORDER.find(A11Y.caption_size())
	cap.item_selected.connect(func(i): A11Y.set_caption_size(A11Y.CAPTION_ORDER[i]))
	v.add_child(cap)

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
	var view: Image
	var SI = preload("res://ui/slot_info.gd")
	if SI.can_capture(main):  # b39: the slot's picture, drawn for one frame without any 2D layer (HUD, cards, prompts)
		_pausing = true
		var hidden: Array = SI.hide_2d(get_tree())
		await preload("res://world/draw_thread.gd").drawn()
		view = SI.capture(main)
		SI.show_2d(get_tree(), hidden)
		_pausing = false
		if not get_tree().paused or pause_ui or title_ui: return  # resumed / reopened during that frame
	else:
		SI.write_meta(main)
	_open_pause_touch(view)

# An in-tree confirm panel, not a ConfirmationDialog: Godot's embedded dialog windows never see the pad's
# D-pad or B, so "Save and return" was unreachable on a Steam Deck. ControllerUI treats "Confirm" as a screen.
func confirm_title():
	confirm(pause_ui, "Return to title?", "Your progress will be saved in this game slot.", "Save and return", "Keep playing", main.to_title)

func save_problem(reason: String, quitting: bool):
	if not title_ui and not pause_ui:
		# Open immediately, without trying to save another thumbnail to a full disk.
		get_tree().paused = true
		_open_pause_touch(null)
	var host: Control = pause_ui if pause_ui else title_ui
	if quitting:
		confirm(host, "Progress hasn’t been saved", reason + " Quitting now will lose unsaved progress.",
			"Quit anyway", "Stay here", main.quit_now.bind(true))
	else:
		confirm(host, "Your ride is still open", reason, "Try again", "Keep playing", main.to_title)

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
# long list: Game, World (time, season, weather), Display, Sound, Comfort, Controls.
const TOUCH_TABS := ["Game", "World", "Display", "Sound", "Comfort", "Controls"]
const TAB_ICONS := {"Game": "gamepad", "World": "sun", "Display": "monitor", "Sound": "sound", "Comfort": "leaf", "Controls": "gamepad"}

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
# Each is drawn once: pixel by pixel in script they cost a whole picture, and every menu and every talk asks for the theme.
static var _drawn := {}
static func _icon_image(w: int, h: int, f: Callable, key: Array) -> ImageTexture:
	if _drawn.has(key): return _drawn[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, f.call(Vector2(x + 0.5, y + 0.5)))
	_drawn[key] = ImageTexture.create_from_image(img)
	return _drawn[key]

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
		return Color(c.r * (1.0 - k) + knob_col.r * k, c.g * (1.0 - k) + knob_col.g * k, c.b * (1.0 - k) + knob_col.b * k, maxf(c.a, k * knob_col.a)),
		["switch", sz, on, fade])

static func _chevron_icon(sz: int) -> ImageTexture:
	var c := Vector2(sz * 0.5, sz * 0.42)
	var half := sz * 0.32
	var wd := maxf(2.0, sz * 0.12)
	return _icon_image(sz, sz, func(p: Vector2) -> Color:
		var a := Vector2(c.x - half, c.y - half * 0.5)
		var m := Vector2(c.x, c.y + half * 0.5)
		var b := Vector2(c.x + half, c.y - half * 0.5)
		var d := minf(_seg(p, a, m), _seg(p, m, b)) - wd * 0.5
		return Color(TEXT, 0.9 * _cov(d)), ["chevron", sz])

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
		return Color(col.r * inner + base.r * rim, col.g * inner + base.g * rim, col.b * inner + base.b * rim, ring), ["knob", sz, col])

func _touch_sized(n: Node, min_h: float) -> void:
	for c in n.get_children():
		if c is BaseButton or c is HSlider:
			if TOUCH.wanted() and c is CheckButton:
				c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, min_h)
			if c is HSlider:
				c.custom_minimum_size.x = 0
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			elif c is CheckButton or c is OptionButton or c.get_parent() is VBoxContainer:
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if c is Label and not c.has_meta("nowrap"):
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_touch_sized(c, min_h)

# Paper controls share the warm highlight used on the title.
func _trail_button(b: Button, dp: float, primary := false):
	b.add_theme_font_size_override("font_size",roundi(19*dp))
	for state in ["normal","hover","pressed","focus"]:
		var is_idle: bool = state == "normal"
		var color := (ACCENT if primary else TEXT) if is_idle else (GOLD if primary else ACCENT)
		var style := _box(color,Color("fffce7") if not is_idle else color,2,18,16*dp,7*dp)
		if state=="focus":
			style.set_expand_margin_all(2)
			style.border_color = Color.WHITE
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_color" if is_idle else "font_"+state+"_color",PINE)

func _pause_landscape(dp: float, view: Image) -> Control:
	var card := Panel.new()
	card.name = "Vista"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel",_box(INK,Color.TRANSPARENT,0,18,0,0))
	card.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var art := TextureRect.new()
	var overlay := main.get_node_or_null("HUD")
	var place: String = overlay.place if overlay and overlay.get("place") else "Greenville"
	# Reuse the frame taken for the slot. The location card follows the
	# rider through the city without a second viewport draw or disk read.
	art.name = "LocationPhoto"
	if view and not view.is_empty():
		var h := view.get_height()
		var band := view.get_region(Rect2i(0,h/4,view.get_width(),h/2))
		art.texture = ImageTexture.create_from_image(band)
	else:
		art.texture = _falls if _falls else load(FALLS_ART)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(art)
	var wash := TextureRect.new()
	wash.texture = _gradient(Vector2.RIGHT,[[0.,INK],[.30,Color(INK,.94)],[.76,Color(INK,.04)]])
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(wash)
	var label := _label(place,"Heading")
	label.add_theme_font_size_override("font_size",roundi(33*dp))
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.set_meta("nowrap",true)
	var title := _label("Paused   ·   " + preload("res://ui/hud.gd").clock_text(main.env.hour) if main.env else "Paused")
	title.add_theme_font_size_override("font_size",roundi(14*dp))
	var info := VBoxContainer.new()
	info.name = "Weather"
	info.add_theme_constant_override("separation",0)
	info.set_anchors_preset(Control.PRESET_FULL_RECT)
	info.offset_left = 23*dp
	info.offset_right = -14*dp
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(info)
	info.add_child(title)
	info.add_child(label)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		var song := _label("", "Small")
		song.name = "NowPlaying"
		song.set_meta("nowrap", true)
		song.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		song.add_theme_font_size_override("font_size", roundi(15*dp))
		info.add_child(song)
		var refresh_song := func(): song.text = "Now playing  ·  " + audio.now_playing(main)
		refresh_song.call()
		# The record shelf and ambient score keep turning while paused.
		# Check only as long as this card exists.
		var credit := Timer.new()
		credit.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		credit.wait_time = .5
		credit.autostart = true
		credit.timeout.connect(refresh_song)
		song.add_child(credit)
		audio.soundtrack_changed.connect(refresh_song)
		audio.music_volume_changed.connect(refresh_song)
		song.tree_exiting.connect(func():
			audio.soundtrack_changed.disconnect(refresh_song)
			audio.music_volume_changed.disconnect(refresh_song))
	var layout := func():
		var size := get_viewport().get_visible_rect().size/_pause_density()
		card.custom_minimum_size.y = (131 if size.y>=647 else 103)*dp
		art.visible = size.x>=610
		wash.visible = art.visible
	layout.call()
	get_viewport().size_changed.connect(layout)
	card.tree_exiting.connect(func(): get_viewport().size_changed.disconnect(layout))
	return card

func _pause_density() -> float:
	return TOUCH_SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.0

func _open_pause_touch(view: Image = null) -> void:
	var vp := get_viewport()
	var dp: float = TOUCH_SCROLL.dp(vp) if TOUCH.wanted() else 1.0
	var min_h: float = ceilf(54.0 * dp)  # >= 48 dp
	pause_ui = Control.new()
	pause_ui.name = "Pause"
	pause_ui.theme = touch_theme(dp)
	pause_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_ui.add_child(_scrim())
	pause_ui.add_child(_vignette())
	var margin := MarginContainer.new()
	margin.name = "SafeArea"
	margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# The ride card makes room for the paused view on the right. Only the
	# pages with sliders and key bindings need the full settings spread.
	var mode := {"ride":true}
	var fit := func():
		# Keep the original theme and the player's scroll/focus on rotation.
		var ratio := _pause_density()/dp
		var size := vp.get_visible_rect().size / ratio
		TOUCH_SCROLL.scale_sheet(margin,ratio)
		# Store the requested edges. A direct size assignment is clamped to
		# the previous page's minimum until its columns and labels reflow.
		margin.offset_right = size.x
		margin.offset_bottom = size.y
		var ins: Array = load("res://ui/hud.gd").safe_insets(vp)
		var max_width: float = (796. if mode.ride else 1072.)*dp
		var max_height: float = (602. if mode.ride and not main.free_play() else 538. if mode.ride else 688.)*dp
		if size.x < 600.*dp: max_height = size.y
		var free := maxf(20.*dp,size.x-max_width)
		var lead := minf(free*.5,size.x*.061) if mode.ride else free*.5
		var top := maxf(10.*dp,(size.y-max_height)*.5)
		var space := [lead,top,free-lead,top]
		for k in 4:
			margin.add_theme_constant_override(["margin_left","margin_top","margin_right","margin_bottom"][k],roundi(ins[k]/ratio+space[k]))
	fit.call()
	vp.size_changed.connect(fit)
	margin.tree_exiting.connect(func(): vp.size_changed.disconnect(fit))
	pause_ui.add_child(margin)
	var panel := PanelContainer.new()
	var frame := _box(PINE,TEXT,3,30,22*dp,20*dp)
	frame.shadow_color = Color(INK,.4)
	frame.shadow_size = 18
	frame.shadow_offset = Vector2(0,8)
	panel.add_theme_stylebox_override("panel",frame)
	margin.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", int(8.0 * dp))
	panel.add_child(layout)
	var vista_card := _pause_landscape(dp,view)
	layout.add_child(vista_card)
	var head := GridContainer.new()
	head.name = "Header"
	head.set_meta("pad_tabs", true)
	var resize_head := func():
		var room: float = vp.get_visible_rect().size.x/_pause_density()
		head.columns = 2 if mode.ride else (6 if room>=913. else 3 if room>=474. else 2)
	resize_head.call()
	vp.size_changed.connect(resize_head)
	head.tree_exiting.connect(func(): vp.size_changed.disconnect(resize_head))
	head.add_theme_constant_override("h_separation", int(6.0 * dp))
	head.add_theme_constant_override("v_separation", int(6.0 * dp))
	var resume := _button("Resume", close_pause)
	resume.name = "Resume"
	_trail_button(resume,dp,true)
	resume.icon = ICONS.texture("play",int(21*dp),PINE)
	resume.alignment = HORIZONTAL_ALIGNMENT_LEFT
	resume.add_theme_constant_override("h_separation",int(12*dp))
	resume.custom_minimum_size = Vector2(0, min_h)
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(resume)
	var settings := Button.new()
	settings.name = "Settings"
	settings.text = "Settings"
	settings.icon = ICONS.texture("gear",int(round(23*dp)),ACCENT,TEXT)
	settings.add_theme_constant_override("h_separation",roundi(10.*dp))
	settings.custom_minimum_size = Vector2(0,min_h)
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.theme_type_variation = "ChipButton"
	settings.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_child(settings)
	layout.add_child(head)
	var sc: ScrollContainer = TOUCH_SCROLL.new()
	sc.follow_focus = true
	sc.name = "TouchScroll"
	if TOUCH.wanted(): sc.show_position(dp)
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
	# Keep pause_opened hooks on the gameplay column.
	var v: VBoxContainer = pages["Game"]
	v.name = "GamePage"
	if not main.free_play():
		var mtext: String = str(main.content.mission_text()) if main.content else ""
		if mtext == "" and main.content and main.content.has_method("active_mission_summary"):
			var ms: Dictionary = main.content.active_mission_summary()
			if not ms.is_empty(): mtext = "%s\n%s" % [str(ms.get("title", "")), str(ms.get("objective", ""))]
		if mtext.strip_edges() == "": mtext = "Explore Greenville"
		var mission := _label(mtext, "")
		mission.name = "CurrentMission"
		mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mission.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mission.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var goal := HBoxContainer.new()
		goal.name = "Goal"
		goal.add_child(mission)
		var help := _button("Mission help", func(): close_pause(); main.world_missions.open_help())
		help.icon = ICONS.texture("mission",int(19*dp),ACCENT,TEXT)
		help.theme_type_variation = "ChipButton"
		goal.add_child(help)
		v.add_child(goal)
	# One row for each group on a Deck, with wider touch targets on phones.
	var icon_px := int(round(24.0 * dp))
	var grids: Array[GridContainer] = []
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
		head_row.custom_minimum_size.y = roundi(27*dp)
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head_row.add_child(tl)
		var line := _rule(2000)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.custom_minimum_size.x = 0
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(line)
		head_row.name = title.replace(" ", "") + "Section"
		v.add_child(head_row)
		var g := GridContainer.new()
		grids.append(g)
		g.columns = 3
		g.add_theme_constant_override("h_separation", int(10.0 * dp))
		g.add_theme_constant_override("v_separation", int(6.0 * dp))
		v.add_child(g)
		g.child_entered_tree.connect(func(n): if n is Control: n.size_flags_horizontal = Control.SIZE_EXPAND_FILL)
		return g
	var ibutton := func(g: GridContainer, text: String, icon: String, f: Callable, tip := "") -> Button:
		var b := _button(text, f)
		_trail_button(b,dp)
		b.icon = ICONS.texture(icon,icon_px,PINE,CORAL)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", icon_px)
		b.add_theme_constant_override("h_separation", int(10.0 * dp))
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if tip != "": b.tooltip_text = tip
		g.add_child(b)
		return b
	var story: GridContainer = section.call("Explore" if main.free_play() else "Story & exploration", "map")
	if main.get("bakery"):
		var stop:Button=ibutton.call(story,"Return bread bag","bag",func():
			confirm(pause_ui,"End this bakery run?","You keep the Rabbit Bucks from every delivery you’ve made.","Return bag","Keep riding",func():
				close_pause()
				main.bakery_run.rpc_id(1,true)))
		stop.name="ReturnBreadBag"
	# b40 UX: "Show mission card" left the pause menu: J / D-pad up re-peeks the card in play (mission_guide.on_quest_log)
	var map_b: Button = ibutton.call(story, "Map" if main.free_play() else "Mission map", "map", func(): close_pause(); main.map.visible = true)
	if main.has_method("map_block_reason") and main.map_block_reason() != "":  # b36: greyed while a story beat blocks the map
		map_b.disabled = true
		map_b.tooltip_text = main.map_block_reason()
	ibutton.call(story, "District clubs" if main.free_play() else "World Missions", "world", func(): close_pause(); main.world_missions.open_board())
	# b40 UX: one Scrapbook (Journal, Postcards, Photo requests, Info cards, Collection) instead of four buttons
	var explore_g := story
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and ex.has_method("open_page"):
		var tonight: Button = ibutton.call(explore_g, "Tonight", "collection", func():
			if not ex.bind() or is_instance_valid(ex.page): return
			ex.page = preload("res://ui/tonight.gd").new(ex, dp)
			pause_ui.add_child(ex.page), "Tonight in Greenville")
		tonight.name = "TonightButton"
		tonight.accessibility_name = "Tonight in Greenville"
		var sb_b: Button = ibutton.call(explore_g, "Scrapbook", "journal", func(): open_scrapbook(), "Meet neighbors and choose a ride" if main.free_play() else "Journal · Postcards · Photo requests · Info cards · Collection")
		sb_b.name = "ScrapbookButton"
	else:
		ibutton.call(explore_g, "Collection", "collection", func(): close_pause(); main.lifestyle.open_collection(), "Gear, perks & keepsakes")
	var style_g: GridContainer = section.call("Rides & style", "bike")
	var shop: Button = ibutton.call(style_g,"Reedy Rides · Shop","bike",open_store)
	shop.name = "ReedyRidesButton"
	ibutton.call(style_g, "Wardrobe", "shirt", open_wardrobe)
	ibutton.call(style_g, "Actions", "actions", func(): close_pause(); main.lifestyle.open_actions())
	var game_g: GridContainer = section.call("Game", "gamepad")
	var wrap := func():
		var available: float = (sc.size.x if sc.size.x>0. else vp.get_visible_rect().size.x)/dp
		for grid in grids:
			grid.columns = mini(maxi(1,grid.get_child_count()),4 if available>=700. and grid in [game_g,story] else 3 if available>=655. else 2 if available>=444. else 1)
	sc.resized.connect(wrap)
	# b51: one Friends page (players on this screen, invite online friends, leave) instead of Add player / Leave co-op
	var fr_b: Button = ibutton.call(game_g, "Friends", "gamepad", open_friends, "Co-op · Invite friends")
	fr_b.name = "Friends"
	var cottage: Node = get_tree().get_first_node_in_group("home")
	var door: Dictionary = cottage.home_marker() if cottage and not cottage.inside else {}
	if not door.is_empty() and main._travel_allowed(main.multiplayer.get_unique_id()):
		ibutton.call(game_g, "Go home", "cottage", func(): close_pause(); main.map_travel.rpc_id(1, door.travel))
	ibutton.call(game_g, "Get unstuck", "unstuck", func():
		close_pause()
		var rider: Node = main.me()
		if rider == null or main.travel_pending: return
		var bank: Vector3 = ix.swim.last_dry if ix and ix.swim and ix.swim.swimming else Vector3.ZERO
		main._release_travel_activities(rider)  # whatever holds her lets go first: this button always works
		rider.parked = false
		if bank == Vector3.ZERO: main.recover_stuck()
		else:  # out of the river where she went in, with her back to the water
			var ashore: Vector3 = bank - rider.global_position
			rider.global_position = bank
			rider.rotation.y = atan2(-ashore.x, -ashore.z)
			rider._cam_fresh = true
			main.msg = "Back on dry ground.")
	var tools_b: Button = _button("Game tools", func(): main.get_node("GameTools").open())
	tools_b.icon=ICONS.texture("gamepad",icon_px,ACCENT,TEXT)
	tools_b.name="GameToolsButton"
	ibutton.call(game_g, "Quit to title", "quit", confirm_title)
	if not main.free_play():
		pages["World"].add_child(_difficulty_row(dp, min_h))
	wrap.call()
	_touch_sized(v, min_h)
	# The five settings pages take longer to build than the ride card. The card shows first, they follow one picture later.
	var settings_built := {"yes": false}
	var build_settings := func():
		if settings_built.yes: return
		settings_built.yes = true
		_populate_settings(pages,true)
		pages["World"].add_child(tools_b)
		var ctl := _label(controls_text().replace("     ", "\n"), "")
		ctl.name = "ControlsText"
		pages["Controls"].add_child(ctl)
		for k in TOUCH_TABS:
			if pages[k].get_child_count() == 0:
				pages[k].add_child(_label("Nothing here yet", ""))
			_touch_sized(pages[k], min_h)
	# Keep the settings panels out of the ride's focus order. Shoulder
	# buttons can still open them directly from the ride card.
	var tabs := {}
	var show_tab := func(tab: String):
		if tab != "Game": build_settings.call()
		mode.ride = tab=="Game"
		for k in TOUCH_TABS:
			pages[k].visible = k == tab
			tabs[k].visible = not mode.ride
			tabs[k].set_pressed_no_signal(k == tab)
		tabs["Game"].set_meta("pad_skip", not mode.ride)  # LB / RB stay among the settings; B goes back to the ride
		resume.visible = mode.ride
		settings.visible = mode.ride
		vista_card.visible = mode.ride
		head.set_meta("folded_tabs",mode.ride)
		resize_head.call()
		fit.call()
		sc.scroll_vertical = 0
		if mode.ride:
			if pause_ui.has_meta("on_back"): pause_ui.remove_meta("on_back")
			if settings.is_inside_tree(): settings.grab_focus()
		else:
			pause_ui.set_meta("on_back",tabs["Game"].pressed.emit)
			tabs[tab].grab_focus()
	var group_btn := ButtonGroup.new()
	for k in TOUCH_TABS:
		var t := Button.new()
		t.name = k + "Tab"
		t.text = "Ride" if k=="Game" else k
		t.icon = ICONS.texture("arrow_left" if k=="Game" else TAB_ICONS[k], int(round(22.0 * dp)), ACCENT, INK if k=="Controls" else TEXT)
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
	settings.pressed.connect(show_tab.bind("World"))
	show_tab.call("Game")
	layout.add_child(sc)
	pause_opened.emit(v)
	add_child(pause_ui)
	resume.grab_focus()
	main.save_time()
	if view == null: build_settings.call()  # without a picture (a check, a cutscene behind it) at once
	else: _settings_next_picture(pause_ui, tools_b, build_settings)

func _settings_next_picture(card: Control, tools_b: Button, build: Callable):
	for i in 2: await get_tree().process_frame
	if is_instance_valid(card) and card == pause_ui: build.call()
	elif is_instance_valid(tools_b) and tools_b.get_parent() == null: tools_b.queue_free()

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

func open_store():
	if main == null or main.lifestyle == null or main.me() == null: return
	if pause_ui: close_pause()
	var busy: bool = main.has_method("busy") and main.busy(multiplayer.get_unique_id()) and not main.free_play()
	if busy or (main.world_missions and main.world_missions.arena and main.world_missions.arena.active()):
		main.msg = "Finish or leave the mini-game before visiting Reedy Rides."
		return
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex is Node and ex.get("photo") and ex.photo.has_method("exit"): ex.photo.exit(true)
	main.lifestyle.shop()

# --- loading---------------------------------------------------------------------------------------

# A single postcard stays resident for the load. No background texture swaps while riding.
# The world build blocks the main thread (~30 s) with no frames in between, so nothing here may depend on
# _process or on a CanvasItem redraw: every fact and dot is a Label laid out and drawn before the build, and
# the animation only changes their modulate (applied straight to the RenderingServer). _loading_tick runs
# from process_frame and, during the build, from SceneTree.node_added (every node the builder adds), at most
# 30 times a second, and presents a frame with RenderingServer.force_draw.
const FACT_S := 5.0      # seconds per fact
const FADE_S := 0.30     # fade through paper to keep consecutive facts readable
const SIGN_PAD := 36.0
const FACT_W := 760.0   # maximum width inside the postcard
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
var _bar: ColorRect
var load_frac := 0.0     # the bar's value (checks): main's World load_progress, never going back
var progress_src := Callable()  # when set (main.begin), the bar reads it instead of the world build
var load_changes := 0    # fact changes shown

static func _loading_fact(text: String) -> Label:
	var tip := Label.new()
	tip.theme_type_variation = "Tip"
	tip.text = text
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip.add_theme_color_override("font_color", PINE)
	tip.modulate.a = 0.
	return tip

func _layout_loading(screen: Control):
	var sign: Control = screen.get_node("Sign")
	var track: Control = sign.get_node("Progress")
	var percent: Label = sign.get_node("Percent")
	var inner := clampf(floorf(screen.size.x) - 2. * (SIGN_PAD + 22.), 476., FACT_W)
	var width := inner + 2. * SIGN_PAD
	var compact := inner < 585.
	for child in sign.get_node("Status").get_children():
		if child is Label: child.add_theme_font_size_override("font_size", 22 if compact else 28)
	percent.position.x = width - SIGN_PAD - percent.size.x
	track.size.x = inner
	_bar.size.x = inner * load_frac
	var height := 54.
	for tip in _facts:
		tip.size.x = inner
		# Keep a short word from sitting alone on the last line. Godot
		# measures this with the actual glyphs, language and fallback fonts.
		var lines := tip.get_line_count()
		if lines > 1:
			var narrow := inner * .5
			var wide := inner
			for i in 5:
				var probe := ceilf((narrow + wide) * .5)
				tip.size.x = probe
				if tip.get_line_count() > lines: narrow = probe
				else: wide = probe
			tip.size.x = wide
		height = maxf(height, tip.get_minimum_size().y)
	for tip in _facts:
		tip.position = Vector2(roundf((width - tip.size.x) * .5), 91.)
		tip.size.y = height
	sign.size = Vector2(width, 91. + height + 20.)
	var fit := minf(1., minf(screen.size.x / (width + 30.), screen.size.y / (sign.size.y + 72.)))
	sign.scale = Vector2.ONE * fit
	sign.position = Vector2((screen.size.x - width * fit) * .5, screen.size.y - (sign.size.y + 36.) * fit).round()

func show_loading() -> Control:
	if not has_node("DisplayPrefs"):
		add_child(DISPLAY.new())
	var c := Control.new()
	c.name = "Loading"
	c.theme = make_theme()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var art := TextureRect.new()
	art.name = "LoadingStill"
	_falls = load(FALLS_ART)
	art.texture = _falls
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	c.add_child(art)
	var sign := Panel.new()
	sign.name = "Sign"
	sign.size = Vector2(FACT_W + SIGN_PAD * 2., 176)
	var paper := _box(TEXT,Color("fffce9"),3,30,0,0)
	paper.shadow_color = Color(INK,.5)
	paper.shadow_offset = Vector2(0,5)
	paper.shadow_size = 9
	sign.add_theme_stylebox_override("panel",paper)
	c.add_child(sign)
	var status := HBoxContainer.new()
	status.name = "Status"
	status.position = Vector2(35,17)
	status.add_theme_constant_override("separation", 1)
	sign.add_child(status)
	var icon := TextureRect.new()
	icon.texture = ICONS.texture("bike",38,JADE,CORAL)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.custom_minimum_size.x = 50
	status.add_child(icon)
	_dots.clear()
	for i in 4:
		var d := Label.new()
		d.text = "  Loading Greenville" if i==0 else "."
		d.add_theme_font_override("font", UI_FONTS.heading())
		d.add_theme_font_size_override("font_size",28)
		d.add_theme_color_override("font_color",PINE)
		if i==0: d.name = "Text"
		else: _dots.append(d)
		status.add_child(d)
	var percent := Label.new()
	percent.name = "Percent"
	percent.position = Vector2(690,20)
	percent.size = Vector2(106,34)
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.add_theme_font_override("font", UI_FONTS.bold())
	percent.add_theme_font_size_override("font_size",24)
	percent.add_theme_color_override("font_color",JADE)
	sign.add_child(percent)
	var track := ColorRect.new()
	track.name = "Progress"
	track.color = PALETTE.OAT
	track.position = Vector2(36,72)
	track.size = Vector2(FACT_W,8)
	_bar = ColorRect.new()
	_bar.name = "Fill"
	_bar.color = JADE
	_bar.size = Vector2(0,8)
	track.add_child(_bar)
	sign.add_child(track)
	load_frac = 0.0
	# Size the card for its tallest wrapped fact before the first frame. Each
	# stays in the same rectangle during animation, including after a resize.
	_facts.clear()
	var seen := {}
	for n in 40:
		if _facts.size() >= FACTS: break
		var fact: String = main.loading_tip().strip_edges()
		if fact.is_empty() or seen.has(fact): continue
		seen[fact] = true
		var tip := _loading_fact(fact)
		tip.name = "Tip" if _facts.is_empty() else "Fact%d" % _facts.size()
		sign.add_child(tip)
		_facts.append(tip)
	add_child(c)
	var layout := _layout_loading.bind(c)
	c.resized.connect(layout)
	layout.call()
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
	var status: Label = _load.get_node_or_null("Sign/Status/Text")
	if status and main: status.text = "  " + main.loading_stage
	if not _facts.is_empty():
		var i := int(t / FACT_S) % _facts.size()
		var u := fmod(t, FACT_S)
		for k in _facts.size():
			var a := 0.0
			if k == i:
				var fade_in := 1.0 if t < FACT_S else clampf(u / FADE_S, 0.0, 1.0)
				a = minf(fade_in, clampf((FACT_S - u) / FADE_S, 0.0, 1.0))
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
		_bar.size = Vector2(_bar.get_parent().size.x * load_frac, 8)
		_load.get_node("Sign/Percent").text = "%d%%" % int(100 * load_frac)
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
	t += dt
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
	var shell := VBoxContainer.new()
	shell.name = "Shell"
	shell.add_theme_constant_override("separation", 8)
	panel.add_child(shell)
	var head := _label("Friends", "Heading")
	shell.add_child(head)
	var head_rule := _rule(240)
	shell.add_child(head_rule)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	shell.add_child(sc)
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
		var header_h := head.get_combined_minimum_size().y + head_rule.get_combined_minimum_size().y + 16.0
		sc.custom_minimum_size.y = maxf(0.0, minf(col.get_combined_minimum_size().y, view.y - 32.0 - style.get_minimum_size().y - header_h))
		var seats: GridContainer = col.get_node_or_null("Seats")
		if seats: seats.columns = 3 if panel.custom_minimum_size.x < 480.0 else 6
		var focused := get_viewport().gui_get_focus_owner()
		if focused and sc.is_ancestor_of(focused) and sc.scroll_vertical > 0: sc.ensure_control_visible.call_deferred(focused)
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
	# who is riding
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
		recover.disabled=not coop or not coop.active()
		col.add_child(recover)
		first = add if not add.disabled else null
		var cam := CheckButton.new()
		cam.name = "SharedCamera"
		cam.text = "Shared camera"
		cam.button_pressed = coop.shared if coop else false
		cam.toggled.connect(func(on): if coop: coop.set_shared(on))
		col.add_child(cam)
		var stack := CheckButton.new()
		stack.name = "Stacked"
		stack.text = "Split top and bottom"
		stack.button_pressed = coop.stacked_pref() if coop else false
		stack.toggled.connect(func(on): if coop: coop.set_stacked_pref(on))
		col.add_child(stack)
		note.call("Turn off Shared camera for split screen. Turn off Split top and bottom for side-by-side views. A solo human always has a close follow view.")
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
	else:
		(first if first else back).grab_focus.call_deferred()
		var sc_top := friends_ui.find_child("Scroll", true, false) as ScrollContainer
		if sc_top: (func(): if is_instance_valid(sc_top): sc_top.scroll_vertical = 0).call_deferred()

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
