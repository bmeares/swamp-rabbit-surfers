# Ride HUD. While she rides only the small map is up. Everything that speaks asks ui/ui_layout.gd for the floor, one at a
# time; the balance, the place and the clock are told when they change (tell()) and all together on D-pad up.
#   top centre the compass strip on touch devices, only while a delivery target exists (b35)
#              and the place banner: the park / neighbourhood name, faded in on change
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
const ART = preload("res://ui/hud_art.gd")
const INK := ART.PINE
const TEXT := ART.PAPER
const ACCENT := ART.HONEY
const GOLD := ART.HONEY
const IDLE_HIDE := 4.0
const WORDS = preload("res://ui/hud_words.gd")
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
var _park_label: Label
var _park_detail: Label
var _park_line: HBoxContainer
var _park_key := ""
var _park_folded := false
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
const PROMPTS = preload("res://ui/input_prompts.gd")
var _said := ""               # main.msg as it came, the device it was put into words for, and those words
var _said_on := ""
var _said_here := ""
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
		if clock: _sync_clock()
		if glyph: _update_binding()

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
	th.set_stylebox("hovered", "ItemList", MENUS._box(ART.JADE, Color(0, 0, 0, 0), 0, 5, 6, 3))
	th.set_stylebox("selected", "ItemList", MENUS._box(ART.JADE, Color(0, 0, 0, 0), 0, 5, 6, 3))
	th.set_stylebox("selected_focus", "ItemList", MENUS._box(ART.JADE, Color(ACCENT, 0.6), 1, 5, 6, 3))
	th.set_color("font_color", "ItemList", TEXT)
	th.set_color("font_hovered_color", "ItemList", GOLD)
	th.set_color("font_selected_color", "ItemList", Color(1, 0.95, 0.86))
	th.set_stylebox("background", "ProgressBar", MENUS._box(Color(INK, 0.55), Color(ACCENT, 0.25), 1, 6, 0, 0))
	th.set_stylebox("fill", "ProgressBar", MENUS._box(Color(ACCENT, 0.9), Color(0, 0, 0, 0), 0, 6, 0, 0))
	th.set_stylebox("panel", "Panel", MENUS._box(Color(INK, 0.8), Color(ACCENT, 0.3), 1, 10))
	th.set_stylebox("normal", "RichTextLabel", clear)
	th.set_color("default_color", "RichTextLabel", TEXT)
	# Shared with event, interaction and network status labels.
	var pill := ART.sign(INK, 20, 15, 7)
	for v in ["HudPill", "HudPillCaps"]:
		th.set_type_variation(v, "Label")
		th.set_stylebox("normal", v, pill)
		th.set_color("font_color", v, TEXT if v == "HudPill" else ACCENT)
		th.set_font_size("font_size", v, 17 if v == "HudPill" else 15)
		th.set_constant("shadow_outline_size", v, 0)
	th.set_font("font", "HudPill", ART.body())
	th.set_font("font", "HudPillCaps", ART.bold())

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
	elif PROMPTS.device() == "pad" or preload("res://world/env.gd").steam_deck():
		if PROMPTS.last_device == "": PROMPTS.last_device = "pad"
		device = "pad"       # the first button she reads is the right one, before she has pressed any
	_layout()
	get_viewport().size_changed.connect(_layout)
	_legacy()
	# b39: one arbiter places every transient panel so none draws over another (ui/ui_layout.gd)
	add_child(LAYOUT.new(main, self))
	LAYOUT.add(card, "tl", 0, {"reserve": true, "voice": "glance", "patience": 9.0, "drop": _untell})
	LAYOUT.add(minimap, "tr", 0, {"reserve": true})
	LAYOUT.add(clock, "tr", 1, {"reserve": true, "voice": "glance"})
	LAYOUT.add(boundary_card, "tc", 0, {"voice": "warning"})
	LAYOUT.add(prompt, "bc", 0)
	LAYOUT.add(toast, "bc", 1, {"voice": "speech", "drop": func(): _msg_t = 99.0})
	LAYOUT.add(hops, "bc", 2)  # b40 MOVE: the ear-hop icons, above the prompt and the toast
	LAYOUT.add(tcard, "tc", 3, {"voice": "notice"})
	# b39 per-slot looks: a save from before them adopts the old global look once, so later changes stay in their slot
	if main and main.get("save") is Dictionary and not (main.save.get("appearance") is Dictionary):
		main.save["appearance"] = load("res://player/player.gd").saved_look(main.save)
	if main and main.get("content") and main.content:
		_index_places(main.content.places)

func _label(font: Font, px: int, col: Color) -> Label:
	var l := Label.new()
	ART.type(l, font, px, col)
	return l

var ride_icon: Control
var divider: ColorRect

func _build_card():
	card = PanelContainer.new()
	card.name = "Card"
	var sb := ART.sign(TEXT, 22, 16, 10)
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
	coin.custom_minimum_size = Vector2(24, 24)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.draw.connect(func(): coin_glyph(coin, coin.size / 2, 11.0, 1.0 + 0.25 * maxf(0.0, 1.0 - _gain_t * 3.0)))
	row.add_child(coin)
	bucks_l = _label(ART.bold(), 19, ART.INK)
	bucks_l.name = "Bucks"
	row.add_child(bucks_l)
	divider = ColorRect.new()
	divider.custom_minimum_size = Vector2(1, 16)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = Color(ART.JADE, 0.4)
	row.add_child(divider)
	ride_icon = Control.new()
	ride_icon.custom_minimum_size = Vector2(24, 24)
	ride_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ride_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ride_icon.draw.connect(func():
		if _mode in ["bike", "ebike", "cargo_bike", "trishaw"]:
			ART.icon(ride_icon, ride_icon.size / 2, "bike", 26, ART.JADE)
		else:
			ART.icon(ride_icon, ride_icon.size / 2, "leaf", 21, ART.JADE))
	row.add_child(ride_icon)
	mode_l = _label(ART.bold(), 16, ART.JADE)
	mode_l.name = "Mode"
	mode_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mode_l)
	v.add_child(row)
	place_l = _label(ART.heading(), 22, ART.INK)
	place_l.name = "Place"
	v.add_child(place_l)
	info_l = _label(ART.body(), 16, ART.INK)
	info_l.name = "Info"
	info_l.visible = false
	v.add_child(info_l)
	buffs_l = _label(ART.body(), 16, ART.JADE)
	buffs_l.name = "Buffs"
	buffs_l.visible = false
	v.add_child(buffs_l)
	card.add_child(v)
	root.add_child(card)

func _build_banner():
	banner = Control.new()
	banner.name = "Banner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	banner_l = _label(ART.heading(), 24, TEXT)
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
	var sb := ART.sign(INK)
	boundary_card.add_theme_stylebox_override("panel", sb)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var title := _label(ART.heading(), 22, TEXT)
	title.text = "Greenville ends here"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	boundary_detail = _label(ART.body(), 17, GOLD)
	boundary_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(boundary_detail)
	boundary_card.add_child(column)
	boundary_card.modulate.a = 0.0
	boundary_card.visible = false
	root.add_child(boundary_card)

# Preserve a plain-text fallback for the old HUD and co-op clients.
# The main HUD uses a compact two-line stamp in the existing toast slot.
func park_reward(title: String, total: int, count: int, bucks: int, achievement := false) -> String:
	var detail := "%d of %d parks   ·   +%d Rabbit Bucks" % [count,total,bucks]
	var caption := "Pocket Park Hunter" if achievement else title
	_park_key = caption + "   ·   " + detail
	var notes:Node=main.get_node_or_null("InfoCards") if main else null
	_park_folded = not achievement and notes!=null and notes.has_method("merge_park") and notes.merge_park(title,detail)
	_park_label.text = caption
	_park_detail.text = detail
	return _park_key

func _build_bottom():
	toast = PanelContainer.new()
	toast.name = "Toast"
	toast.add_theme_stylebox_override("panel", ART.sign(INK, 23, 20, 9))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	toast_l = _label(ART.body(), 18, TEXT)
	toast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	toast.add_child(toast_l)
	_park_line = HBoxContainer.new()
	_park_line.name = "ParkReward"
	_park_line.add_theme_constant_override("separation",12)
	_park_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(42,42)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		icon.draw_circle(Vector2(21,21),20.,ART.JADE,true,-1.,true)
		icon.draw_arc(Vector2(21,21),17.2,0.,TAU,40,ART.HONEY,1.3,true)
		ART.icon(icon,Vector2(21,21),"leaf",28.,ART.PAPER))
	_park_line.add_child(icon)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_theme_constant_override("separation",0)
	_park_label = _label(ART.heading(),22,ART.PAPER)
	_park_detail = _label(ART.bold(),16,ART.HONEY)
	copy.add_child(_park_label)
	copy.add_child(_park_detail)
	_park_line.add_child(copy)
	toast.add_child(_park_line)
	_park_line.hide()
	root.add_child(toast)
	prompt = PanelContainer.new()
	prompt.name = "Prompt"
	var ps := ART.sign(TEXT, 26, 18, 8)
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
	glyph.draw.connect(func(): key_glyph(glyph, glyph.size / 2, device, _binding))
	h.add_child(glyph)
	prompt_l = _label(ART.body(), 19, ART.INK)
	prompt_l.name = "Text"
	prompt_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(prompt_l)
	prompt.add_child(h)
	root.add_child(prompt)

# Positions from the safe area (the touch buttons own the bottom corners on phones).
func _build_clock():
	clock = PanelContainer.new()
	clock.name = "Clock"
	# Keep the time centred on the map even as the hour gains or loses a digit.
	clock.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := PanelContainer.new()
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := ART.sign(INK, 20, 15, 5)
	sb.content_margin_left = 42
	face.add_theme_stylebox_override("panel", sb)
	face.draw.connect(func():
		var at := Vector2(22, face.size.y * 0.5)
		if _night:
			face.draw_circle(at, 9, TEXT, true, -1, true)
			face.draw_circle(at + Vector2(4, -3), 8, INK, true, -1, true)
			face.draw_circle(at + Vector2(6, -6), 2, GOLD, true, -1, true)
		else:
			ART.icon(face, at, "sun", 24, GOLD))
	clock_l = _label(ART.bold(), 18, TEXT)
	clock_l.name = "Time"
	face.add_child(clock_l)
	clock.add_child(face)
	root.add_child(clock)

var _night := false

# "6:40 pm", in 10-minute steps so the label does not tick every frame.
static func clock_text(h: float) -> String:
	var m := int(fposmod(h, 24.0) * 6.0) * 10
	var hh := (m / 60) % 24
	return "%d:%02d %s" % [12 if hh % 12 == 0 else hh % 12, m % 60, "am" if hh < 12 else "pm"]

# The time is there when she asks (D-pad up), at dusk and dawn, and after she has stopped to look around with nothing on
# her list. On a shared television it stays: nobody has to hand over a controller to see it.
const CLOCK_S := 5.0
const STOP_S := 4.0
var _clock_t := 0.0
var _clock_a := 0.0
var _still := 0.0             # s since she last moved

func _tick_glances(dt: float, p: Node3D):
	var split := area.has_area()
	var was := _still
	var moving: bool = Vector2(p.velocity.x, p.velocity.z).length() > 0.4 if p.get("velocity") != null else false
	_still = 0.0 if moving else _still + dt
	if was < STOP_S and _still >= STOP_S and not mission_priority() and not prompt.visible: _clock_t = CLOCK_S
	if _still <= 0.0 and _clock_t > 0.0 and _clock_t < CLOCK_S - 1.5: _clock_t = minf(_clock_t, 0.6)
	var held: bool = not LAYOUT.may(clock)
	if _clock_t > 0.0 and not held: _clock_t -= dt
	var want := 1.0 if split or LAYOUT.asked() or (_clock_t > 0.0 and not LAYOUT.yielding(clock)) else 0.0
	_clock_a = move_toward(_clock_a, want, dt / 0.35)
	if held: _clock_a = minf(_clock_a, LAYOUT.ASKING)
	clock.modulate.a = _clock_a

func _tick_clock():
	var t := clock_text(float(main.hour)) if main.get("hour") != null else ""
	clock.visible = t != ""
	if clock_l.text != t:
		var first := clock_l.text == ""
		clock_l.text = t
		# A moon as soon as it is dark outside: half past five in December, nine in June.
		var sky: Node = main.get("env")
		var was := _night
		_night = sky.sun_elevation() < -2.0 if sky != null and sky.has_method("sun_elevation") else (float(main.hour) < 6.0 or float(main.hour) >= 19.0)
		if not first and was != _night: _clock_t = CLOCK_S      # the lamps come on, or the morning is there
		clock_l.get_parent().queue_redraw()
		_sync_clock()

func _sync_clock():
	clock.custom_minimum_size.x = minimap.size.x * minimap.scale.x if minimap.visible else 0.0
	clock.reset_size()
	if area.has_area():
		clock.position = view_size() * 0.5 + Vector2(-clock.size.x * 0.5, (minimap.size.y - MINIMAP.CENTER.y) * minimap.scale.y + 6.0)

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
		minimap.position = (s * 0.5 - MINIMAP.CENTER * minimap.scale) if split else Vector2(s.x - ins[2] - minimap.size.x - 18, ins[1] + (86.0 if touch else 16.0))
		LAYOUT.set_region(minimap, "free" if split else "tr")
	if clock:
		LAYOUT.set_region(clock, "free" if split else "tr")
		LAYOUT.set_voice(clock, "" if split else "glance")
		_sync_clock()
	card.position = Vector2(ins[0] + 18, ins[1] + 16)
	var top: float = ins[1] + (58.0 if touch else 22.0)
	banner.position = Vector2(0, top)
	banner.size = Vector2(s.x, 40)
	banner_l.position = Vector2(0, 0)
	banner_l.size = Vector2(s.x, 32)
	boundary_card.position = Vector2(maxf(ins[0] + 18.0, (s.x - 380.0) * 0.5), ins[1] + (178.0 if touch else 142.0))
	boundary_card.size = Vector2(minf(380.0, s.x - ins[0] - ins[2] - 36.0), 0.0)
	_bottom_y = s.y - ins[3] - (34.0 if touch else 30.0)
	_place_bottom()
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
var _buff_names := ""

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
		var names := ",".join(rows.map(func(r): return str(r.name)))
		if names != _buff_names and names.length() > _buff_names.length(): tell("buffs")   # a new one, not every second of it
		_buff_names = names
		_rows()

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
	_tick_glances(dt, p)
	root.visible = not modal and (not main.lifestyle or main.lifestyle.concert_return.is_empty())
	if touch:
		touch.visible = not modal
	# resting: fade out after 4 s without input; any input brings it back
	var resting: bool = p.get("parked") == true or (ex != null and ex.sit != null and ex.sit.get("seated") == true) \
		or (main.content != null and (main.content.get("sitting") == true or not main.content.get("hammock").is_empty()))
	_idle += dt
	var victory: bool = main.content != null and is_instance_valid(main.content.mission_complete) and main.content.mission_complete.active()
	var want := 0.0 if victory or (resting and _idle > IDLE_HIDE and main.boundary_notice_alpha < 0.01) else 1.0   # the card of a finished mission has the screen to itself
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
		if _bucks >= 0: _money_due = 0.4
		_bucks = b
		bucks_l.text = str(b)
		_resize_card()
	if _money_due > 0.0:
		_money_due -= dt
		# A line or the card of the finished mission that already names the sum is enough.
		if _money_due <= 0.0 and not ("+%d" % _gain in str(main.msg)) and not victory:
			tell("money")
	if _gain_t < 1.7 and (_money_due <= 0.0 or (_card_a > 0.3 and not LAYOUT.held(card))):
		_gain_t += dt
		coin.queue_redraw()
		gauges.queue_redraw()
	var rides: String = p.carried_by.mode if is_instance_valid(p.carried_by) else p.mode   # in the seat of a friend's trishaw
	if rides != _mode:
		_mode = rides
		mode_l.text = MODE_NAME.get(rides, rides.capitalize())
		ride_icon.queue_redraw()
		_resize_card()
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
		if minimap and minimap.visible != (minimap.enabled and not indoors):
			minimap.visible = minimap.enabled and not indoors
			_sync_clock()
		if np != place or place_l.text == "":
			# content.zones supplies the actual neighborhood story. The place
			# label alone covers boundaries without a new story to share.
			place = np
			_place_in = 0.0
			place_l.text = place if place else "Greenville"
			_resize_card()
	if _place_in < PLACE_S:       # not for a street corner of it in passing
		_place_in += dt
		var now := Time.get_ticks_msec()
		if _place_in >= PLACE_S and place != "" and not (main.content and main.content.in_a_task()) and now - int(_named.get(place, -PLACE_AGAIN_MS)) >= PLACE_AGAIN_MS:
			_named[place] = now
			if not place in str(main.msg): tell("place")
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
	# message toast: put into this device's words only when the message or the device changes
	var said_on: String = PROMPTS.device()
	if main.msg != _said or said_on != _said_on:
		_said = main.msg
		_said_on = said_on
		_said_here = PROMPTS.adapt(_said)
		_said_here = WORDS.message(_said_here)
		if said_on == "pad": _said_here = _said_here.replace("F to", "X to").replace("F for", "X for").replace("F:", "X:").replace("(J", "(D-pad up").replace("(P)", "(RB)")
	var m := "" if _park_folded and _said_here == _park_key else _said_here
	if m != _msg:
		_msg = m
		_msg_t = 0.0 if m != "" else 99.0
		var park := m != "" and m == _park_key
		_park_line.visible = park
		toast_l.visible = not park
		toast_l.text = m.replace("\n", "   ")
		if m == "":
			toast.visible = false
			toast.modulate.a = 0.0
		_place_bottom()
		_msg_s = WORDS.seconds(m)
	if _msg_t < 90.0:
		var kept: bool = not LAYOUT.may(toast)
		if not kept: _msg_t += dt
		toast.modulate.a = LAYOUT.ASKING if kept else clampf(_msg_t / 0.25, LAYOUT.ASKING, 1.0) * clampf((_msg_s - _msg_t) / 0.5, 0.0, 1.0)
		if _msg_t >= _msg_s: _msg_t = 99.0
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
		var radar = main.lifestyle.rabbit_tokens if main.lifestyle else null
		var at: Vector2 = radar.radar_target(p.global_position) if radar else Vector2.INF
		if minimap.treasure != at:
			minimap.treasure = at
			minimap.queue_redraw()
		# With the map enabled, print distance only on the final approach.
		_radar_text = ""
		if at.is_finite() and (not minimap.enabled or Vector2(p.global_position.x,p.global_position.z).distance_squared_to(at)<24.*24.):
			_radar_text = radar.radar_label(p.global_position,at)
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
			LAYOUT.set_voice(card, "" if it != "" else "glance")
			_rows()
		_prompt_next = pr
		if pr == "" or prompt.visible: _put_prompt(pr)
		_prompt_wait = 0.0
	if _prompt_next != _prompt_text:     # riding past a bench is no question whether she wants to sit down
		_prompt_wait += dt
		if _prompt_wait >= (0.7 if p.get("speed") != null and absf(p.speed) > 4.0 else 0.1): _put_prompt(_prompt_next)
	if device != _glyph_dev:
		_update_binding()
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
var _msg_s := 0.0             # s the message on screen needs
var _money_due := 0.0
var _place_in := 99.0         # s she has been in this place
var _named := {}              # place -> when its name was last shown (ms)
const PLACE_S := 1.5
const PLACE_AGAIN_MS := 300000
var _prompt_next := ""
var _prompt_wait := 0.0

func _put_prompt(words: String):
	_prompt_text = words
	prompt_l.text = WORDS.action(words)
	prompt.visible = words != ""
	glyph.queue_redraw()
	_place_bottom()

# The sign at the top left: only the row that has changed (the balance, the place, a treat that works), for as long as it
# takes to read it. D-pad up shows all of them. Live rows (a plane's gauges, a delivery's clock) stay while they are there.
const CARD_HOLD := 3.2
var _told := {}               # row -> s it still shows
var _card_a := 0.0

func tell(row: String):
	_told[row] = CARD_HOLD
	_rows()

func _untell():
	_told.clear()

# The discovery ticket or InfoCard of this place is up and says its name.
func _on_ticket() -> bool:
	var notes := main.get_node_or_null("InfoCards")
	if notes == null: return false
	if notes.has_method("featured") and notes.featured(place_l.text): return true
	var cur = notes.get("current")
	return cur is Dictionary and not cur.is_empty() and str(cur.get("title", "")) == place_l.text

func _rows():
	var all: bool = LAYOUT.asked() or _told.has("all")
	if _on_ticket() or (main.content and main.content.in_a_task()): _told.erase("place")
	if buffs_l.text == "": _told.erase("buffs")
	if not all and _told.is_empty() and not info_l.visible: return    # it fades out as it was
	for c in [coin, bucks_l]: c.visible = all or _told.has("money")
	for c in [divider, ride_icon, mode_l]: c.visible = all
	coin.get_parent().visible = coin.visible
	place_l.visible = all or _told.has("place")
	buffs_l.visible = buffs_l.text != "" and (all or _told.has("buffs"))
	_resize_card()

var _was_asked := false
func _tick_card(dt: float):
	var kept: bool = not LAYOUT.may(card) or main.get("begin_pending") == true
	var asked: bool = LAYOUT.asked()
	if asked != _was_asked:
		_was_asked = asked
		if asked: _told.clear()
		_rows()
	if _told.has("place") and (_on_ticket() or (main.content and main.content.in_a_task())):     # it came up after the name was called
		_told.erase("place")
		_rows()
	if not kept:
		for row in _told.keys():
			_told[row] -= dt
			if _told[row] <= 0.0: _told.erase(row)
	var want := 1.0 if asked or info_l.visible or (not _told.is_empty() and not LAYOUT.yielding(card)) else 0.0
	if _card_a != want:
		_card_a = move_toward(_card_a, want, dt / 0.3)
	if kept: _card_a = minf(_card_a, LAYOUT.ASKING)
	card.modulate.a = _card_a
	if _card_a <= 0.0 and _told.is_empty(): place_l.visible = false    # nothing left behind an unseen sign

# Other systems can bring the card back for a moment (e.g. after a purchase or on opening the pause menu).
func wake_card():
	tell("all")
var _raw_lore := ""
# Title card ("Now entering ...", a park discovery, an event announcement): a Fraunces title over a small-caps line on
# a soft scrim, top centre, CARD_S seconds; the place banner stays down while it shows.
const CARD_S := 2.0
var tcard: PanelContainer
var tcard_title: Label
var tcard_line: Label
var _card_t := 99.0

func mission_priority() -> bool:
	return main.content != null and (not main.free_play() or not main.save.get("quests", {}).is_empty() or main.content.in_a_task())

func show_card(title: String, line := ""):
	if main.has_node("InfoCards"):
		main.get_node("InfoCards").remember("place:"+title,title,line)
	_card_t=99.0
	tcard.hide()

func _build_card_title():
	tcard = PanelContainer.new()
	tcard.name = "TitleCard"
	var sb := ART.sign(TEXT, 22, 26, 12)
	tcard.add_theme_stylebox_override("panel", sb)
	tcard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcard.modulate.a = 0.0
	tcard.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcard_title = _label(ART.heading(), 30, ART.INK)
	tcard_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tcard_title)
	tcard_line = _label(ART.bold(), 16, ART.JADE)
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
var _binding := ""

func _update_binding():
	_glyph_dev = device
	_binding = "" if device == "touch" else MENUS.A11Y.rebound_label("use", device == "pad")
	if _binding == "" or _binding == "—": _binding = "X" if device == "pad" else "F"
	var width := ART.bold().get_string_size(_binding, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	glyph.custom_minimum_size.x = maxf(30.0, width + 16.0)
	glyph.queue_redraw()
	_place_bottom()

func _resize_card():
	card.reset_size()

func _fit_message(label: Label, width: float):
	var font := label.get_theme_font("font")
	var text_width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	label.custom_minimum_size.x = width if text_width > width else 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text_width > width else TextServer.AUTOWRAP_OFF

func _place_bottom():
	var y := _bottom_y
	var width := (area.size.x / _area_k if area.has_area() else view_size().x) - 80.0
	if prompt.visible: _fit_message(prompt_l, maxf(100, width - glyph.custom_minimum_size.x))
	if toast.visible:
		if _park_line.visible:
			_fit_message(_park_label,maxf(104.,width-54.))
			_fit_message(_park_detail,maxf(104.,width-54.))
		else:
			_fit_message(toast_l, maxf(100, width))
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
	hops.draw_colored_polygon(ribbon, Color(INK, 0.94))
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
	ci.draw_colored_polygon(silhouette, TEXT if on else Color(TEXT, 0.32))
	if on:
		ci.draw_polyline(silhouette + PackedVector2Array([silhouette[0]]), GOLD, 1.0, true)
		for side: float in [-1.0, 1.0]:
			var base := c + Vector2(side * 2.4 * s, 8.5 * s).rotated(tilt)
			ci.draw_colored_polygon(_leaf(base, 1.5 * s, 13.0 * s, tilt + side * 0.2), ART.CORAL)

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
	ci.draw_circle(c, r, Color("d58a35"))
	ci.draw_circle(c, r * 0.86, GOLD)
	ci.draw_arc(c, r * 0.66, 0, TAU, 28, Color(0.71, 0.5, 0.25, 0.9), maxf(1.0, r * 0.1), true)
	ci.draw_arc(c, r * 0.86, PI * 1.1, PI * 1.6, 12, Color(1, 0.95, 0.8, 0.8), maxf(1.0, r * 0.12), true)
	var e := INK
	ci.draw_line(c + Vector2(-r * 0.18, r * 0.36), c + Vector2(-r * 0.18, -r * 0.1), e, maxf(1.2, r * 0.16), true)
	ci.draw_circle(c + Vector2(r * 0.05, r * 0.02), r * 0.24, e)
	ci.draw_line(c + Vector2(-r * 0.1, -r * 0.14), c + Vector2(-r * 0.26, -r * 0.5), e, maxf(1.0, r * 0.13), true)
	ci.draw_line(c + Vector2(r * 0.08, -r * 0.16), c + Vector2(r * 0.14, -r * 0.52), e, maxf(1.0, r * 0.13), true)

static var _key_box: StyleBoxFlat
static var _pad_box: StyleBoxFlat
# The button shape and the label both follow the input device.
static func key_glyph(ci: CanvasItem, c: Vector2, dev: String, binding := ""):
	if dev == "touch":
		ci.draw_circle(c, 15, ART.JADE, true, -1, true)
		TOUCH.icon(ci, "tap", c + Vector2(0, -1), 7.5, TEXT)
		return
	if binding.is_empty(): binding = "X" if dev == "pad" else "F"
	if _key_box == null:
		_key_box = MENUS._box(ART.JADE, Color.TRANSPARENT, 0, 9, 0, 0)
		_pad_box = MENUS._box(ART.JADE, Color.TRANSPARENT, 0, 15, 0, 0)
	var width := maxf(30.0, c.x * 2.0)
	ci.draw_style_box(_pad_box if dev == "pad" else _key_box, Rect2(0, c.y - 15, width, 30))
	ci.draw_string(ART.bold(), Vector2(0, c.y + 6), binding, HORIZONTAL_ALIGNMENT_CENTER, width, 19, TEXT)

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
		_caps_font = ART.bold()
	# "+N" drifting up from the bucks (only while the bucks card is actually on screen)
	if _gain_t < 1.6 and card.visible and _card_a > 0.3 and not LAYOUT.held(card):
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
			gauges.draw_circle(c, 22, Color(INK, 0.92 * ga))
			gauges.draw_arc(c, 17, 0, TAU, 48, Color(TEXT, 0.18 * ga), 4.0, true)
			if v > 0:
				gauges.draw_arc(c, 17, -PI / 2, -PI / 2 + TAU * v, maxi(4, int(48 * v)), Color(ACCENT, ga), 4.0, true)
			gauges.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(4.5, 1), c + Vector2(2.5, 6), c + Vector2(-2.5, 6), c + Vector2(-4.5, 1)]), Color(TEXT, 0.85 * ga))
		else:
			var rings: int = maxi(1, int(p.get("stamina_rings")))
			var palette := [GOLD, Color("81d8b0"), Color("7cbde9"), Color("c69ce9")]
			var radius := RING_R0 + RING_STEP * (mini(rings, 3) - 1)
			gauges.draw_circle(c, radius + 4, Color(INK, 0.92 * ga))
			# Three radii; additional rings overlay these tracks in distinct colors.
			# A spent overlay exposes the previous layer underneath, one ring at a time.
			for slot in mini(rings, 3):
				gauges.draw_arc(c, RING_R0 + slot * RING_STEP, 0, TAU, 40, Color(TEXT, 0.18 * ga), RING_W, true)
			for index in rings:
				var fill := preload("res://explore/rabbit_tails.gd").ring_fill(v, rings, index)
				if fill <= 0: continue
				var col: Color = palette[mini(index / 3, palette.size() - 1)]
				if index == 0 and v * rings < 0.25: col = ART.CORAL
				col.a = ga
				gauges.draw_arc(c, RING_R0 + (index % 3) * RING_STEP, -PI / 2, -PI / 2 + TAU * fill, maxi(4, int(40 * fill)), col, RING_W, true)
			tail_icon(gauges, c, ga, 0.72)

	# b35: the touch compass only while it has something to point at (a delivery target), like the rest of the HUD
	if touch and main.get("target") != null and not main.get("bakery") and not (main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.panel.visible):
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
		_compass_box = ART.sign(INK, 14)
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
	var fur := Color(TEXT, alpha)
	var c := Vector2.ZERO  # drawn about the origin, placed at `at` and scaled by k
	ci.draw_set_transform(at, 0, Vector2(k, 0.72 * k))
	ci.draw_circle(Vector2(-1, 1), 5.4, fur)
	ci.draw_set_transform(at, 0, Vector2(k, k))
	ci.draw_circle(c + Vector2(4, -2), 2.8, fur)
	ci.draw_line(c + Vector2(3, -4), c + Vector2(3, -8), fur, 2.1, true)
	ci.draw_line(c + Vector2(5, -4), c + Vector2(6, -7), fur, 1.8, true)
	ci.draw_circle(c + Vector2(-7, 0), 2.6, Color(GOLD, alpha))
	ci.draw_line(c + Vector2(-3, 5), c + Vector2(5, 5), fur, 1.8, true)
	ci.draw_set_transform(Vector2.ZERO)
