# The in-game HUD, in the menus.gd theme (Source Sans 3 small caps, cream on warm near-black, gold accent;
# rounded corners, 1 px warm borders, soft shadows; nothing square and flat):
#   top left   a card: coin glyph (drawn) + Rabbit Bucks (a "+N" drifts up on a gain), the wheels in small
#              caps, the place name, and status rows (plane gauges, a delivery's distance / time). b35: it fades
#              out CARD_HOLD s after its last change (bucks, ride, place, buffs); live status rows keep it up
#   top centre the compass strip on touch devices, only while a delivery target exists (b35)
#              and the place banner: the park / neighbourhood name in small caps, faded in on change
#   centre     stamina / jetpack fuel as a thin gold arc beside the rider, only while it is not full
#   bottom     the last message as a toast, and the interaction prompt as a rounded pill with the binding's
#              glyph: a key cap "F" (keyboard), an "X" pad button (gamepad), a fingertip (touch)
# Safe-area insets on phones (DisplayServer.get_display_safe_area). Photo mode hides it (content.gd hides
# main's CanvasLayers); resting (bench, hammock, bus, parked) fades it out after 4 s without input.
# main.gd hooks it with one line: add_child(HUD.new(self)). It reads main.save / msg / me() / hud_prompt (or
# the legacy HUD label's text) each frame and owns the touch controls (ui/touch_controls.gd).
# It also merges the menus theme into the default theme once, so every unthemed Control in the game (shop,
# travel list, dialogue buttons) draws in the same style instead of Godot's grey squares.
extends CanvasLayer

const MENUS = preload("res://ui/menus.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const MINIMAP = preload("res://ui/minimap.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const SLOTS = preload("res://ui/slot_info.gd")
const INK := MENUS.INK
const TEXT := MENUS.TEXT
const ACCENT := MENUS.ACCENT
const GOLD := MENUS.GOLD
const IDLE_HIDE := 4.0
const MODE_NAME := {"walk": "On foot", "bike": "Bike", "ebike": "E-bike", "skates": "Skates", "trishaw": "Trishaw", "jetpack": "Jetpack", "plane": "Plane"}

var main: Node
var root: Control
var card: PanelContainer
var bucks_l: Label
var mode_l: Label
var place_l: Label
var info_l: Label
var banner: Control
var banner_l: Label
var boundary_card: PanelContainer
var boundary_detail: Label
var toast: PanelContainer
var toast_l: Label
var prompt: PanelContainer
var prompt_l: Label
var glyph: Control
var gauges: Control
var coin: Control
var touch: Control            # ui/touch_controls.gd, or null
var minimap: Control
var clock: PanelContainer      # b47: small in-game time pill, top-right under the minimap
var clock_l: Label
var device := "kb"            # last input: kb / pad / touch
var place := ""
var _place_t := 0.0
var _banner_t := 99.0
var _msg := ""
var _msg_t := 99.0
var _bucks := -1
var _gain := 0
var _gain_t := 99.0
var _idle := 0.0
var _fade := 1.0
var _stam_show := 9.0         # seconds since the gauge was last needed
var _prompt_text := ""
var polys := []               # [name, Rect2 bbox, [PackedVector2Array rings], rank] parks then neighbourhoods
static var _themed := false

func _init(m: Node = null, force_touch := false):
	main = m
	name = "HUD"
	layer = 2
	_force_touch = force_touch

var _force_touch := false

func refresh_preferences():
	if minimap:
		var prefs: Dictionary = MENUS.DISPLAY.read()
		minimap.enabled = bool(prefs.get("minimap", not TOUCH.wanted()))  # off by default on phones (Bennett)
		minimap.visible = minimap.enabled
		minimap.rotate_map = bool(prefs.get("minimap_rotate", false))
		minimap.queue_redraw()

static func theme_everything():
	if _themed:
		return
	_themed = true
	var th := MENUS.make_theme()
	_extend(th)
	ThemeDB.get_default_theme().merge_with(th)

# Types the menus theme leaves at Godot's defaults: scroll bars, item lists, progress bars, panels, text.
static func _extend(th: Theme):
	var clear := StyleBoxEmpty.new()
	var grab := MENUS._box(Color(ACCENT, 0.55), Color(0, 0, 0, 0), 0, 4, 0, 0)
	var grab_hi := MENUS._box(Color(GOLD, 0.8), Color(0, 0, 0, 0), 0, 4, 0, 0)
	var track := MENUS._box(Color(TEXT, 0.08), Color(0, 0, 0, 0), 0, 4, 3, 3)
	for ty in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", ty, track)
		th.set_stylebox("scroll_focus", ty, track)
		th.set_stylebox("grabber", ty, grab)
		th.set_stylebox("grabber_highlight", ty, grab_hi)
		th.set_stylebox("grabber_pressed", ty, grab_hi)
	th.set_stylebox("panel", "ItemList", MENUS._box(Color(INK, 0.5), Color(ACCENT, 0.2), 1, 8, 6, 6))
	th.set_stylebox("focus", "ItemList", clear)
	th.set_stylebox("hovered", "ItemList", MENUS._box(Color(0.3, 0.2, 0.12, 0.6), Color(0, 0, 0, 0), 0, 5, 6, 3))
	th.set_stylebox("selected", "ItemList", MENUS._box(Color(0.46, 0.31, 0.17, 0.8), Color(0, 0, 0, 0), 0, 5, 6, 3))
	th.set_stylebox("selected_focus", "ItemList", MENUS._box(Color(0.46, 0.31, 0.17, 0.8), Color(ACCENT, 0.6), 1, 5, 6, 3))
	th.set_color("font_color", "ItemList", TEXT)
	th.set_color("font_hovered_color", "ItemList", GOLD)
	th.set_color("font_selected_color", "ItemList", Color(1, 0.95, 0.86))
	th.set_stylebox("background", "ProgressBar", MENUS._box(Color(INK, 0.55), Color(ACCENT, 0.25), 1, 6, 0, 0))
	th.set_stylebox("fill", "ProgressBar", MENUS._box(Color(ACCENT, 0.9), Color(0, 0, 0, 0), 0, 6, 0, 0))
	th.set_stylebox("panel", "Panel", MENUS._box(Color(INK, 0.8), Color(ACCENT, 0.3), 1, 10))
	th.set_stylebox("normal", "RichTextLabel", clear)
	th.set_color("default_color", "RichTextLabel", TEXT)
	# HUD text for other systems: `label.theme_type_variation = "HudPill"` (cream Source Sans on the warm brown pill,
	# 1 px gold border, 14 x 7 px padding) or "HudPillCaps" (the same in gold small caps). Hide the label when its
	# text is empty: a Label draws its pill regardless.
	var pill := MENUS._box(Color(INK, 0.72), Color(ACCENT, 0.4), 1, 14, 14, 7)
	pill.shadow_color = Color(0, 0, 0, 0.26)
	pill.shadow_size = 8
	pill.shadow_offset = Vector2(0, 2)
	for v in ["HudPill", "HudPillCaps"]:
		th.set_type_variation(v, "Label")
		th.set_stylebox("normal", v, pill)
		th.set_color("font_color", v, TEXT if v == "HudPill" else ACCENT)
		th.set_font_size("font_size", v, 17 if v == "HudPill" else 15)
		th.set_constant("shadow_outline_size", v, 0)
	th.set_font("font", "HudPillCaps", th.get_font("font", "SmallCaps"))

# Safe-area margins [left, top, right, bottom] in the viewport's (design) units. Phones only: on a desktop
# the "safe area" is the usable screen minus the dock / taskbar, which has nothing to do with our window.
static func safe_insets(vp: Viewport) -> Array:
	if not OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return [0.0, 0.0, 0.0, 0.0]
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var win := Vector2(DisplayServer.window_get_size())
	if win.x <= 0 or safe.size.x <= 0:
		return [0.0, 0.0, 0.0, 0.0]
	var k: Vector2 = vp.get_visible_rect().size / win  # window px -> design units
	var pos := Vector2(DisplayServer.window_get_position())
	var l := maxf(0.0, safe.position.x - pos.x) * k.x
	var t := maxf(0.0, safe.position.y - pos.y) * k.y
	var r := maxf(0.0, pos.x + win.x - safe.end.x) * k.x
	var b := maxf(0.0, pos.y + win.y - safe.end.y) * k.y
	return [l, t, r, b]

func _ready():
	theme_everything()
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "Root"
	root.theme = MENUS.make_theme()
	_extend(root.theme)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	gauges = Control.new()
	gauges.name = "Gauges"
	gauges.set_anchors_preset(Control.PRESET_FULL_RECT)
	gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauges.draw.connect(_draw_gauges)
	root.add_child(gauges)
	minimap = MINIMAP.new(main)
	root.add_child(minimap)
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.offset_left = -220
	minimap.offset_right = -20
	minimap.offset_top = 90
	minimap.offset_bottom = 304
	refresh_preferences()
	_build_card()
	_build_banner()
	_build_boundary()
	_build_bottom()
	_build_hops()
	_build_card_title()
	_build_clock()
	if _force_touch or TOUCH.wanted():
		touch = TOUCH.new()
		add_child(touch)
		device = "touch"
	_layout()
	get_viewport().size_changed.connect(_layout)
	_legacy()
	# b39: one arbiter places every transient panel so none draws over another (ui/ui_layout.gd)
	add_child(LAYOUT.new(main, self))
	LAYOUT.add(card, "tl", 0, {"reserve": true})
	LAYOUT.add(minimap, "tr", 0, {"reserve": true})
	LAYOUT.add(clock, "tr", 1, {"reserve": true})
	LAYOUT.add(boundary_card, "tc", 0)
	LAYOUT.add(prompt, "bc", 0)
	LAYOUT.add(toast, "bc", 1)
	LAYOUT.add(hops, "bc", 2)  # b40 MOVE: the ear-hop icons, above the prompt and the toast
	LAYOUT.add(tcard, "tc", 3)
	# b39 per-slot looks: a save from before them adopts the old global look once, so later changes stay in their slot
	if main and main.get("save") is Dictionary and not (main.save.get("appearance") is Dictionary):
		main.save["appearance"] = load("res://player/player.gd").saved_look(main.save)
	if main and main.get("content") and main.content:
		_index_places(main.content.places)

func _pill(r := 18, a := 0.74) -> StyleBoxFlat:
	var sb := MENUS._box(Color(INK, a), Color(ACCENT, 0.4), 1, r, 16, 7)
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 2)
	return sb

func _caps(size: int, col: Color) -> Label:
	var l := Label.new()
	l.theme_type_variation = "SmallCaps"
	l.uppercase = true  # b93: every HUD small-caps line in caps (the clock read "3:00 pm" beside "ON FOOT")
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_card():
	card = PanelContainer.new()
	card.name = "Card"
	var sb := _pill(12, 0.62)
	sb.content_margin_left = 14
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 9
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin = Control.new()
	coin.name = "Coin"
	coin.custom_minimum_size = Vector2(22, 22)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.draw.connect(func(): coin_glyph(coin, coin.size / 2, 10.0, 1.0 + 0.25 * maxf(0.0, 1.0 - _gain_t * 3.0)))
	row.add_child(coin)
	bucks_l = Label.new()
	bucks_l.name = "Bucks"
	bucks_l.add_theme_font_override("font", MENUS._face(MENUS.SOURCE_SANS, {"wght": 640}))
	bucks_l.add_theme_font_size_override("font_size", 22)
	bucks_l.add_theme_color_override("font_color", TEXT)
	row.add_child(bucks_l)
	mode_l = _caps(15, ACCENT)
	mode_l.name = "Mode"
	mode_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sp := Control.new()
	sp.custom_minimum_size.x = 4
	row.add_child(sp)
	row.add_child(mode_l)
	v.add_child(row)
	place_l = _caps(15, Color(TEXT, 0.82))
	place_l.name = "Place"
	v.add_child(place_l)
	info_l = Label.new()
	info_l.name = "Info"
	info_l.add_theme_font_size_override("font_size", 15)
	info_l.add_theme_color_override("font_color", Color(TEXT, 0.9))
	info_l.visible = false
	v.add_child(info_l)
	# b32 timed buffs (snack vendors, restaurants): one small-caps row each, effect and time left
	buffs_l = Label.new()
	buffs_l.name = "Buffs"
	buffs_l.add_theme_font_size_override("font_size", 15)
	buffs_l.add_theme_color_override("font_color", Color("ffd99a"))
	buffs_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buffs_l.visible = false
	v.add_child(buffs_l)
	card.add_child(v)
	root.add_child(card)

func _build_banner():
	banner = Control.new()
	banner.name = "Banner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	banner_l = _caps(22, TEXT)
	banner_l.name = "Text"
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_l.add_theme_constant_override("shadow_outline_size", 8)
	banner_l.add_theme_color_override("font_shadow_color", Color(INK, 0.55))
	banner.add_child(banner_l)
	banner.draw.connect(func():  # gold rules either side, fading outward
		var w := banner_l.get_minimum_size().x
		var y := banner_l.position.y + banner_l.size.y * 0.55
		var cx := banner.size.x / 2
		for sgn in [-1.0, 1.0]:
			for i in 12:
				var a: float = cx + sgn * (w / 2 + 14 + i * 6)
				banner.draw_line(Vector2(a, y), Vector2(a + sgn * 6, y), Color(ACCENT, 0.8 * (1.0 - i / 12.0)), 1.0))
	root.add_child(banner)

func _build_boundary():
	boundary_card = PanelContainer.new()
	boundary_card.name = "GreenvilleBoundary"
	boundary_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _pill(14, 0.86)
	sb.border_color = Color("#D5A85F")
	boundary_card.add_theme_stylebox_override("panel", sb)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var title := _caps(22, TEXT)
	title.text = "GREENVILLE ENDS HERE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	boundary_detail = _caps(15, Color("#E6C788"))
	boundary_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(boundary_detail)
	boundary_card.add_child(column)
	boundary_card.modulate.a = 0.0
	boundary_card.visible = false
	root.add_child(boundary_card)

func _build_bottom():
	toast = PanelContainer.new()
	toast.name = "Toast"
	toast.add_theme_stylebox_override("panel", _pill(16, 0.66))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	toast_l = Label.new()
	toast_l.add_theme_font_size_override("font_size", 17)
	toast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	toast.add_child(toast_l)
	root.add_child(toast)
	prompt = PanelContainer.new()
	prompt.name = "Prompt"
	var ps := _pill(20, 0.8)
	ps.border_color = Color(ACCENT, 0.75)
	ps.content_margin_left = 8
	ps.content_margin_right = 18
	prompt.add_theme_stylebox_override("panel", ps)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph = Control.new()
	glyph.name = "Glyph"
	glyph.custom_minimum_size = Vector2(30, 30)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(func(): key_glyph(glyph, glyph.size / 2, device))
	h.add_child(glyph)
	prompt_l = Label.new()
	prompt_l.name = "Text"
	prompt_l.add_theme_font_override("font", MENUS._face(MENUS.SOURCE_SANS, {"wght": 580}, 1))
	prompt_l.add_theme_font_size_override("font_size", 18)
	prompt_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(prompt_l)
	prompt.add_child(h)
	root.add_child(prompt)

# Positions from the safe area (the touch buttons own the bottom corners on phones).
func _build_clock():
	clock = PanelContainer.new()
	clock.name = "Clock"
	var sb := _pill(10, 0.42)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	sb.shadow_size = 4
	clock.add_theme_stylebox_override("panel", sb)
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock.modulate.a = 0.85
	clock_l = _caps(16, Color(TEXT, 0.92))  # b93: 14 px small caps read ~10 px on a phone / Deck
	clock_l.name = "Time"
	clock.add_child(clock_l)
	root.add_child(clock)

# "6:40 pm", in 10-minute steps so the label does not tick every frame.
static func clock_text(h: float) -> String:
	var m := int(fposmod(h, 24.0) * 6.0) * 10
	var hh := (m / 60) % 24
	return "%d:%02d %s" % [12 if hh % 12 == 0 else hh % 12, m % 60, "am" if hh < 12 else "pm"]

func _tick_clock():
	var t := clock_text(float(main.hour)) if main.get("hour") != null else ""
	clock.visible = t != ""
	if clock_l.text != t:
		clock_l.text = t
		clock.reset_size()

# b48 LOCAL CO-OP: in split screen the HUD lives in player 1's view (coop/coop.gd sets the rect; empty: the whole screen).
# ui/ui_layout.gd places the transient panels inside it too.
# b51 (Bennett, co-op on a TV): while split, the HUD covers the whole screen at the co-op HUD size (coop.gd hud_scale,
# Pause > Friends), player 1's card in player 1's outer corner, one compact minimap (every rider on it) and the clock at
# the centre where the views meet, prompts in player 1's view (ui_layout.gd places them inside `area`).
var area := Rect2()
var _area_k := 1.0
func set_area(r: Rect2):
	if root == null: return
	var k: float = main.coop.hud_scale() if r.has_area() and main and main.get("coop") != null else 1.0
	if r == area and is_equal_approx(k, _area_k): return
	area = r
	_area_k = k
	if r.has_area():
		root.set_anchors_preset(Control.PRESET_TOP_LEFT)
		root.position = Vector2.ZERO
		root.scale = Vector2(k, k)
		root.size = root.get_viewport_rect().size / k
	else:
		root.scale = Vector2.ONE
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout()

func view_size() -> Vector2:
	return root.size if area.has_area() else root.get_viewport_rect().size

func _layout():
	var ins := safe_insets(get_viewport())
	var s := view_size()
	var split := area.has_area()
	if minimap:
		minimap.scale = Vector2.ONE * (0.8 if split else 1.0)
		minimap.position = (s * 0.5 - Vector2(100, 100) * 0.8) if split else Vector2(s.x - ins[2] - 218, ins[1] + (86.0 if touch else 24.0))
		LAYOUT.set_region(minimap, "free" if split else "tr")
	if clock:
		LAYOUT.set_region(clock, "free" if split else "tr")
		if split: clock.position = Vector2(s.x * 0.5 - clock.get_combined_minimum_size().x * 0.5, s.y * 0.5 + 100.0 * 0.8 + 4.0)
	card.position = Vector2(ins[0] + 18, ins[1] + 16)
	var top: float = ins[1] + (58.0 if touch else 22.0)
	banner.position = Vector2(0, top)
	banner.size = Vector2(s.x, 40)
	banner_l.position = Vector2(0, 0)
	banner_l.size = Vector2(s.x, 32)
	boundary_card.position = Vector2(maxf(ins[0] + 18.0, (s.x - 380.0) * 0.5), ins[1] + (178.0 if touch else 142.0))
	boundary_card.size = Vector2(minf(380.0, s.x - ins[0] - ins[2] - 36.0), 0.0)
	_bottom_y = s.y - ins[3] - (34.0 if touch else 30.0)
	gauges.queue_redraw()

var _bottom_y := 690.0

func _center_bottom(c: Control, y: float):
	var sz := c.get_combined_minimum_size()
	c.size = sz
	c.position = Vector2((view_size().x - sz.x) / 2, y - sz.y)

# Before main.gd hands its HUD over: keep main's Label / ProgressBars as data only (invisible) and drop the
# old square touch buttons + stick (touch_controls.gd replaces them).
func _legacy():
	if main == null:
		return
	if main.get("hud") is Label:
		main.hud.modulate.a = 0.0
	for b in main.get("bars").values() if main.get("bars") is Dictionary else []:
		b.modulate.a = 0.0
	var ui: Node = main.hud.get_parent() if main.get("hud") is Label else null
	if ui:
		for c in ui.get_children():
			if (c is Button and c.text in ["Use", "Sprint", "Jump", "Map", "Mode"] and c.custom_minimum_size == Vector2(120, 120)) or (c.get_script() == null and c.has_method("_gui_input") and c.get_class() == "Control" and "knob" in c):
				c.queue_free()

# Parks (their rings) before neighbourhoods: the most specific name wins.
func _index_places(pl: Dictionary):
	for k in [["parks", "display"], ["neighborhoods", "name"]]:
		for e in pl.get(k[0], []):
			var rings := []
			var bb := Rect2()
			for ring in e.get("rings", []):
				var pts := PackedVector2Array(ring.map(func(q): return Vector2(q[0], q[1])))
				rings.append(pts)
				for q in pts:
					bb = Rect2(q, Vector2.ZERO) if bb.size == Vector2.ZERO and bb.position == Vector2.ZERO else bb.expand(q)
			if rings:
				polys.append([e.get(k[1], e.get("name", "")), bb, rings])

func place_at(xz: Vector2) -> String:
	for e in polys:
		if e[1].has_point(xz):
			for r in e[2]:
				if Geometry2D.is_point_in_polygon(xz, r):
					return e[0]
	return ""

func _input(e: InputEvent):
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		device = "touch"
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		device = "pad"
	elif (e is InputEventKey or e is InputEventMouseButton) and e.device != InputEvent.DEVICE_ID_EMULATION and not (touch and e is InputEventMouseButton):
		device = "kb"
	if not (e is InputEventMouseMotion and e.relative.length() < 2.0):
		_idle = 0.0

# The prompt / status lines: main.hud_prompt when main.gd provides it, else the legacy label minus the
# first line (bucks, mode) and minus main.msg.
func _extra() -> String:
	if main.get("hud_prompt") != null:
		return main.hud_prompt
	if not (main.get("hud") is Label):
		return ""
	var t: String = main.hud.text
	var rest := t.substr(t.find("\n") + 1) if t.find("\n") >= 0 else ""
	return rest.substr(String(main.msg).length()) if rest.begins_with(main.msg) else rest

# "Photo op! Press F / X / Use", "F: fast travel", "Passenger waiting: F to pick up" -> the action words.
static func prompt_words(line: String) -> String:
	var s := line.strip_edges()
	for k in [" Press F / X / Use", "Press F / X / Use", " (F / X / Use)", " F / X / Use"]:
		s = s.replace(k, "")
	if _re_words == null:
		_re_words = RegEx.create_from_string("^(.*?)\\bF(?::| to| for| -)\\s+(.*)$")
	var m := _re_words.search(s)
	if m:
		var head := m.get_string(1).strip_edges()
		var tail := m.get_string(2).strip_edges()
		s = (head + " " + tail).strip_edges() if head else tail
	return s.left(1).to_upper() + s.substr(1)

static var _re_words: RegEx
static var _re_prompt: RegEx
static func is_prompt(line: String) -> bool:
	if _re_prompt == null:
		_re_prompt = RegEx.create_from_string("\\bF(?::| to| for| / X|\\b)")
	return _re_prompt.search(line) != null and not line.begins_with("Plane:") and not line.begins_with("Delivery:")

var _raw_extra := "\u0001"
var _mode := ""
var _heading := 999.0
var _radar_timer := 0.0
var _radar_text := ""
var _guide_was_visible := false
var buffs_l: Label
var _buff_t := 0.0

func _update_buffs(dt: float):
	_buff_t -= dt
	if _buff_t > 0.0: return
	_buff_t = 0.25
	var prog = main.lifestyle.get("progression") if main.get("lifestyle") and main.lifestyle else null
	var rows: Array = prog.buff_rows() if prog else []
	var lines := PackedStringArray()
	for r in rows:
		lines.append("%s · %s · %s" % [r.name, r.effect, prog.clock_text(r.left)])
	var t := "\n".join(lines)
	if t != buffs_l.text:
		buffs_l.text = t
		buffs_l.visible = t != ""
		_resize_card()
		_card_wake = 0.0

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"hud", Time.get_ticks_usec() - _pt)

func _process_body(dt: float):
	if main == null or not is_instance_valid(main):
		return
	var p: Node3D = main.me() if main.has_method("me") else null
	var ex = _explore()
	var photo: bool = (main.get("content") != null and main.content != null and main.content.get("photo_cam") != null) or (ex != null and ex.photo != null and ex.photo.active)
	var modal: bool = ControllerUI.blocks_gameplay() or (main.get("map") != null and main.map.visible) or (main.menus != null and (main.menus.pause_ui != null or main.menus.title_ui != null))
	visible = p != null and not photo and main.menus != null and main.menus.title_ui == null and not get_tree().root.has_meta("srs_capture")
	if p != null: SLOTS.count_play(main, dt)  # b39: play time for the slot list
	if not visible:
		return
	_tick_clock()
	var party := main.get_node_or_null("Party")
	var competing: bool = party != null and party.engaged()
	root.visible = not modal and not competing and (not main.lifestyle or main.lifestyle.concert_return.is_empty())
	if touch:
		touch.visible = not modal
	if competing:
		return
	# resting: fade out after 4 s without input; any input brings it back
	var resting: bool = p.get("parked") == true or (ex != null and ex.sit != null and ex.sit.get("seated") == true) \
		or (main.content != null and (main.content.get("sitting") == true or not main.content.get("hammock").is_empty()))
	_idle += dt
	var want := 0.0 if resting and _idle > IDLE_HIDE and main.boundary_notice_alpha < 0.01 else 1.0
	if _fade != want:
		_fade = move_toward(_fade, want, dt * (1.2 if want < _fade else 4.0))
		root.modulate.a = _fade
	boundary_card.modulate.a = main.boundary_notice_alpha
	boundary_card.visible = main.boundary_notice_alpha > 0.01
	if boundary_card.visible and boundary_detail.text != main.boundary_notice_text:
		boundary_detail.text = main.boundary_notice_text
	if boundary_card.visible:
		# The focus warning takes priority over a recently opened place card.
		_card_t = 99.0
		tcard.visible = false
		tcard.modulate.a = 0.0
		_banner_t = 99.0
		banner.modulate.a = 0.0
		_yield_column(1.0)
	# bucks (text only on change), gain pulse
	var b: int = int(main.save.get("bucks", 0))
	if b != _bucks:
		if _bucks >= 0 and b > _bucks:
			_gain = b - _bucks
			_gain_s = "+%d" % _gain
			_gain_t = 0.0
		_bucks = b
		bucks_l.text = str(b)
		_card_wake = 0.0
	if _gain_t < 1.7:
		_gain_t += dt
		coin.queue_redraw()
		gauges.queue_redraw()
	if p.mode != _mode:
		_mode = p.mode
		mode_l.text = MODE_NAME.get(p.mode, p.mode.capitalize()).to_upper()
		_resize_card()
		_card_wake = 0.0
	# place: checked twice a second; the banner fades in on a change
	_place_t -= dt
	if _place_t <= 0.0:
		_place_t = 0.5
		var np := place_at(Vector2(p.global_position.x, p.global_position.z))
		var life = main.get("lifestyle")
		var indoors: bool = life != null and bool(life.get("inside"))
		if indoors:  # b36 (HOME): an interior sits at the city origin; name the room, not "Falls Park"
			var cur = life.get("current")
			np = str(cur.get("name", "Indoors")) if cur is Dictionary else "Indoors"
			if np == "Your cottage": np += " · " + preload("res://home/home.gd").HOOD  # b40 HOME: cottage on Pinckney St
		if minimap: minimap.visible = minimap.enabled and not indoors
		if np != place or place_l.text == "":
			if np != "" and np != place and _card_t > CARD_S + 1.0 and not indoors:
				main.get_node("InfoCards").remember("area:"+np,np,"Explore the neighborhood and meet its people.")
				_banner_t = 99.0
			place = np
			place_l.text = place.to_upper() if place else "GREENVILLE"
			_resize_card()
			_card_wake = 0.0
	if _banner_t < 6.0:
		_banner_t += dt
		banner.modulate.a = clampf(_banner_t / 0.7, 0.0, 1.0) * clampf((5.0 - _banner_t) / 1.2, 0.0, 1.0)
	if _card_t < CARD_S + 1.0:  # title card: fade in 0.35 s, hold, fade out 0.6 s
		_card_t += dt
		tcard.modulate.a = clampf(_card_t / 0.35, 0.0, 1.0) * clampf((CARD_S + 0.6 - _card_t) / 0.6, 0.0, 1.0)
		tcard.visible = tcard.modulate.a > 0.01
		_yield_column(1.0 - tcard.modulate.a)
	if mission_priority():
		_card_t = 99.0
		_banner_t = 99.0
		tcard.visible = false
		tcard.modulate.a = 0
		banner.modulate.a = 0
		_yield_column(1.0)
	# message toast
	var m: String = preload("res://ui/input_prompts.gd").adapt(main.msg)
	if preload("res://ui/input_prompts.gd").pad(): m = m.replace("F to", "X to").replace("F for", "X for").replace("F:", "X:").replace("(J", "(D-pad up").replace("(P)", "(RB)")
	if m != _msg:
		_msg = m
		_msg_t = 0.0 if m != "" else 99.0
		toast_l.text = m.replace("\n", "   ")
		if m == "":
			toast.visible = false
			toast.modulate.a = 0.0
		_place_bottom()
	if _msg_t < 7.0:
		_msg_t += dt
		toast.modulate.a = clampf(_msg_t / 0.35, 0.0, 1.0) * clampf((6.0 - _msg_t) / 1.0, 0.0, 1.0)
		var tv := toast.modulate.a > 0.01 and _msg != ""
		if tv != toast.visible:
			toast.visible = tv
			_place_bottom()
	_update_buffs(dt)
	_tick_hops(dt, p)
	_tick_card(dt)
	# prompt pill + status rows: re-parsed only when main's text changes
	_radar_timer -= dt
	if _radar_timer <= 0:
		_radar_timer = 0.5
		_radar_text = main.lifestyle.rabbit_tokens.nearest_hint(p.global_position) if "perk_rabbit_radar" in main.save.get("owned", []) and main.lifestyle and main.lifestyle.rabbit_tokens else ""
	var main_raw := _extra()
	if _radar_text != "": main_raw += "\n" + _radar_text
	var lp := _lore_prompt()
	if main_raw != _raw_extra or lp != _raw_lore:  # compose only on a change (no per-frame strings)
		_raw_extra = main_raw
		_raw_lore = lp
		var raw := main_raw + "\n" + lp if main_raw != "" and lp != "" else (main_raw if lp == "" else lp)
		var pr := ""
		var info := PackedStringArray()
		for line in raw.split("\n", false):
			if pr == "" and is_prompt(line):
				pr = prompt_words(line)
			elif line.strip_edges() != "":
				info.append(line.strip_edges())
		var it := "\n".join(info)
		if it != info_l.text:
			info_l.text = it
			info_l.visible = it != ""
			_resize_card()
		if pr != _prompt_text:
			_prompt_text = pr
			prompt_l.text = pr
			prompt.visible = pr != ""
			glyph.queue_redraw()
			_place_bottom()
	if device != _glyph_dev:
		_glyph_dev = device
		glyph.queue_redraw()
	var guide_visible: bool = main.lifestyle != null and main.lifestyle.guide != null and main.lifestyle.guide.panel.visible
	if guide_visible != _guide_was_visible:
		_guide_was_visible = guide_visible
		gauges.queue_redraw()
	# gauges: redraw while the stamina / fuel arc shows or fades, and when the compass heading moves
	var v := -1.0
	if p.mode in ["walk", "bike", "ebike", "skates", "scooter", "cargo_bike", "trishaw"]:  # sprint on wheels too (world-content round)
		v = p.stamina
	elif p.mode == "jetpack" and not p.free_play:
		v = p.fuel
	if v >= 0.0 and (v < 0.995 or p.get("sprinting")):
		_stam_show = 0.0
	if _stam_show < 1.6:
		_stam_show += dt
		gauges.queue_redraw()
	if touch:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var f := -cam.global_transform.basis.z
			var hd := rad_to_deg(atan2(f.x, -f.z))
			if absf(wrapf(hd - _heading, -180.0, 180.0)) > 0.25 or main.get("target") != null:
				_heading = hd
				gauges.queue_redraw()

var _gain_s := ""
# b35 (A Short Hike HUD): the top-left card (bucks, ride, place, buffs) shows for CARD_HOLD s after any of them changes,
# then fades away; it stays while it carries live status rows (plane gauges, a delivery's distance / time).
const CARD_HOLD := 6.0
var _card_wake := 0.0
var _card_a := 1.0
func _tick_card(dt: float):
	_card_wake += dt
	var want := 1.0 if _card_wake < CARD_HOLD or info_l.visible else 0.0
	if _card_a != want:
		_card_a = move_toward(_card_a, want, dt / (0.3 if want > _card_a else 0.9))
		card.modulate.a = _card_a

# Other systems can bring the card back for a moment (e.g. after a purchase or on opening the pause menu).
func wake_card():
	_card_wake = 0.0
var _raw_lore := ""
# Title card ("Now entering ...", a park discovery, an event announcement): a Fraunces title over a small-caps line on
# a soft scrim, top centre, CARD_S seconds; the place banner stays down while it shows.
const CARD_S := 2.0
var tcard: PanelContainer
var tcard_title: Label
var tcard_line: Label
var _card_t := 99.0

func mission_priority() -> bool:
	return main.content != null and (not main.free_play() or not main.save.get("quests", {}).is_empty())

func show_card(title: String, line := ""):
	if main.has_node("InfoCards"):
		main.get_node("InfoCards").remember("place:"+title,title,line)
	_card_t=99.0
	tcard.hide()

func _build_card_title():
	tcard = PanelContainer.new()
	tcard.name = "TitleCard"
	var sb := MENUS._box(Color(INK, 0.5), Color(ACCENT, 0.22), 1, 18, 30, 12)
	sb.shadow_color = Color(INK, 0.35)
	sb.shadow_size = 26
	tcard.add_theme_stylebox_override("panel", sb)
	tcard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcard.modulate.a = 0.0
	tcard.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcard_title = Label.new()
	tcard_title.theme_type_variation = "Heading"
	tcard_title.add_theme_font_size_override("font_size", 32)
	tcard_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tcard_title)
	tcard_line = _caps(15, ACCENT)
	tcard_line.add_theme_font_override("font", MENUS._face(MENUS.SOURCE_SANS, {"wght": 640}, 2, {"c2sc": 1}))
	tcard_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tcard_line.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(tcard_line)
	tcard.add_child(v)
	root.add_child(tcard)

# Other systems' top-left pills (the Three Parks Loop line, the event line) step aside while the card shows.
var _column: Array = []
func _yield_column(a: float):
	if _column.is_empty():
		for path in ["/root/Interact", "/root/Events"]:
			var n := get_node_or_null(path)
			if n and n.get("hud") is Label:
				_column.append(n.hud)
	for l in _column:
		if is_instance_valid(l):
			l.modulate.a = a

var _lore: Node
func _lore_prompt() -> String:
	if _lore == null:
		var ev := get_node_or_null("/root/Events")
		_lore = ev.get("lore") if ev else null
		if _lore == null:
			return ""
	return _lore.prompt.text if is_instance_valid(_lore) and _lore.get("prompt") else ""
var _ix: Node

# interact/explore.gd (photo mode, sit and watch), when that system is present.
func _explore():
	if _ix == null:
		_ix = get_node_or_null("/root/Interact")
	var ex = _ix.get("explore") if _ix else null
	return ex if ex is Node else null
var _glyph_dev := ""

func _resize_card():
	card.reset_size()

func _place_bottom():
	var y := _bottom_y
	if prompt.visible:
		_center_bottom(prompt, y)
		y -= prompt.get_combined_minimum_size().y + 10
	if toast.visible:
		_center_bottom(toast, y)

# --- b40 MOVE: Swamp Rabbit ear hops ---------------------------------------------------------------------
# Bennett: no ears on the rider; small ear icons for the hops instead, only while airborne during ear hopping. They
# fade in on the first midair hop and out on landing: one pair of rabbit ears per hop the rider owns, in a gentle arc
# at the bottom centre (placed by the b39 arbiter, so never over the prompt, a toast or the touch buttons). Spent hops
# dim from the right. Icons only: never a number (the hop limit is never stated in words).
const HOP_W := 17.0     # px per icon
const HOP_GAP := 5.0
const HOP_H := 32.0
const HOP_ARC := 7.0    # px the ends of the row sit below its middle
const HOP_IN := 9.0     # fade rates /s
const HOP_OUT := 3.5
var hops: Control
var _hop_a := 0.0
var _hop_n := 0         # icons (the hops the rider owns)
var _hop_used := 0
var _hop_pop := 0.0     # s since the last hop (a small pop on the icon just spent)

func _build_hops():
	hops = Control.new()
	hops.name = "EarHops"
	hops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hops.visible = false
	hops.modulate.a = 0.0
	hops.draw.connect(_draw_hops)
	root.add_child(hops)

func _tick_hops(dt: float, p: Node):
	var n: int = int(p.get("air_hops_max")) if p.get("air_hops_max") != null else 0
	var used: int = int(p.get("air_hops_used")) if p.get("air_hops_used") != null else 0
	var air: bool = p.has_method("grounded") and not p.grounded()
	var want := 1.0 if n > 0 and used > 0 and air else 0.0
	if used != _hop_used and (want > 0.0 or _hop_a <= 0.01):  # landing: the row fades out as it was, then resets
		if used > _hop_used: _hop_pop = 0.0
		_hop_used = used
		hops.queue_redraw()
	if n != _hop_n:
		_hop_n = n
		hops.custom_minimum_size = Vector2(n * HOP_W + maxi(0, n - 1) * HOP_GAP + 24.0, HOP_H + HOP_ARC + 10.0)
		hops.size = hops.custom_minimum_size
		hops.queue_redraw()
	if _hop_pop < 0.4:
		_hop_pop += dt
		hops.queue_redraw()
	if _hop_a != want:
		_hop_a = move_toward(_hop_a, want, dt * (HOP_IN if want > _hop_a else HOP_OUT))
		hops.modulate.a = _hop_a
		hops.visible = _hop_a > 0.01

# Checks: {alpha, total, lit} as drawn.
func hop_state() -> Dictionary:
	return {"alpha": _hop_a if hops and hops.visible else 0.0, "total": _hop_n, "lit": maxi(0, _hop_n - _hop_used)}

func _draw_hops():
	var n := _hop_n
	if n <= 0: return
	var w := hops.size.x
	var row := n * HOP_W + (n - 1) * HOP_GAP
	var x0 := (w - row) * 0.5 + HOP_W * 0.5
	var half := maxf(1.0, (row - HOP_W) * 0.5)
	var lit := n - _hop_used
	# One filled curved ribbon: neither the silhouette nor backdrop composites overlaps.
	var ribbon := PackedVector2Array()
	var radius := (HOP_H + 10.0) * 0.5
	for j in 49:
		var x := lerpf(x0, x0 + row - HOP_W, j / 48.0)
		var k := (x - (x0 + half)) / half if n > 1 else 0.0
		ribbon.append(Vector2(x, 6.0 + HOP_ARC * k * k + HOP_H * 0.5 + 3.0 - radius))
	var last := ribbon[-1] + Vector2(0, radius)
	for j in 13: ribbon.append(last + Vector2.from_angle(-PI / 2 + PI * j / 12.0) * radius)
	for j in range(48, -1, -1):
		var x := lerpf(x0, x0 + row - HOP_W, j / 48.0)
		var k := (x - (x0 + half)) / half if n > 1 else 0.0
		ribbon.append(Vector2(x, 6.0 + HOP_ARC * k * k + HOP_H * 0.5 + 3.0 + radius))
	var first := ribbon[0] + Vector2(0, radius)
	for j in 13: ribbon.append(first + Vector2.from_angle(PI / 2 + PI * j / 12.0) * radius)
	hops.draw_colored_polygon(ribbon, Color(INK, 0.32))
	for i in n:
		var x := x0 + i * (HOP_W + HOP_GAP)
		var k := (x - (x0 + half)) / half if n > 1 else 0.0          # -1 .. 1 along the row
		var c := Vector2(x, 6.0 + HOP_ARC * k * k + HOP_H * 0.5)
		var on := i < lit
		var s := 1.0
		if i == lit and _hop_pop < 0.4: s = 1.0 + 0.35 * sin(_hop_pop / 0.4 * PI)  # the hop just spent pops
		ear_icon(hops, c, s, on, k * 0.12)

# One pair of rabbit ears: two long narrow leaves with pink insides, splayed a little, meeting at a small crown. Lit = warm cream and gold;
# spent = one translucent silhouette.
static func ear_icon(ci: CanvasItem, c: Vector2, s := 1.0, on := true, tilt := 0.0):
	# Union the head and both ears before applying alpha: spent icons have no overlap seams.
	var silhouette := PackedVector2Array()
	var head := c + Vector2(0, 11.5 * s).rotated(tilt)
	for j in 32: silhouette.append(head + Vector2.from_angle(TAU * j / 32.0) * 6.4 * s)
	for side: float in [-1.0, 1.0]:
		var base := c + Vector2(side * 2.4 * s, 11.0 * s).rotated(tilt)
		var merged := Geometry2D.merge_polygons(silhouette, _leaf(base, 3.1 * s, 19.0 * s, tilt + side * 0.2))
		if not merged.is_empty(): silhouette = merged[0]
	ci.draw_colored_polygon(silhouette, Color(0.98, 0.9, 0.72) if on else Color(TEXT, 0.22))
	if on:
		ci.draw_polyline(silhouette + PackedVector2Array([silhouette[0]]), GOLD, 1.0, true)
		for side: float in [-1.0, 1.0]:
			var base := c + Vector2(side * 2.4 * s, 8.5 * s).rotated(tilt)
			ci.draw_colored_polygon(_leaf(base, 1.5 * s, 13.0 * s, tilt + side * 0.2), Color("f29e94"))

static func _leaf(base: Vector2, hw: float, h: float, a: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in 14:
		var t := TAU * j / 14.0
		pts.append(base + Vector2(sin(t) * hw, -h * 0.5 - cos(t) * h * 0.5).rotated(a))
	return pts

# --- drawn glyphs ----------------------------------------------------------------------------------

# Rabbit Buck: a gold disc, darker rim, inner ring, a highlight and two little rabbit ears on an "R".
static func coin_glyph(ci: CanvasItem, c: Vector2, r: float, k := 1.0):
	r *= k
	ci.draw_circle(c + Vector2(0, 1.2), r + 1.0, Color(INK, 0.5))
	ci.draw_circle(c, r, Color(0.71, 0.5, 0.25))
	ci.draw_circle(c, r * 0.86, Color(0.93, 0.72, 0.4))
	ci.draw_arc(c, r * 0.66, 0, TAU, 28, Color(0.71, 0.5, 0.25, 0.9), maxf(1.0, r * 0.1), true)
	ci.draw_arc(c, r * 0.86, PI * 1.1, PI * 1.6, 12, Color(1, 0.95, 0.8, 0.8), maxf(1.0, r * 0.12), true)
	var e := Color(0.45, 0.29, 0.13)
	ci.draw_line(c + Vector2(-r * 0.18, r * 0.36), c + Vector2(-r * 0.18, -r * 0.1), e, maxf(1.2, r * 0.16), true)
	ci.draw_circle(c + Vector2(r * 0.05, r * 0.02), r * 0.24, e)
	ci.draw_line(c + Vector2(-r * 0.1, -r * 0.14), c + Vector2(-r * 0.26, -r * 0.5), e, maxf(1.0, r * 0.13), true)
	ci.draw_line(c + Vector2(r * 0.08, -r * 0.16), c + Vector2(r * 0.14, -r * 0.52), e, maxf(1.0, r * 0.13), true)

static var _key_font: Font
static var _key_box: StyleBoxFlat
# The binding of `use`: a cream key cap "F", a round pad button "X", or a fingertip for touch.
static func key_glyph(ci: CanvasItem, c: Vector2, dev: String):
	if _key_font == null:
		_key_font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 720})
		_key_box = StyleBoxFlat.new()
		_key_box.bg_color = Color(TEXT, 0.96)
		_key_box.set_corner_radius_all(6)
		_key_box.border_width_bottom = 3
		_key_box.border_color = Color(0.72, 0.62, 0.48)
		_key_box.anti_aliasing = true
	var font: Font = _key_font
	match dev:
		"touch":
			ci.draw_circle(c, 14.0, Color(TEXT, 0.95))
			TOUCH.icon(ci, "tap", c + Vector2(0, -1), 7.5, Color(INK, 0.95))
		"pad":
			ci.draw_circle(c + Vector2(0, 1.5), 14.0, Color(INK, 0.6))
			ci.draw_circle(c, 14.0, Color(0.36, 0.55, 0.78))
			ci.draw_arc(c, 13.2, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.2, true)
			var sz := font.get_string_size("X", HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
			ci.draw_string(font, c + Vector2(-sz.x / 2, sz.y * 0.34), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1))
		_:
			ci.draw_style_box(_key_box, Rect2(c - Vector2(14, 14), Vector2(28, 28)))
			var sz := font.get_string_size("F", HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
			ci.draw_string(font, c + Vector2(-sz.x / 2, sz.y * 0.3), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)

var _caps_font: Font
const RING_R0 := 11.0    # b47: smaller sprint rings (were 17 / 6 / 4)
const RING_STEP := 4.0
const RING_W := 2.8
func _draw_gauges():
	if main == null or not visible:
		return
	var p: Node3D = main.me()
	if p == null:
		return
	var s := gauges.size
	if _caps_font == null:
		_caps_font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 640}, 3, {"c2sc": 1})
	# "+N" drifting up from the bucks
	if _gain_t < 1.6:
		var a := clampf(1.6 - _gain_t, 0.0, 1.0)
		var at := card.position + Vector2(card.size.x + 6, 30 - _gain_t * 16)
		gauges.draw_string_outline(_caps_font, at, _gain_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(INK, 0.5 * a))
		gauges.draw_string(_caps_font, at, _gain_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(GOLD, a))
	# stamina (on foot) / fuel (jetpack): a thin gold arc to the right of the rider while not full
	var v := -1.0
	if p.mode in ["walk", "bike", "ebike", "skates", "scooter", "cargo_bike", "trishaw"]:  # sprint on wheels too (world-content round)
		v = p.stamina
	elif p.mode == "jetpack" and not p.free_play:
		v = p.fuel
	var ga := clampf(1.0 - (_stam_show - 0.8) / 0.6, 0.0, 1.0)
	if v >= 0.0 and ga > 0.0:
		var c := Vector2(s.x / 2 + 96, s.y / 2 + 36)
		if p.mode == "jetpack":
			gauges.draw_circle(c, 22, Color(INK, 0.28 * ga))
			gauges.draw_arc(c, 17, 0, TAU, 48, Color(TEXT, 0.18 * ga), 4.0, true)
			if v > 0:
				gauges.draw_arc(c, 17, -PI / 2, -PI / 2 + TAU * v, maxi(4, int(48 * v)), Color(ACCENT, ga), 4.0, true)
			gauges.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(4.5, 1), c + Vector2(2.5, 6), c + Vector2(-2.5, 6), c + Vector2(-4.5, 1)]), Color(TEXT, 0.85 * ga))
		else:
			var rings: int = maxi(1, int(p.get("stamina_rings")))
			var palette := [Color("efd07a"), Color("81d8b0"), Color("7cbde9"), Color("c69ce9")]
			var radius := RING_R0 + RING_STEP * (mini(rings, 3) - 1)
			gauges.draw_circle(c, radius + 4, Color(INK, 0.34 * ga))
			# Three radii; additional rings overlay these tracks in distinct colors.
			# A spent overlay exposes the previous layer underneath, one ring at a time.
			for slot in mini(rings, 3):
				gauges.draw_arc(c, RING_R0 + slot * RING_STEP, 0, TAU, 40, Color(TEXT, 0.18 * ga), RING_W, true)
			for index in rings:
				var fill := preload("res://explore/rabbit_tails.gd").ring_fill(v, rings, index)
				if fill <= 0: continue
				var col: Color = palette[mini(index / 3, palette.size() - 1)]
				if index == 0 and v * rings < 0.25: col = Color("ee734d")
				col.a = ga
				gauges.draw_arc(c, RING_R0 + (index % 3) * RING_STEP, -PI / 2, -PI / 2 + TAU * fill, maxi(4, int(40 * fill)), col, RING_W, true)
			tail_icon(gauges, c, ga, 0.72)

	# b35: the touch compass only while it has something to point at (a delivery target), like the rest of the HUD
	if touch and main.get("target") != null and not (main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.panel.visible):
		_draw_compass(Vector2(s.x / 2, safe_insets(get_viewport())[1] + 24.0))

var _compass_box: StyleBoxFlat
const COMPASS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
# Compass strip: 30 degree ticks and letters around the camera heading; the delivery target as a gold dot.
func _draw_compass(c: Vector2):
	var cam := gauges.get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := -cam.global_transform.basis.z
	var hd := _heading if _heading < 900.0 else rad_to_deg(atan2(f.x, -f.z))  # 0 = north (-Z), 90 = east (+X)
	var w := 360.0
	var span := 150.0  # degrees across the strip
	if _compass_box == null:
		_compass_box = MENUS._box(Color(INK, 0.5), Color(ACCENT, 0.3), 1, 14)
		_compass_box.shadow_color = Color(0, 0, 0, 0.2)
		_compass_box.shadow_size = 8
	gauges.draw_style_box(_compass_box, Rect2(c - Vector2(w / 2, 14), Vector2(w, 28)))
	var names := COMPASS
	for d in range(0, 360, 15):
		var off := wrapf(d - hd, -180.0, 180.0)
		if absf(off) > span / 2:
			continue
		var x := c.x + off / span * w
		var edge := 1.0 - pow(absf(off) / (span / 2), 3.0)
		if names.has(d):
			var t: String = names[d]
			var sz := _caps_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if t.length() == 1 else 11)
			gauges.draw_string(_caps_font, Vector2(x - sz.x / 2, c.y + 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if t.length() == 1 else 11,
				Color(GOLD if t == "N" else TEXT, (1.0 if t.length() == 1 else 0.7) * edge))
		else:
			gauges.draw_line(Vector2(x, c.y - 3), Vector2(x, c.y + 3), Color(TEXT, 0.4 * edge), 1.0, true)
	if main.get("target") != null and main.target is Vector3:
		var to: Vector3 = main.target - cam.global_position
		var off := wrapf(rad_to_deg(atan2(to.x, -to.z)) - hd, -180.0, 180.0)
		var x := c.x + clampf(off, -span / 2, span / 2) / span * w
		gauges.draw_circle(Vector2(x, c.y + 10), 3.5, ACCENT)
	gauges.draw_colored_polygon(PackedVector2Array([Vector2(c.x - 5, c.y - 14), Vector2(c.x + 5, c.y - 14), Vector2(c.x, c.y - 8)]), ACCENT)

# Side-profile rabbit body and its cotton tail, readable inside the sprint rings.
static func tail_icon(ci: CanvasItem, at: Vector2, alpha := 1.0, k := 1.0):
	var fur := Color("f2e8d2", alpha)
	var c := Vector2.ZERO  # drawn about the origin, placed at `at` and scaled by k
	ci.draw_set_transform(at, 0, Vector2(k, 0.72 * k))
	ci.draw_circle(Vector2(-1, 1), 5.4, fur)
	ci.draw_set_transform(at, 0, Vector2(k, k))
	ci.draw_circle(c + Vector2(4, -2), 2.8, fur)
	ci.draw_line(c + Vector2(3, -4), c + Vector2(3, -8), fur, 2.1, true)
	ci.draw_line(c + Vector2(5, -4), c + Vector2(6, -7), fur, 1.8, true)
	ci.draw_circle(c + Vector2(-7, 0), 2.6, Color("efd07a", alpha))
	ci.draw_line(c + Vector2(-3, 5), c + Vector2(5, 5), fur, 1.8, true)
	ci.draw_set_transform(Vector2.ZERO)
